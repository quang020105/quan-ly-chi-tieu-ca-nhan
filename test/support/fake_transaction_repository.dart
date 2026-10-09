import 'dart:async';
import 'package:quan_ly_chi_tieu_ca_nhan/core/auth/auth_session.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/time/clock.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category_repository.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/data/transaction_codec.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/financial_transaction.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/transaction_category_validator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/transaction_repository.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/transactions/domain/transaction_request_validation.dart';

class FakeTransactionRepository implements TransactionRepository {
  FakeTransactionRepository(this.session, this.categories, this.clock);
  final AuthSession session;
  final CategoryRepository categories;
  final Clock clock;
  final codec = const TransactionCodec();
  final documents = <String, Map<String, dynamic>>{};
  final receipts = <String, Map<String, dynamic>>{};
  final changes = StreamController<void>.broadcast();
  DomainErrorCode? failure;
  Future<DomainResult<void>>? pending;
  bool failAfterCommitOnce = false;
  List<FinancialTransaction>? unsafeList;
  int writes = 0;
  int reads = 0;
  Future<void> _queue = Future.value();

  Future<DomainResult<void>> _atomic(
    Future<DomainResult<void>> Function() action,
  ) async {
    final previous = _queue;
    final complete = Completer<void>();
    _queue = complete.future;
    await previous;
    try {
      return await action();
    } finally {
      complete.complete();
    }
  }

  void seed(String uid, String id, TransactionDraft draft) =>
      documents['$uid/$id'] = codec.document(uid, id, draft);
  void notify() => changes.add(null);

  Future<DomainResult<Category>> _category(
    String uid,
    TransactionDraft draft,
  ) async {
    final result = await categories.get(draft.categoryId);
    if (result is Failure<Category>) {
      if (result.code == DomainErrorCode.notFound) {
        return const Failure(DomainErrorCode.transactionCategoryNotFound);
      }
      return result;
    }
    return validateCategoryForTransaction(
      (result as Success<Category>).value,
      uid,
      draft.type,
    );
  }

  @override
  Future<DomainResult<void>> create(
    String requestId,
    TransactionDraft draft,
  ) async {
    writes++;
    if (pending != null) {
      final result = await pending!;
      if (result is Failure<void>) return result;
    }
    return _atomic(() async {
      if (failure != null) return Failure(failure!);
      final uid = session.currentUser?.id;
      if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
      final key = '$uid/$requestId';
      if (receipts.containsKey(key)) {
        final original =
            codec.decodeDraft(receipts[key]!['payload'] as Map<String, dynamic>)
                as Success<TransactionDraft>;
        if (!sameTransactionRequest(original.value, draft)) {
          return const Failure(DomainErrorCode.idempotencyConflict);
        }
        return const Success(null);
      }
      final category = await _category(uid, draft);
      if (category is Failure<Category>) return Failure(category.code);
      if (session.currentUser?.id != uid) {
        return const Failure(DomainErrorCode.unauthenticated);
      }
      documents[key] = codec.document(uid, requestId, draft);
      receipts[key] = codec.receipt(uid, requestId, draft);
      notify();
      if (failAfterCommitOnce) {
        failAfterCommitOnce = false;
        return const Failure(DomainErrorCode.networkFailure);
      }
      return const Success(null);
    });
  }

  DomainResult<FinancialTransaction> _read(String uid, String id) {
    if (failure != null) return Failure(failure!);
    final decoded = codec.decode(id, documents['$uid/$id']);
    if (decoded is Success<FinancialTransaction>) {
      if (decoded.value.ownerId != uid) {
        return const Failure(DomainErrorCode.permissionDenied);
      }
    }
    return decoded;
  }

  @override
  Future<DomainResult<void>> update(String id, TransactionDraft draft) async {
    writes++;
    return _atomic(() async {
      if (failure != null) return Failure(failure!);
      final uid = session.currentUser?.id;
      if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
      final original = _read(uid, id);
      if (original is Failure<FinancialTransaction>) {
        return Failure(original.code);
      }
      final category = await _category(uid, draft);
      if (category is Failure<Category>) return Failure(category.code);
      documents['$uid/$id'] = codec.document(
        uid,
        (original as Success<FinancialTransaction>).value.requestId,
        draft,
      );
      notify();
      return const Success(null);
    });
  }

  @override
  Future<DomainResult<void>> delete(String id) async {
    writes++;
    if (failure != null) return Failure(failure!);
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    final result = _read(uid, id);
    if (result is Failure<FinancialTransaction>) return Failure(result.code);
    documents.remove('$uid/$id');
    notify();
    return const Success(null);
  }

  @override
  Future<DomainResult<FinancialTransaction>> get(String id) async {
    reads++;
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    return _read(uid, id);
  }

  DomainResult<List<FinancialTransaction>> _list(String uid) {
    if (failure != null) return Failure(failure!);
    if (unsafeList != null) return Success(unsafeList!);
    final result = <FinancialTransaction>[];
    for (final key in documents.keys) {
      if (!key.startsWith('$uid/')) continue;
      final item = _read(uid, key.substring(uid.length + 1));
      if (item is Failure<FinancialTransaction>) return Failure(item.code);
      result.add((item as Success<FinancialTransaction>).value);
    }
    return Success(result);
  }

  @override
  Future<DomainResult<List<FinancialTransaction>>> getAll() async {
    reads++;
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    return _list(uid);
  }

  @override
  Stream<DomainResult<List<FinancialTransaction>>> watchAll() async* {
    final uid = session.currentUser?.id;
    if (uid == null) {
      yield const Failure(DomainErrorCode.unauthenticated);
      return;
    }
    yield _list(uid);
    yield* changes.stream.map((_) => _list(uid));
  }

  @override
  Stream<DomainResult<FinancialTransaction>> watchTransaction(
    String id,
  ) async* {
    final uid = session.currentUser?.id;
    if (uid == null) {
      yield const Failure(DomainErrorCode.unauthenticated);
      return;
    }
    yield _read(uid, id);
    yield* changes.stream.map((_) => _read(uid, id));
  }
}
