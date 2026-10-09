import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/errors/firebase_error_mapper.dart';
import '../domain/savings_goal.dart';
import '../domain/savings_goal_repository.dart';
import '../domain/savings_validation.dart';
import 'savings_goal_codec.dart';

final class FirestoreSavingsGoalRepository implements SavingsGoalRepository {
  const FirestoreSavingsGoalRepository(
    this.firestore,
    this.session, {
    this.codec = const SavingsGoalCodec(),
  });
  final FirebaseFirestore firestore;
  final AuthSession session;
  final SavingsGoalCodec codec;

  CollectionReference<Map<String, dynamic>> _collection(String uid) =>
      firestore.collection('users').doc(uid).collection('savingsGoals');

  void _checkSession(String uid) {
    if (session.currentUser?.id != uid) {
      throw const _GoalStorageFailure(DomainErrorCode.unauthenticated);
    }
  }

  void _checkId(String id) {
    if (id.isEmpty || id.contains('/') || id == '.' || id == '..') {
      throw const _GoalStorageFailure(DomainErrorCode.notFound);
    }
  }

  SavingsGoal _read(
    DocumentSnapshot<Map<String, dynamic>> document,
    String uid,
  ) {
    final result = codec.decode(document.id, document.data());
    if (result is Failure<SavingsGoal>) throw _GoalStorageFailure(result.code);
    final goal = (result as Success<SavingsGoal>).value;
    final ownership = validateGoalOwnership(
      currentUserId: uid,
      ownerId: goal.ownerId,
    );
    if (ownership is Failure<void>) throw _GoalStorageFailure(ownership.code);
    return goal;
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
    } on _GoalStorageFailure catch (error) {
      return Failure(error.code);
    } on FirebaseException catch (error) {
      return Failure(mapFirebaseError(error.code));
    } catch (_) {
      return const Failure(DomainErrorCode.unknown);
    }
  }

  @override
  Future<DomainResult<void>> create(
    SavingsGoalDraft draft, {
    String? requestId,
  }) => _write((uid) async {
    final document = _collection(uid).doc(requestId);
    _checkId(document.id);
    await firestore.runTransaction((transaction) async {
      _checkSession(uid);
      final existing = await transaction.get(document);
      if (existing.exists) {
        final current = _read(existing, uid);
        if (current.name != draft.name) {
          throw const _GoalStorageFailure(DomainErrorCode.idempotencyConflict);
        }
        if (current.targetAmount != draft.targetAmount) {
          throw const _GoalStorageFailure(DomainErrorCode.idempotencyConflict);
        }
        if (current.deadline != draft.deadline) {
          throw const _GoalStorageFailure(DomainErrorCode.idempotencyConflict);
        }
        return; // Never reset savedAmount on an acknowledged retry.
      }
      _checkSession(uid);
      transaction.set(document, codec.newDocument(uid, draft));
    });
  });

  @override
  Future<DomainResult<void>> update(
    String id,
    SavingsGoalDraft draft,
  ) => _write((uid) async {
    _checkId(id);
    final document = _collection(uid).doc(id);
    await firestore.runTransaction((transaction) async {
      _checkSession(uid);
      _read(await transaction.get(document), uid);
      _checkSession(uid);
      // Only editable fields change; no reset of saved amount/contributions.
      transaction.update(document, codec.editableFields(draft));
    });
  });

  @override
  Future<DomainResult<void>> delete(String id) => _write((uid) async {
    _checkId(id);
    final document = _collection(uid).doc(id);
    await firestore.runTransaction((transaction) async {
      _checkSession(uid);
      _read(await transaction.get(document), uid);
      final ledger = firestore
          .collection('users')
          .doc(uid)
          .collection('savingsContributions')
          .doc(id);
      final related = await transaction.get(ledger);
      if (related.exists && related.data()?['ownerId'] != uid) {
        throw const _GoalStorageFailure(DomainErrorCode.permissionDenied);
      }
      _checkSession(uid);
      transaction.delete(ledger);
      // Delete the separate contribution history and goal in the same commit.
      transaction.delete(document);
    });
  });

  @override
  Future<DomainResult<SavingsGoal>> get(String id) async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    try {
      _checkId(id);
      final snapshot = await _collection(
        uid,
      ).doc(id).get(const GetOptions(source: Source.server));
      _checkSession(uid);
      return Success(_read(snapshot, uid));
    } catch (error) {
      return Failure(_errorCode(error));
    }
  }

  @override
  Stream<DomainResult<List<SavingsGoal>>> watchAll() {
    final uid = session.currentUser?.id;
    if (uid == null) {
      return Stream.value(const Failure(DomainErrorCode.unauthenticated));
    }
    try {
      final query = _collection(uid).where('ownerId', isEqualTo: uid);
      return _observe<QuerySnapshot<Map<String, dynamic>>, List<SavingsGoal>>(
        query.snapshots(includeMetadataChanges: true),
        uid,
        (snapshot) => snapshot.metadata.hasPendingWrites,
        (snapshot) {
          final goals = snapshot.docs.map((doc) => _read(doc, uid)).toList();
          goals.sort((left, right) => left.name.compareTo(right.name));
          return List.unmodifiable(goals);
        },
      );
    } catch (error) {
      return Stream.value(Failure(_errorCode(error)));
    }
  }

  @override
  Stream<DomainResult<SavingsGoal>> watchGoal(String id) {
    final uid = session.currentUser?.id;
    if (uid == null) {
      return Stream.value(const Failure(DomainErrorCode.unauthenticated));
    }
    try {
      _checkId(id);
      return _observe<DocumentSnapshot<Map<String, dynamic>>, SavingsGoal>(
        _collection(uid).doc(id).snapshots(includeMetadataChanges: true),
        uid,
        (snapshot) => snapshot.metadata.hasPendingWrites,
        (snapshot) => _read(snapshot, uid),
      );
    } catch (error) {
      return Stream.value(Failure(_errorCode(error)));
    }
  }

  // A transformer propagates cancellation directly to Firestore even when
  // no further snapshot arrives (e.g. leaving a detail screen).
  Stream<DomainResult<T>> _observe<S, T>(
    Stream<S> source,
    String uid,
    bool Function(S) hasPendingWrites,
    T Function(S) decode,
  ) {
    return source.transform(
      StreamTransformer<S, DomainResult<T>>.fromHandlers(
        handleData: (snapshot, sink) {
          try {
            _checkSession(uid);
            if (hasPendingWrites(snapshot)) return;
            sink.add(Success(decode(snapshot)));
          } catch (error) {
            sink.add(Failure(_errorCode(error)));
          }
        },
        handleError: (error, stackTrace, sink) =>
            sink.add(Failure(_errorCode(error))),
      ),
    );
  }

  DomainErrorCode _errorCode(Object error) {
    if (error is _GoalStorageFailure) return error.code;
    if (error is FirebaseException) return mapFirebaseError(error.code);
    return DomainErrorCode.unknown;
  }
}

final class _GoalStorageFailure implements Exception {
  const _GoalStorageFailure(this.code);
  final DomainErrorCode code;
}
