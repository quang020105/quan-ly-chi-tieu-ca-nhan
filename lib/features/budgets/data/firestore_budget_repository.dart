import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart' as fs;
import '../../../core/auth/auth_session.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/errors/firebase_error_mapper.dart';
import '../../categories/domain/category.dart';
import '../../categories/domain/category_validation.dart';
import '../../transactions/domain/transaction_request_validation.dart';
import '../domain/budget.dart';
import '../domain/budget_repository.dart';
import '../domain/budget_scope_validator.dart';
import '../domain/budget_use_cases.dart';
import 'budget_codec.dart';

final class FirestoreBudgetRepository implements BudgetRepository {
  const FirestoreBudgetRepository(this.firestore, this.session);
  final fs.FirebaseFirestore firestore;
  final AuthSession session;
  final codec = const BudgetCodec();
  fs.CollectionReference<Map<String, dynamic>> _collection(
    String uid,
    String name,
  ) => firestore.collection('users').doc(uid).collection(name);
  fs.DocumentReference<Map<String, dynamic>> _budget(String uid, String id) =>
      _collection(uid, 'budgets').doc(id);
  T _value<T>(DomainResult<T> result) {
    if (result is Failure<T>) throw _BudgetFailure(result.code);
    return (result as Success<T>).value;
  }

  void _session(String uid) {
    if (session.currentUser?.id != uid) {
      throw const _BudgetFailure(DomainErrorCode.unauthenticated);
    }
  }

  void _id(String id) {
    if (validateTransactionRequestId(id) is Failure<String>) {
      throw const _BudgetFailure(DomainErrorCode.notFound);
    }
  }

  Budget _read(fs.DocumentSnapshot<Map<String, dynamic>> doc, String uid) {
    final value = _value(codec.decode(doc.id, doc.data()));
    if (value.ownerId != uid) {
      throw const _BudgetFailure(DomainErrorCode.permissionDenied);
    }
    return value;
  }

  Future<DomainResult<T>> _run<T>(Future<T> Function(String uid) action) async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    try {
      final result = await action(uid);
      _session(uid);
      return Success(result);
    } catch (error) {
      return Failure(_error(error));
    }
  }

  DomainErrorCode _error(Object error) {
    if (error is _BudgetFailure) return error.code;
    if (error is fs.FirebaseException) return mapFirebaseError(error.code);
    return DomainErrorCode.unknown;
  }

  Category _category(
    fs.DocumentSnapshot<Map<String, dynamic>> doc,
    String uid,
    BudgetScopeSelection selected,
  ) {
    final data = doc.data();
    if (data == null) {
      throw const _BudgetFailure(DomainErrorCode.budgetCategoryNotFound);
    }
    final owner = data['ownerId'], name = data['name'], rawType = data['type'];
    if (owner != uid) {
      throw const _BudgetFailure(DomainErrorCode.permissionDenied);
    }
    if (name is! String) {
      throw const _BudgetFailure(DomainErrorCode.invalidData);
    }
    if (rawType is! String) {
      throw const _BudgetFailure(DomainErrorCode.invalidData);
    }
    final category = Category(
      id: doc.id,
      ownerId: uid,
      name: name,
      type: _value(validateCategoryType(rawType)),
    );
    _value(const BudgetScopeValidator().validate(selected, category, uid));
    return category;
  }

  Future<DomainResult<void>> _save(String id, BudgetDraft draft, bool update) =>
      _run((uid) async {
        _id(id);
        _value(
          const BudgetFieldsValidator().validate(
            BudgetInput(
              month: draft.period.month,
              year: draft.period.year,
              scope: draft.selection.scope.name,
              categoryId: draft.selection.categoryId,
              limitAmount: draft.limitAmount,
            ),
          ),
        );
        await firestore.runTransaction((tx) async {
          _session(uid);
          final existing = await tx.get(_budget(uid, id));
          if (update) {
            _read(existing, uid);
          } else if (existing.exists) {
            final previous = _read(existing, uid);
            if (!sameBudgetDraft(previous.draft, draft)) {
              throw const _BudgetFailure(DomainErrorCode.idempotencyConflict);
            }
            return;
          }
          var name = '';
          if (draft.selection.scope == BudgetScope.category) {
            _id(draft.selection.categoryId!);
            final category = _category(
              await tx.get(
                _collection(uid, 'categories').doc(draft.selection.categoryId),
              ),
              uid,
              draft.selection,
            );
            name = category.name;
          }
          _session(uid);
          tx.set(
            _budget(uid, id),
            codec.document(
              uid,
              BudgetDraft(
                period: draft.period,
                selection: draft.selection,
                limitAmount: draft.limitAmount,
                categoryName: name,
              ),
            ),
          );
        });
      });
  @override
  Future<DomainResult<void>> create(String id, BudgetDraft draft) =>
      _save(id, draft, false);
  @override
  Future<DomainResult<void>> update(String id, BudgetDraft draft) =>
      _save(id, draft, true);
  @override
  Future<DomainResult<void>> delete(String id) => _run((uid) async {
    _id(id);
    await firestore.runTransaction((tx) async {
      _session(uid);
      _read(await tx.get(_budget(uid, id)), uid);
      _session(uid);
      tx.delete(_budget(uid, id));
    });
  });
  List<Budget> _list(
    fs.QuerySnapshot<Map<String, dynamic>> snapshot,
    String uid,
  ) {
    final values = snapshot.docs.map((doc) => _read(doc, uid)).toList();
    values.sort((left, right) {
      final year = right.draft.period.year.compareTo(left.draft.period.year);
      if (year != 0) return year;
      final month = right.draft.period.month.compareTo(left.draft.period.month);
      if (month != 0) return month;
      return left.id.compareTo(right.id);
    });
    return List.unmodifiable(values);
  }

  @override
  Future<DomainResult<List<Budget>>> getAll() => _run(
    (uid) async => _list(
      await _collection(uid, 'budgets')
          .where('ownerId', isEqualTo: uid)
          .get(const fs.GetOptions(source: fs.Source.server)),
      uid,
    ),
  );
  @override
  Stream<DomainResult<List<Budget>>> watchAll() {
    final uid = session.currentUser?.id;
    if (uid == null) {
      return Stream.value(const Failure(DomainErrorCode.unauthenticated));
    }
    return _collection(uid, 'budgets')
        .where('ownerId', isEqualTo: uid)
        .snapshots(includeMetadataChanges: true)
        .transform(
          StreamTransformer.fromHandlers(
            handleData: (snapshot, sink) {
              try {
                _session(uid);
                if (snapshot.metadata.hasPendingWrites) return;
                sink.add(Success(_list(snapshot, uid)));
              } catch (error) {
                sink.add(Failure(_error(error)));
              }
            },
            handleError: (error, stack, sink) =>
                sink.add(Failure(_error(error))),
          ),
        );
  }
}

final class _BudgetFailure implements Exception {
  const _BudgetFailure(this.code);
  final DomainErrorCode code;
}
