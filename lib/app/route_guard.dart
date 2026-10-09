String? authRedirect({
  required String path,
  required bool isLoading,
  required bool hasError,
  required bool isSignedIn,
  String authenticatedLocation = '/dashboard',
}) {
  if (hasError) {
    if (path == '/session-error') return null;
    return '/session-error';
  }
  if (isLoading) {
    if (path == '/loading') return null;
    return '/loading';
  }
  final isPublic = switch (path) {
    '/login' || '/register' || '/forgot-password' => true,
    _ => false,
  };
  if (!isSignedIn) {
    if (isPublic) return null;
    return '/login';
  }
  if (isPublic ||
      path == '/loading' ||
      path == '/session-error' ||
      path == '/') {
    return authenticatedLocation;
  }
  return null;
}
