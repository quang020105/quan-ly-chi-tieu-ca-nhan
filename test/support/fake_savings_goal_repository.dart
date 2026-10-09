import 'dart:async';
import 'package:quan_ly_chi_tieu_ca_nhan/core/auth/auth_session.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/data/savings_goal_codec.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_goal.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_goal_repository.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/savings_goals/domain/savings_validation.dart';

class FakeSavingsGoalRepository implements SavingsGoalRepository {
  FakeSavingsGoalRepository(this.session);
  final AuthSession session;
  final codec = const SavingsGoalCodec();
  final documents = <String, Map<String, dynamic>>{};
  final contributionDocuments = <String, Map<String, dynamic>>{};
  final changes = StreamController<void>.broadcast();
  DomainErrorCode? failure;
  Future<DomainResult<void>>? pending;
  List<SavingsGoal>? unsafeList;
  SavingsGoal? unsafeGoal;
  int writes = 0;
  int reads = 0;
  int _nextId = 0;
  bool failAfterCommitOnce = false;

  void seed(SavingsGoal goal, {Map<String, dynamic> contributions = const {}}) {
    documents['${goal.ownerId}/${goal.id}'] = {
      ...codec.newDocument(
        goal.ownerId,
        SavingsGoalDraft(
          name: goal.name,
          targetAmount: goal.targetAmount,
          deadline: goal.deadline,
        ),
      ),
      'savedAmount': goal.savedAmount,
      'contributions': contributions,
    };
  }

  void notify() => changes.add(null);

  DomainResult<SavingsGoal> _read(String uid, String id) {
    if (failure != null) return Failure(failure!);
    final result = codec.decode(id, documents['$uid/$id']);
    if (result is Success<SavingsGoal>) {
      final ownership = validateGoalOwnership(
        currentUserId: uid,
        ownerId: result.value.ownerId,
      );
      if (ownership is Failure<void>) return Failure(ownership.code);
    }
    return result;
  }

  @override
  Future<DomainResult<void>> create(
    SavingsGoalDraft draft, {
    String? requestId,
  }) async {
    writes++;
    if (pending != null) return pending!;
    if (failure != null) return Failure(failure!);
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    final id = requestId ?? 'goal-${_nextId++}';
    if (documents.containsKey('$uid/$id')) {
      final existing = _read(uid, id);
      if (existing is Failure<SavingsGoal>) return Failure(existing.code);
      final current = (existing as Success<SavingsGoal>).value;
      if (current.name != draft.name ||
          current.targetAmount != draft.targetAmount ||
          current.deadline != draft.deadline) {
        return const Failure(DomainErrorCode.idempotencyConflict);
      }
      return const Success(null);
    }
    documents['$uid/$id'] = codec.newDocument(uid, draft);
    notify();
    if (failAfterCommitOnce) {
      failAfterCommitOnce = false;
      return const Failure(DomainErrorCode.networkFailure);
    }
    return const Success(null);
  }

  @override
  Future<DomainResult<void>> update(String id, SavingsGoalDraft draft) async {
    writes++;
    if (failure != null) return Failure(failure!);
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    final original = _read(uid, id);
    if (original is Failure<SavingsGoal>) return Failure(original.code);
    documents['$uid/$id'] = {
      ...documents['$uid/$id']!,
      ...codec.editableFields(draft),
    };
    notify();
    return const Success(null);
  }

  @override
  Future<DomainResult<void>> delete(String id) async {
    writes++;
    if (failure != null) return Failure(failure!);
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    final original = _read(uid, id);
    if (original is Failure<SavingsGoal>) return Failure(original.code);
    documents.remove('$uid/$id');
    contributionDocuments.remove('$uid/$id');
    notify();
    return const Success(null);
  }

  @override
  Future<DomainResult<SavingsGoal>> get(String id) async {
    reads++;
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    if (unsafeGoal != null) return Success(unsafeGoal!);
    return _read(uid, id);
  }

  DomainResult<List<SavingsGoal>> _list(String uid) {
    if (failure != null) return Failure(failure!);
    if (unsafeList != null) return Success(unsafeList!);
    final goals = <SavingsGoal>[];
    for (final entry in documents.entries) {
      if (!entry.key.startsWith('$uid/')) continue;
      final goal = _read(uid, entry.key.substring(uid.length + 1));
      if (goal is Failure<SavingsGoal>) return Failure(goal.code);
      goals.add((goal as Success<SavingsGoal>).value);
    }
    return Success(goals);
  }

  @override
  Stream<DomainResult<List<SavingsGoal>>> watchAll() async* {
    reads++;
    final uid = session.currentUser?.id;
    if (uid == null) {
      yield const Failure(DomainErrorCode.unauthenticated);
      return;
    }
    yield _list(uid);
    yield* changes.stream.map((_) => _list(uid));
  }

  @override
  Stream<DomainResult<SavingsGoal>> watchGoal(String id) async* {
    reads++;
    final uid = session.currentUser?.id;
    if (uid == null) {
      yield const Failure(DomainErrorCode.unauthenticated);
      return;
    }
    DomainResult<SavingsGoal> read() {
      if (unsafeGoal != null) return Success(unsafeGoal!);
      return _read(uid, id);
    }

    yield read();
    yield* changes.stream.map((_) => read());
  }
}
