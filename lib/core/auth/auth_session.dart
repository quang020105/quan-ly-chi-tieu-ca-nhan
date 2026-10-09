final class AppUser {
  const AppUser({required this.id, required this.email, this.displayName});

  final String id;
  final String email;
  final String? displayName;
}

abstract interface class AuthSession {
  AppUser? get currentUser;
}
