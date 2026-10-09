import 'dart:async';
import 'package:quan_ly_chi_tieu_ca_nhan/core/auth/auth_session.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category_repository.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/domain/budget.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/domain/budget_repository.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/domain/budget_scope_validator.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/budgets/domain/budget_use_cases.dart';

class FakeBudgetRepository implements BudgetRepository {
  FakeBudgetRepository(this.session, this.categories);
  final AuthSession session;
  final CategoryRepository categories;
  final records = <String, Budget>{};
  final changes = StreamController<void>.broadcast();
  DomainErrorCode? failure;
  List<Budget>? unsafeList;
  int writes = 0, reads = 0;
  void seed(Budget value) => records['${value.ownerId}/${value.id}'] = value;
  Future<DomainResult<void>> _save(
    String id,
    BudgetDraft draft,
    bool update,
  ) async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    if (failure != null) return Failure(failure!);
    final checked = const BudgetFieldsValidator().validate(
      BudgetInput(
        month: draft.period.month,
        year: draft.period.year,
        scope: draft.selection.scope.name,
        categoryId: draft.selection.categoryId,
        limitAmount: draft.limitAmount,
      ),
    );
    if (checked is Failure<BudgetDraft>) return Failure(checked.code);
    final previous = records['$uid/$id'];
    if (update) {
      if (previous == null) return const Failure(DomainErrorCode.notFound);
      if (previous.ownerId != uid) {
        return const Failure(DomainErrorCode.permissionDenied);
      }
    } else if (previous != null) {
      if (sameBudgetDraft(previous.draft, draft)) return const Success(null);
      return const Failure(DomainErrorCode.idempotencyConflict);
    }
    if (draft.selection.scope == BudgetScope.category) {
      final category = await categories.get(draft.selection.categoryId!);
      if (category is Failure<Category>) return Failure(category.code);
      final valid = const BudgetScopeValidator().validate(
        draft.selection,
        (category as Success<Category>).value,
        uid,
      );
      if (valid is Failure<BudgetScopeSelection>) return Failure(valid.code);
    }
    if (session.currentUser?.id != uid) {
      return const Failure(DomainErrorCode.unauthenticated);
    }
    writes++;
    seed(Budget(id: id, ownerId: uid, draft: draft));
    changes.add(null);
    return const Success(null);
  }

  @override
  Future<DomainResult<void>> create(String id, BudgetDraft draft) =>
      _save(id, draft, false);
  @override
  Future<DomainResult<void>> update(String id, BudgetDraft draft) =>
      _save(id, draft, true);
  @override
  Future<DomainResult<void>> delete(String id) async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    if (failure != null) return Failure(failure!);
    final previous = records['$uid/$id'];
    if (previous == null) return const Failure(DomainErrorCode.notFound);
    if (previous.ownerId != uid) {
      return const Failure(DomainErrorCode.permissionDenied);
    }
    writes++;
    records.remove('$uid/$id');
    changes.add(null);
    return const Success(null);
  }

  @override
  Future<DomainResult<List<Budget>>> getAll() async {
    reads++;
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    if (failure != null) return Failure(failure!);
    return Success(
      unsafeList ??
          records.values.where((value) => value.ownerId == uid).toList(),
    );
  }

  @override
  Stream<DomainResult<List<Budget>>> watchAll() async* {
    final uid = session.currentUser?.id;
    yield await getAll();
    yield* changes.stream.asyncMap((_) async {
      if (session.currentUser?.id != uid) {
        return const Failure(DomainErrorCode.unauthenticated);
      }
      return getAll();
    });
  }
}
