import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';
import '../../../core/auth/auth_session.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/errors/firebase_error_mapper.dart';
import '../domain/contribution_validation.dart';
import '../domain/savings_contribution.dart';
import '../domain/savings_contribution_repository.dart';
import '../domain/savings_goal.dart';
import '../domain/savings_progress_calculator.dart';
import 'savings_contribution_codec.dart';
import 'savings_goal_codec.dart';

final class FirestoreSavingsContributionRepository
    implements SavingsContributionRepository {
  FirestoreSavingsContributionRepository(
    this.firestore,
    this.session, {
    this.codec = const SavingsContributionCodec(),
    String Function()? newId,
  }) : newId = newId ?? const Uuid().v4;
  final FirebaseFirestore firestore;
  final AuthSession session;
  final SavingsContributionCodec codec;
  final String Function() newId;

  DocumentReference<Map<String, dynamic>> _goal(String uid, String id) =>
      firestore.collection('users').doc(uid).collection('savingsGoals').doc(id);
  DocumentReference<Map<String, dynamic>> _ledger(String uid, String id) =>
      firestore
          .collection('users')
          .doc(uid)
          .collection('savingsContributions')
          .doc(id);

  void _checkSession(String uid) {
    if (session.currentUser?.id != uid) {
      throw const _ContributionFailure(DomainErrorCode.unauthenticated);
    }
  }

  void _checkId(String id) {
    if (id.isEmpty || id.contains('/') || id == '.' || id == '..') {
      throw const _ContributionFailure(DomainErrorCode.notFound);
    }
  }

  SavingsGoal _readGoal(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    String uid,
  ) {
    final result = const SavingsGoalCodec().decode(
      snapshot.id,
      snapshot.data(),
    );
    if (result is Failure<SavingsGoal>) throw _ContributionFailure(result.code);
    final goal = (result as Success<SavingsGoal>).value;
    if (!canContributeToGoal(uid, goal.ownerId)) {
      throw const _ContributionFailure(DomainErrorCode.permissionDenied);
    }
    return goal;
  }

  ContributionLedger _readLedger(
    String uid,
    String id,
    Map<String, dynamic>? data, {
    Object? legacyEntries,
  }) {
    final result = codec.decode(uid, id, data, legacyEntries: legacyEntries);
    if (result is Failure<ContributionLedger>) {
      throw _ContributionFailure(result.code);
    }
    return (result as Success<ContributionLedger>).value;
  }

  @override
  Future<DomainResult<void>> add({
    required String goalId,
    required int amount,
    required DateTime createdAt,
    String? requestId,
  }) async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    final validated = validateContributionAmount(amount);
    if (validated is Failure<int>) return Failure(validated.code);
    // Stable across Firestore's retries, so a retried callback cannot add twice.
    final contributionId = requestId ?? newId();
    try {
      _checkId(goalId);
      _checkId(contributionId);
      await firestore.runTransaction((transaction) async {
        _checkSession(uid);
        final goalSnapshot = await transaction.get(_goal(uid, goalId));
        final goal = _readGoal(goalSnapshot, uid);
        final ledgerSnapshot = await transaction.get(_ledger(uid, goalId));
        final previous = _readLedger(
          uid,
          goalId,
          ledgerSnapshot.data(),
          legacyEntries: goalSnapshot.data()?['contributions'],
        );
        if (previous.rawEntries.containsKey(contributionId)) {
          final existing = previous.contributions.firstWhere(
            (entry) => entry.id == contributionId,
          );
          if (existing.amount != amount) {
            throw const _ContributionFailure(
              DomainErrorCode.idempotencyConflict,
            );
          }
          return;
        }
        if (previous.totalAmount != goal.savedAmount) {
          throw const _ContributionFailure(DomainErrorCode.invalidData);
        }
        _checkSession(uid);
        final entries = {
          ...previous.rawEntries,
          contributionId: codec.encodeEntry(amount, createdAt),
        };
        final saved = calculateSavedAmount([
          ...previous.contributions.map((entry) => entry.amount),
          amount,
        ]);
        transaction.set(_ledger(uid, goalId), {
          'ownerId': uid,
          'goalId': goalId,
          'entries': entries,
          'totalAmount': saved,
          'lastContributionId': contributionId,
        });
        transaction.update(_goal(uid, goalId), {
          'savedAmount': saved,
          if (goalSnapshot.data()!.containsKey('contributions'))
            'contributions': FieldValue.delete(),
        });
      });
      _checkSession(uid);
      return const Success(null);
    } catch (error) {
      return Failure(_error(error));
    }
  }

  @override
  Future<DomainResult<List<SavingsContribution>>> getForGoal(
    String goalId,
  ) async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    try {
      _checkId(goalId);
      final goal = await _goal(
        uid,
        goalId,
      ).get(const GetOptions(source: Source.server));
      _readGoal(goal, uid);
      final ledger = await _ledger(
        uid,
        goalId,
      ).get(const GetOptions(source: Source.server));
      _checkSession(uid);
      return Success(
        _readLedger(
          uid,
          goalId,
          ledger.data(),
          legacyEntries: goal.data()?['contributions'],
        ).contributions,
      );
    } catch (error) {
      return Failure(_error(error));
    }
  }

  @override
  Stream<DomainResult<List<SavingsContribution>>> watchForGoal(String goalId) {
    final uid = session.currentUser?.id;
    if (uid == null) {
      return Stream.value(const Failure(DomainErrorCode.unauthenticated));
    }
    try {
      _checkId(goalId);
      final source = _ledger(uid, goalId)
          .snapshots(includeMetadataChanges: true)
          .asyncMap<DomainResult<List<SavingsContribution>>?>((snapshot) async {
            try {
              _checkSession(uid);
              if (snapshot.metadata.hasPendingWrites) return null;
              Map<String, dynamic>? legacy;
              if (!snapshot.exists) {
                final goal = await _goal(
                  uid,
                  goalId,
                ).get(const GetOptions(source: Source.server));
                _readGoal(goal, uid);
                legacy = goal.data();
              }
              _checkSession(uid);
              return Success(
                _readLedger(
                  uid,
                  goalId,
                  snapshot.data(),
                  legacyEntries: legacy?['contributions'],
                ).contributions,
              );
            } catch (error) {
              return Failure(_error(error));
            }
          });
      return source
          .where((event) => event != null)
          .cast<DomainResult<List<SavingsContribution>>>()
          .transform(
            StreamTransformer.fromHandlers(
              handleError: (error, stack, sink) =>
                  sink.add(Failure(_error(error))),
            ),
          );
    } catch (error) {
      return Stream.value(Failure(_error(error)));
    }
  }

  DomainErrorCode _error(Object error) {
    if (error is _ContributionFailure) return error.code;
    if (error is FirebaseException) return mapFirebaseError(error.code);
    return DomainErrorCode.unknown;
  }
}

final class _ContributionFailure implements Exception {
  const _ContributionFailure(this.code);
  final DomainErrorCode code;
}
