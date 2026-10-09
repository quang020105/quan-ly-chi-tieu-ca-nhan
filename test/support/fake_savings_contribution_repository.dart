import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/data/savings_contribution_codec.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_contribution.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_goal.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_contribution_repository.dart';
import 'fake_savings_goal_repository.dart';

class FakeSavingsContributionRepository
    implements SavingsContributionRepository {
  FakeSavingsContributionRepository(this.goals);
  final FakeSavingsGoalRepository goals;
  final codec = const SavingsContributionCodec();
  DomainErrorCode? failure;
  Future<DomainResult<void>>? pending;
  List<SavingsContribution>? unsafeEntries;
  int writes = 0;
  int reads = 0;
  bool failAfterCommitOnce = false;

  DomainResult<List<SavingsContribution>> _read(String uid, String id) {
    if (failure != null) return Failure(failure!);
    if (unsafeEntries != null) return Success(unsafeEntries!);
    final goal = goals.documents['$uid/$id'];
    if (goal == null) return const Failure(DomainErrorCode.notFound);
    if (goal['ownerId'] != uid) {
      return const Failure(DomainErrorCode.permissionDenied);
    }
    final ledger = codec.decode(
      uid,
      id,
      goals.contributionDocuments['$uid/$id'],
      legacyEntries: goal['contributions'],
    );
    if (ledger is Failure<ContributionLedger>) return Failure(ledger.code);
    return Success((ledger as Success<ContributionLedger>).value.contributions);
  }

  @override
  Future<DomainResult<void>> add({
    required String goalId,
    required int amount,
    required DateTime createdAt,
    String? requestId,
  }) async {
    writes++;
    if (pending != null) {
      final result = await pending!;
      if (result is Failure<void>) return result;
    }
    if (failure != null) return Failure(failure!);
    final uid = goals.session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    final result = await goals.get(goalId);
    if (result is Failure<SavingsGoal>) return Failure(result.code);
    final entriesResult = _read(uid, goalId);
    if (entriesResult is Failure<List<SavingsContribution>>) {
      return Failure(entriesResult.code);
    }
    final original = goals.documents['$uid/$goalId']!;
    final ledgerResult =
        codec.decode(
              uid,
              goalId,
              goals.contributionDocuments['$uid/$goalId'],
              legacyEntries: original['contributions'],
            )
            as Success<ContributionLedger>;
    final ledger = ledgerResult.value;
    final id = requestId ?? 'contribution-$writes';
    if (ledger.rawEntries.containsKey(id)) {
      final existing = ledger.contributions.firstWhere(
        (entry) => entry.id == id,
      );
      if (existing.amount != amount) {
        return const Failure(DomainErrorCode.idempotencyConflict);
      }
      return const Success(null);
    }
    final total = ledger.totalAmount + amount;
    final nextLedger = {
      'ownerId': uid,
      'goalId': goalId,
      'entries': {
        ...ledger.rawEntries,
        id: codec.encodeEntry(amount, createdAt),
      },
      'totalAmount': total,
      'lastContributionId': id,
    };
    final nextGoal = {...original, 'savedAmount': total}
      ..remove('contributions');
    // Both prepared values commit together; failure above cannot persist either.
    goals.contributionDocuments['$uid/$goalId'] = nextLedger;
    goals.documents['$uid/$goalId'] = nextGoal;
    goals.notify();
    if (failAfterCommitOnce) {
      failAfterCommitOnce = false;
      return const Failure(DomainErrorCode.networkFailure);
    }
    return const Success(null);
  }

  @override
  Future<DomainResult<List<SavingsContribution>>> getForGoal(
    String goalId,
  ) async {
    reads++;
    final uid = goals.session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    return _read(uid, goalId);
  }

  @override
  Stream<DomainResult<List<SavingsContribution>>> watchForGoal(
    String goalId,
  ) async* {
    reads++;
    final uid = goals.session.currentUser?.id;
    if (uid == null) {
      yield const Failure(DomainErrorCode.unauthenticated);
      return;
    }
    yield _read(uid, goalId);
    yield* goals.changes.stream.map((_) => _read(uid, goalId));
  }
}
