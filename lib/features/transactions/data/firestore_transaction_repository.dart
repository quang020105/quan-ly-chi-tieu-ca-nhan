import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart' as fs;
import '../../../core/auth/auth_session.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/errors/firebase_error_mapper.dart';
import '../../../core/time/clock.dart';
import '../../categories/domain/category.dart';
import '../../categories/domain/category_validation.dart';
import '../domain/financial_transaction.dart';
import '../domain/transaction_category_validator.dart';
import '../domain/transaction_date_validator.dart';
import '../domain/transaction_note_validator.dart';
import '../domain/transaction_repository.dart';
import '../domain/transaction_request_validation.dart';
import '../domain/transaction_validation.dart';
import 'transaction_codec.dart';

final class FirestoreTransactionRepository implements TransactionRepository {
  const FirestoreTransactionRepository(
    this.firestore,
    this.session,
    this.clock, {
    this.codec = const TransactionCodec(),
  });
  final fs.FirebaseFirestore firestore;
  final AuthSession session;
  final Clock clock;
  final TransactionCodec codec;

  fs.CollectionReference<Map<String, dynamic>> _collection(
    String uid,
    String name,
  ) => firestore.collection('users').doc(uid).collection(name);
  fs.DocumentReference<Map<String, dynamic>> _transaction(
    String uid,
    String id,
  ) => _collection(uid, 'transactions').doc(id);
  fs.DocumentReference<Map<String, dynamic>> _request(String uid, String id) =>
      _collection(uid, 'transactionRequests').doc(id);

  void _checkSession(String uid) {
    if (session.currentUser?.id != uid) {
      throw const _TransactionFailure(DomainErrorCode.unauthenticated);
    }
  }

  void _checkId(String id) {
    if (id.isEmpty || id.contains('/') || id == '.' || id == '..') {
      throw const _TransactionFailure(DomainErrorCode.notFound);
    }
  }

  void _validateDraft(TransactionDraft draft) {
    final amount = validateTransactionAmount(draft.amount);
    if (amount is Failure<int>) throw _TransactionFailure(amount.code);
    final date = validateTransactionDate(draft.transactionDate, clock.today());
    if (date is Failure) throw _TransactionFailure((date as Failure).code);
    final note = validateTransactionNote(draft.note);
    if (note is Failure<String>) throw _TransactionFailure(note.code);
  }

  FinancialTransaction _read(
    fs.DocumentSnapshot<Map<String, dynamic>> document,
    String uid,
  ) {
    final result = codec.decode(document.id, document.data());
    if (result is Failure<FinancialTransaction>) {
      throw _TransactionFailure(result.code);
    }
    final item = (result as Success<FinancialTransaction>).value;
    if (item.ownerId != uid) {
      throw const _TransactionFailure(DomainErrorCode.permissionDenied);
    }
    return item;
  }

  Category _category(
    fs.DocumentSnapshot<Map<String, dynamic>> document,
    String uid,
    TransactionType type,
  ) {
    final data = document.data();
    if (data == null) {
      throw const _TransactionFailure(
        DomainErrorCode.transactionCategoryNotFound,
      );
    }
    if (data['ownerId'] != uid) {
      throw const _TransactionFailure(DomainErrorCode.permissionDenied);
    }
    final name = data['name'];
    final rawType = data['type'];
    if (name is! String || rawType is! String) {
      throw const _TransactionFailure(DomainErrorCode.invalidData);
    }
    final parsed = validateCategoryType(rawType);
    if (parsed is Failure<CategoryType>) {
      throw const _TransactionFailure(DomainErrorCode.invalidData);
    }
    final category = Category(
      id: document.id,
      ownerId: uid,
      name: name,
      type: (parsed as Success<CategoryType>).value,
    );
    final checked = validateCategoryForTransaction(category, uid, type);
    if (checked is Failure<Category>) throw _TransactionFailure(checked.code);
    return category;
  }

  TransactionDraft _snapshotName(TransactionDraft draft, String name) =>
      TransactionDraft(
        type: draft.type,
        amount: draft.amount,
        categoryId: draft.categoryId,
        categoryName: name,
        transactionDate: draft.transactionDate,
        note: draft.note,
      );

  void _checkReceipt(
    Map<String, dynamic> data,
    String uid,
    String requestId,
    TransactionDraft draft,
  ) {
    if (data['ownerId'] != uid) {
      throw const _TransactionFailure(DomainErrorCode.permissionDenied);
    }
    if (data['transactionId'] != requestId) {
      throw const _TransactionFailure(DomainErrorCode.invalidData);
    }
    final payload = data['payload'];
    if (payload is! Map<String, dynamic>) {
      throw const _TransactionFailure(DomainErrorCode.invalidData);
    }
    final original = codec.decodeDraft(payload);
    if (original is Failure<TransactionDraft>) {
      throw _TransactionFailure(original.code);
    }
    if (!sameTransactionRequest(
      (original as Success<TransactionDraft>).value,
      draft,
    )) {
      throw const _TransactionFailure(DomainErrorCode.idempotencyConflict);
    }
  }

  Future<DomainResult<void>> _write(
    Future<void> Function(String uid) action,
  ) async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    try {
      await action(uid);
      _checkSession(uid);
      return const Success(null);
    } catch (error) {
      return Failure(_error(error));
    }
  }

  @override
  Future<DomainResult<void>> create(
    String requestId,
    TransactionDraft draft,
  ) => _write((uid) async {
    final key = validateTransactionRequestId(requestId);
    if (key is Failure<String>) throw _TransactionFailure(key.code);
    _validateDraft(draft);
    _checkId(draft.categoryId);
    await firestore.runTransaction((transaction) async {
      _checkSession(uid);
      final receipt = await transaction.get(_request(uid, requestId));
      if (receipt.exists) {
        _checkReceipt(receipt.data()!, uid, requestId, draft);
        return; // Acknowledged retry: no write, even after later edit/delete.
      }
      final existing = await transaction.get(_transaction(uid, requestId));
      if (existing.exists) {
        throw const _TransactionFailure(DomainErrorCode.idempotencyConflict);
      }
      final category = _category(
        await transaction.get(
          _collection(uid, 'categories').doc(draft.categoryId),
        ),
        uid,
        draft.type,
      );
      _checkSession(uid);
      transaction.set(
        _transaction(uid, requestId),
        codec.document(uid, requestId, _snapshotName(draft, category.name)),
      );
      transaction.set(
        _request(uid, requestId),
        codec.receipt(uid, requestId, draft),
      );
    });
  });

  @override
  Future<DomainResult<void>> update(String id, TransactionDraft draft) =>
      _write((uid) async {
        _checkId(id);
        _checkId(draft.categoryId);
        _validateDraft(draft);
        await firestore.runTransaction((transaction) async {
          _checkSession(uid);
          _read(await transaction.get(_transaction(uid, id)), uid);
          final category = _category(
            await transaction.get(
              _collection(uid, 'categories').doc(draft.categoryId),
            ),
            uid,
            draft.type,
          );
          _checkSession(uid);
          transaction.update(_transaction(uid, id), {
            ...codec.payload(draft),
            'categoryName': category.name,
          });
        });
      });

  @override
  Future<DomainResult<void>> delete(String id) => _write((uid) async {
    _checkId(id);
    await firestore.runTransaction((transaction) async {
      _checkSession(uid);
      _read(await transaction.get(_transaction(uid, id)), uid);
      _checkSession(uid);
      transaction.delete(_transaction(uid, id));
      // Keep the receipt to prevent an old create retry from recreating it.
    });
  });

  @override
  Future<DomainResult<FinancialTransaction>> get(String id) async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    try {
      _checkId(id);
      final snapshot = await _transaction(
        uid,
        id,
      ).get(const fs.GetOptions(source: fs.Source.server));
      _checkSession(uid);
      return Success(_read(snapshot, uid));
    } catch (error) {
      return Failure(_error(error));
    }
  }

  List<FinancialTransaction> _list(
    fs.QuerySnapshot<Map<String, dynamic>> snapshot,
    String uid,
  ) {
    final items = snapshot.docs.map((doc) => _read(doc, uid)).toList();
    items.sort((left, right) {
      final order = right.draft.transactionDate.compareTo(
        left.draft.transactionDate,
      );
      if (order == 0) return left.id.compareTo(right.id);
      return order;
    });
    return List.unmodifiable(items);
  }

  @override
  Future<DomainResult<List<FinancialTransaction>>> getAll() async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    try {
      final snapshot = await _collection(uid, 'transactions')
          .where('ownerId', isEqualTo: uid)
          .get(const fs.GetOptions(source: fs.Source.server));
      _checkSession(uid);
      return Success(_list(snapshot, uid));
    } catch (error) {
      return Failure(_error(error));
    }
  }

  @override
  Stream<DomainResult<List<FinancialTransaction>>> watchAll() {
    final uid = session.currentUser?.id;
    if (uid == null) {
      return Stream.value(const Failure(DomainErrorCode.unauthenticated));
    }
    return _observe(
      _collection(uid, 'transactions')
          .where('ownerId', isEqualTo: uid)
          .snapshots(includeMetadataChanges: true),
      uid,
      (snapshot) => snapshot.metadata.hasPendingWrites,
      (snapshot) => _list(snapshot, uid),
    );
  }

  @override
  Stream<DomainResult<FinancialTransaction>> watchTransaction(String id) {
    final uid = session.currentUser?.id;
    if (uid == null) {
      return Stream.value(const Failure(DomainErrorCode.unauthenticated));
    }
    try {
      _checkId(id);
      return _observe(
        _transaction(uid, id).snapshots(includeMetadataChanges: true),
        uid,
        (snapshot) => snapshot.metadata.hasPendingWrites,
        (snapshot) => _read(snapshot, uid),
      );
    } catch (error) {
      return Stream.value(Failure(_error(error)));
    }
  }

  Stream<DomainResult<T>> _observe<S, T>(
    Stream<S> source,
    String uid,
    bool Function(S) pending,
    T Function(S) decode,
  ) => source.transform(
    StreamTransformer<S, DomainResult<T>>.fromHandlers(
      handleData: (snapshot, sink) {
        try {
          _checkSession(uid);
          if (pending(snapshot)) return;
          sink.add(Success(decode(snapshot)));
        } catch (error) {
          sink.add(Failure(_error(error)));
        }
      },
      handleError: (error, stack, sink) => sink.add(Failure(_error(error))),
    ),
  );

  DomainErrorCode _error(Object error) {
    if (error is _TransactionFailure) return error.code;
    if (error is fs.FirebaseException) return mapFirebaseError(error.code);
    return DomainErrorCode.unknown;
  }
}

final class _TransactionFailure implements Exception {
  const _TransactionFailure(this.code);
  final DomainErrorCode code;
}
