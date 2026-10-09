import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_chi_tieu_ca_nhan/app/route_guard.dart';

void main() {
  String? redirect(
    String path, {
    bool signedIn = false,
    bool loading = false,
    bool error = false,
  }) => authRedirect(
    path: path,
    isLoading: loading,
    hasError: error,
    isSignedIn: signedIn,
  );

  test('signed-out users cannot access any business route', () {
    for (final path in [
      '/categories',
      '/profile',
      '/recurring',
      '/budgets',
      '/dashboard',
      '/reports',
      '/anything',
      '/loading',
    ]) {
      expect(redirect(path), '/login');
    }
    for (final path in ['/login', '/register', '/forgot-password']) {
      expect(redirect(path), isNull);
      expect(redirect(path, signedIn: true), '/dashboard');
    }
  });
  test('session restore and errors never expose protected screens', () {
    expect(redirect('/profile', loading: true), '/loading');
    expect(redirect('/loading', loading: true), isNull);
    expect(redirect('/profile', signedIn: true, error: true), '/session-error');
    expect(redirect('/session-error', error: true), isNull);
    expect(redirect('/loading', signedIn: true), '/dashboard');
    expect(redirect('/session-error', signedIn: true), '/dashboard');
    expect(redirect('/profile', signedIn: true), isNull);
    expect(redirect('/categories', signedIn: true), isNull);
  });
}
