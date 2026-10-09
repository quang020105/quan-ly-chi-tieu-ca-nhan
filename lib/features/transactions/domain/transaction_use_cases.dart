import '../../../core/auth/auth_session.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/time/clock.dart';
import '../../categories/domain/category.dart';
import '../../categories/domain/category_repository.dart';
import 'financial_transaction.dart';
import 'transaction_category_validator.dart';
import 'transaction_fields_validator.dart';
import 'transaction_repository.dart';
import 'transaction_request_validation.dart';

final class TransactionCategoryResolver {
  const TransactionCategoryResolver(this.categories, this.validator);
  final CategoryRepository categories;
  final TransactionCategoryValidator validator;

  Future<DomainResult<TransactionDraft>> resolve(
    TransactionDraft draft,
    String uid,
  ) async {
    final result = await categories.get(draft.categoryId);
    if (result is Failure<Category>) {
      if (result.code == DomainErrorCode.notFound) {
        return const Failure(DomainErrorCode.transactionCategoryNotFound);
      }
      return Failure(result.code);
    }
    final category = (result as Success<Category>).value;
    if (category.id != draft.categoryId) {
      return const Failure(DomainErrorCode.invalidData);
    }
    final checked = validator.validate(category, uid, draft.type);
    if (checked is Failure<Category>) return Failure(checked.code);
    return Success(
      TransactionDraft(
        type: draft.type,
        amount: draft.amount,
        categoryId: draft.categoryId,
        categoryName: category.name,
        transactionDate: draft.transactionDate,
        note: draft.note,
      ),
    );
  }
}

final class CreateTransactionUseCase {
  const CreateTransactionUseCase(
    this.repository,
    this.categories,
    this.session,
    this.clock, {
    this.fields = const TransactionFieldsValidator(),
    this.category = const TransactionCategoryValidator(),
  });
  final TransactionRepository repository;
  final CategoryRepository categories;
  final AuthSession session;
  final Clock clock;
  final TransactionFieldsValidator fields;
  final TransactionCategoryValidator category;

  Future<DomainResult<void>> call(
    String requestId,
    TransactionInput input,
  ) async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    final request = validateTransactionRequestId(requestId);
    if (request is Failure<String>) return Failure(request.code);
    final checked = fields.validate(input, clock.today());
    if (checked is Failure<TransactionDraft>) return Failure(checked.code);
    final resolved = await TransactionCategoryResolver(
      categories,
      category,
    ).resolve((checked as Success<TransactionDraft>).value, uid);
    if (resolved is Failure<TransactionDraft>) return Failure(resolved.code);
    if (session.currentUser?.id != uid) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    return repository.create(
      requestId,
      (resolved as Success<TransactionDraft>).value,
    );
  }
}

final class UpdateTransactionUseCase {
  const UpdateTransactionUseCase(
    this.repository,
    this.categories,
    this.session,
    this.clock, {
    this.fields = const TransactionFieldsValidator(),
    this.category = const TransactionCategoryValidator(),
  });
  final TransactionRepository repository;
  final CategoryRepository categories;
  final AuthSession session;
  final Clock clock;
  final TransactionFieldsValidator fields;
  final TransactionCategoryValidator category;

  Future<DomainResult<void>> call(String id, TransactionInput input) async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    final checked = fields.validate(input, clock.today());
    if (checked is Failure<TransactionDraft>) return Failure(checked.code);
    final resolved = await TransactionCategoryResolver(
      categories,
      category,
    ).resolve((checked as Success<TransactionDraft>).value, uid);
    if (resolved is Failure<TransactionDraft>) return Failure(resolved.code);
    if (session.currentUser?.id != uid) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    return repository.update(id, (resolved as Success<TransactionDraft>).value);
  }
}

final class DeleteTransactionUseCase {
  const DeleteTransactionUseCase(this.repository, this.session);
  final TransactionRepository repository;
  final AuthSession session;
  Future<DomainResult<void>> call(String id) async {
    if (session.currentUser == null) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    return repository.delete(id);
  }
}

final class GetTransactionsUseCase {
  const GetTransactionsUseCase(this.repository, this.session);
  final TransactionRepository repository;
  final AuthSession session;

  Future<DomainResult<List<FinancialTransaction>>> call() async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    return _check(uid, await repository.getAll());
  }

  Stream<DomainResult<List<FinancialTransaction>>> watch() {
    final uid = session.currentUser?.id;
    if (uid == null) {
      return Stream.value(const Failure(DomainErrorCode.unauthenticated));
    }
    return repository.watchAll().map((result) => _check(uid, result));
  }

  DomainResult<List<FinancialTransaction>> _check(
    String uid,
    DomainResult<List<FinancialTransaction>> result,
  ) {
    if (session.currentUser?.id != uid) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    if (result is Success<List<FinancialTransaction>>) {
      for (final item in result.value) {
        if (item.ownerId != uid) {
          return const Failure(DomainErrorCode.permissionDenied);
        }
      }
    }
    return result;
  }
}

final class GetTransactionUseCase {
  const GetTransactionUseCase(this.repository, this.session);
  final TransactionRepository repository;
  final AuthSession session;

  Stream<DomainResult<FinancialTransaction>> call(String id) {
    final uid = session.currentUser?.id;
    if (uid == null) {
      return Stream.value(const Failure(DomainErrorCode.unauthenticated));
    }
    return repository.watchTransaction(id).map((result) {
      if (session.currentUser?.id != uid) {
        return const Failure(DomainErrorCode.unauthenticated);
      }
      if (result is Success<FinancialTransaction>) {
        if (result.value.ownerId != uid) {
          return const Failure(DomainErrorCode.permissionDenied);
        }
      }
      return result;
    });
  }
}
