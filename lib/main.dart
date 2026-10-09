import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/bootstrap.dart';
import 'app/providers.dart';
import 'firebase_options.dart';

const _emulatorHost = String.fromEnvironment('FIREBASE_EMULATOR_HOST');
const _useEmulator = kDebugMode && _emulatorHost != '';
const _emulatorAppName = 'personal-expense-emulator';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    AppBootstrap(
      initialize: initializeFirebase,
      child: ProviderScope(
        overrides: [
          if (_useEmulator) ...[
            firebaseAuthProvider.overrideWith(
              (ref) =>
                  FirebaseAuth.instanceFor(app: Firebase.app(_emulatorAppName)),
            ),
            firestoreProvider.overrideWith(
              (ref) => FirebaseFirestore.instanceFor(
                app: Firebase.app(_emulatorAppName),
              ),
            ),
          ],
        ],
        // Firebase Auth's web emulator warning is fixed at the viewport bottom.
        // Reserve its space in debug only so navigation labels remain visible.
        child: const Padding(
          padding: EdgeInsets.only(bottom: _useEmulator && kIsWeb ? 24 : 0),
          child: PersonalExpenseApp(),
        ),
      ),
    ),
  );
}

Future<void> initializeFirebase() async {
  final platform = DefaultFirebaseOptions.currentPlatform;
  final options = _useEmulator
      ? FirebaseOptions(
          apiKey: 'fake-key',
          appId: platform.appId,
          messagingSenderId: platform.messagingSenderId,
          projectId: 'demo-personal-expense',
        )
      : platform;
  // A named debug app avoids conflict with Android's native default Firebase
  // app from google-services.json; all repositories receive its explicit ports.
  final appName = _useEmulator ? _emulatorAppName : '[DEFAULT]';
  final existing = Firebase.apps.where((app) => app.name == appName);
  final app = existing.isNotEmpty
      ? existing.first
      : await Firebase.initializeApp(
          name: _useEmulator ? appName : null,
          options: options,
        );
  // This opt-in exists only in debug builds. Release always uses Firebase.
  if (_useEmulator) {
    const authPort = int.fromEnvironment(
      'AUTH_EMULATOR_PORT',
      defaultValue: 9099,
    );
    const firestorePort = int.fromEnvironment(
      'FIRESTORE_EMULATOR_PORT',
      defaultValue: 8080,
    );
    await FirebaseAuth.instanceFor(
      app: app,
    ).useAuthEmulator(_emulatorHost, authPort);
    FirebaseFirestore.instanceFor(
      app: app,
    ).useFirestoreEmulator(_emulatorHost, firestorePort);
  }
}
