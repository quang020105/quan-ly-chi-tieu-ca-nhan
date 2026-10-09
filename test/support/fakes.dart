import 'dart:async';

import 'package:quan_ly_chi_tieu_ca_nhan/core/auth/auth_session.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/core/errors/domain_result.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/auth/domain/auth_repository.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/categories/domain/category_repository.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/features/profile/domain/profile_repository.dart';

const userA = AppUser(id: 'user-a', email: 'a@example.com', displayName: 'An');
const userB = AppUser(
  id: 'user-b',
  email: 'b@example.com',
  displayName: 'Bình',
);

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository([this.currentUser]);
  @override
  AppUser? currentUser;
  final changes = StreamController<AppUser?>.broadcast();
  DomainErrorCode? failure;
  Future<DomainResult<void>>? pending;
  int calls = 0;
  String? lastEmail;
  String? lastPassword;
  String? lastAction;

  void setUser(AppUser? value) {
    currentUser = value;
    changes.add(value);
  }

  @override
  Stream<AppUser?> watchUser() async* {
    yield currentUser;
    yield* changes.stream;
  }

  Future<DomainResult<void>> _auth(
    String action,
    String email,
    String password,
  ) async {
    calls++;
    lastAction = action;
    lastEmail = email;
    lastPassword = password;
    if (pending != null) return pending!;
    if (failure != null) return Failure(failure!);
    setUser(AppUser(id: 'user-a', email: email));
    return const Success(null);
  }

  @override
  Future<DomainResult<void>> register(String email, String password) =>
      _auth('register', email, password);
  @override
  Future<DomainResult<void>> signIn(String email, String password) =>
      _auth('signIn', email, password);
  @override
  Future<DomainResult<void>> sendPasswordReset(String email) async {
    calls++;
    lastEmail = email;
    lastAction = 'reset';
    if (failure != null) return Failure(failure!);
    return const Success(null);
  }

  @override
  Future<DomainResult<void>> signOut() async {
    calls++;
    lastAction = 'signOut';
    if (failure != null) return Failure(failure!);
    setUser(null);
    return const Success(null);
  }
}

class FakeCategoryRepository implements CategoryRepository {
  FakeCategoryRepository(this.session);
  final AuthSession session;
  final List<Category> records = [];
  final changes = StreamController<DomainResult<List<Category>>>.broadcast();
  DomainErrorCode? failure;
  int calls = 0;
  int _nextId = 0;
  Category? unsafeCategory;
  bool failAfterCommitOnce = false;

  List<Category> get owned =>
      records.where((item) => item.ownerId == session.currentUser?.id).toList();

  void notify() => changes.add(Success(owned));

  @override
  Future<DomainResult<void>> create(
    String name,
    CategoryType type, {
    String? requestId,
  }) async {
    calls++;
    if (failure != null) return Failure(failure!);
    final uid = session.currentUser?.id;
    if (uid == null) return const Failure(DomainErrorCode.unauthenticated);
    final id = requestId ?? 'category-${_nextId++}';
    final index = _index(id);
    if (index >= 0) {
      final existing = records[index];
      if (existing.name != name || existing.type != type) {
        return const Failure(DomainErrorCode.idempotencyConflict);
      }
      return const Success(null);
    }
    records.add(Category(id: id, ownerId: uid, name: name, type: type));
    notify();
    if (failAfterCommitOnce) {
      failAfterCommitOnce = false;
      return const Failure(DomainErrorCode.networkFailure);
    }
    return const Success(null);
  }

  int _index(String id) => records.indexWhere(
    (item) => item.id == id && item.ownerId == session.currentUser?.id,
  );

  @override
  Future<DomainResult<void>> update(
    String id,
    String name,
    CategoryType type,
  ) async {
    calls++;
    if (failure != null) return Failure(failure!);
    final index = _index(id);
    if (index < 0) return const Failure(DomainErrorCode.notFound);
    records[index] = Category(
      id: id,
      ownerId: records[index].ownerId,
      name: name,
      type: type,
    );
    notify();
    return const Success(null);
  }

  @override
  Future<DomainResult<void>> delete(String id) async {
    calls++;
    if (failure != null) return Failure(failure!);
    final index = _index(id);
    if (index < 0) return const Failure(DomainErrorCode.notFound);
    records.removeAt(index);
    notify();
    return const Success(null);
  }

  @override
  Future<DomainResult<Category>> get(String id) async {
    calls++;
    if (failure != null) return Failure(failure!);
    if (unsafeCategory != null) return Success(unsafeCategory!);
    final index = _index(id);
    if (index < 0) return const Failure(DomainErrorCode.notFound);
    return Success(records[index]);
  }

  @override
  Stream<DomainResult<List<Category>>> watch() async* {
    calls++;
    if (failure != null) {
      yield Failure(failure!);
      return;
    }
    yield Success(owned);
    yield* changes.stream;
  }
}

class FakeProfileRepository implements ProfileRepository {
  FakeProfileRepository(this.auth);
  final FakeAuthRepository auth;
  DomainErrorCode? failure;
  int calls = 0;

  @override
  Future<DomainResult<void>> updateDisplayName(String displayName) async {
    calls++;
    if (failure != null) return Failure(failure!);
    final user = auth.currentUser;
    if (user == null) return const Failure(DomainErrorCode.unauthenticated);
    auth.setUser(
      AppUser(id: user.id, email: user.email, displayName: displayName),
    );
    return const Success(null);
  }
}
