import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/errors/domain_result.dart';
import '../../../core/errors/firebase_error_mapper.dart';
import '../domain/category.dart';
import '../domain/category_repository.dart';
import '../domain/category_validation.dart';

final class FirestoreCategoryRepository implements CategoryRepository {
  const FirestoreCategoryRepository(this.firestore, this.session);
  final FirebaseFirestore firestore;
  final AuthSession session;

  CollectionReference<Map<String, dynamic>> _collection(String uid) =>
      firestore.collection('users').doc(uid).collection('categories');

  void _checkSession(String uid) {
    if (session.currentUser?.id != uid) {
      throw const _CategoryFailure(DomainErrorCode.unauthenticated);
    }
  }

  void _checkId(String id) {
    if (id.isEmpty || id.contains('/') || id == '.' || id == '..') {
      throw const _CategoryFailure(DomainErrorCode.notFound);
    }
  }

  Category _decode(DocumentSnapshot<Map<String, dynamic>> doc, String uid) {
    final data = doc.data();
    if (data == null) throw const _CategoryFailure(DomainErrorCode.notFound);
    if (data['ownerId'] != uid) {
      throw const _CategoryFailure(DomainErrorCode.permissionDenied);
    }
    final name = data['name'];
    final type = data['type'];
    if (name is! String || type is! String) {
      throw const _CategoryFailure(DomainErrorCode.invalidData);
    }
    final validName = validateCategoryName(name);
    final validType = validateCategoryType(type);
    if (validName is! Success<String> || validType is! Success<CategoryType>) {
      throw const _CategoryFailure(DomainErrorCode.invalidData);
    }
    return Category(
      id: doc.id,
      ownerId: uid,
      name: name,
      type: validType.value,
    );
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
    } on _CategoryFailure catch (error) {
      return Failure(error.code);
    } on FirebaseException catch (error) {
      return Failure(mapFirebaseError(error.code));
    } catch (_) {
      return const Failure(DomainErrorCode.unknown);
    }
  }

  @override
  Future<DomainResult<void>> create(
    String name,
    CategoryType type, {
    String? requestId,
  }) => _write((uid) async {
    final document = _collection(uid).doc(requestId);
    _checkId(document.id);
    await firestore.runTransaction((transaction) async {
      _checkSession(uid);
      final existing = await transaction.get(document);
      if (existing.exists) {
        final current = _decode(existing, uid);
        if (current.name != name || current.type != type) {
          throw const _CategoryFailure(DomainErrorCode.idempotencyConflict);
        }
        return;
      }
      _checkSession(uid);
      transaction.set(document, {
        'ownerId': uid,
        'name': name,
        'type': type.name,
      });
    });
  });

  @override
  Future<DomainResult<void>> update(
    String id,
    String name,
    CategoryType type,
  ) => _write((uid) async {
    _checkId(id);
    final document = _collection(uid).doc(id);
    await firestore.runTransaction((transaction) async {
      _checkSession(uid);
      _decode(await transaction.get(document), uid);
      _checkSession(uid);
      transaction.update(document, {'name': name, 'type': type.name});
    });
  });

  @override
  Future<DomainResult<void>> delete(String id) => _write((uid) async {
    _checkId(id);
    final document = _collection(uid).doc(id);
    await firestore.runTransaction((transaction) async {
      _checkSession(uid);
      _decode(await transaction.get(document), uid);
      _checkSession(uid);
      transaction.delete(document);
    });
  });

  @override
  Future<DomainResult<Category>> get(String id) async {
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    try {
      _checkId(id);
      final snapshot = await _collection(
        uid,
      ).doc(id).get(const GetOptions(source: Source.server));
      _checkSession(uid);
      return Success(_decode(snapshot, uid));
    } on _CategoryFailure catch (error) {
      return Failure(error.code);
    } on FirebaseException catch (error) {
      return Failure(mapFirebaseError(error.code));
    } catch (_) {
      return const Failure(DomainErrorCode.unknown);
    }
  }

  @override
  Stream<DomainResult<List<Category>>> watch() async* {
    final uid = session.currentUser?.id;
    if (uid == null) {
      yield const Failure(DomainErrorCode.unauthenticated);
      return;
    }
    try {
      final query = _collection(uid).where('ownerId', isEqualTo: uid);
      await for (final snapshot in query.snapshots(
        includeMetadataChanges: true,
      )) {
        _checkSession(uid);
        // Do not present an unacknowledged local write as saved data.
        if (snapshot.metadata.hasPendingWrites) continue;
        final categories = snapshot.docs
            .map((doc) => _decode(doc, uid))
            .toList();
        categories.sort((left, right) => left.name.compareTo(right.name));
        yield Success(List.unmodifiable(categories));
      }
    } on _CategoryFailure catch (error) {
      yield Failure(error.code);
    } on FirebaseException catch (error) {
      yield Failure(mapFirebaseError(error.code));
    } catch (_) {
      yield const Failure(DomainErrorCode.unknown);
    }
  }
}

final class _CategoryFailure implements Exception {
  const _CategoryFailure(this.code);
  final DomainErrorCode code;
}
