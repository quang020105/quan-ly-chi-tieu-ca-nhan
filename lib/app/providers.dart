import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/auth/auth_session.dart';
import '../core/errors/domain_result.dart';
import '../features/auth/data/firebase_auth_repository.dart';
import '../features/auth/domain/auth_repository.dart';
import '../features/auth/domain/auth_use_cases.dart';
import '../features/categories/data/firestore_category_repository.dart';
import '../features/categories/domain/category.dart';
import '../features/categories/domain/category_repository.dart';
import '../features/categories/domain/category_use_cases.dart';
import '../features/profile/data/firebase_profile_repository.dart';
import '../features/profile/domain/profile_repository.dart';
import '../features/profile/domain/update_display_name_use_case.dart';

final firebaseAuthProvider = Provider((ref) => FirebaseAuth.instance);
final firestoreProvider = Provider((ref) => FirebaseFirestore.instance);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => FirebaseAuthRepository(ref.watch(firebaseAuthProvider)),
);
final authStateProvider = StreamProvider<AppUser?>(
  (ref) => ref.watch(authRepositoryProvider).watchUser(),
);

final signInUseCaseProvider = Provider(
  (ref) => SignInUseCase(ref.watch(authRepositoryProvider)),
);
final registerUseCaseProvider = Provider(
  (ref) => RegisterUseCase(ref.watch(authRepositoryProvider)),
);
final resetPasswordUseCaseProvider = Provider(
  (ref) => ResetPasswordUseCase(ref.watch(authRepositoryProvider)),
);
final signOutUseCaseProvider = Provider(
  (ref) => SignOutUseCase(ref.watch(authRepositoryProvider)),
);

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => FirebaseProfileRepository(ref.watch(firebaseAuthProvider)),
);
final updateDisplayNameUseCaseProvider = Provider(
  (ref) => UpdateDisplayNameUseCase(
    ref.watch(profileRepositoryProvider),
    ref.watch(authRepositoryProvider),
  ),
);

final categoryRepositoryProvider = Provider<CategoryRepository>(
  (ref) => FirestoreCategoryRepository(
    ref.watch(firestoreProvider),
    ref.watch(authRepositoryProvider),
  ),
);
final createCategoryUseCaseProvider = Provider(
  (ref) => CreateCategoryUseCase(
    ref.watch(categoryRepositoryProvider),
    ref.watch(authRepositoryProvider),
  ),
);
final updateCategoryUseCaseProvider = Provider(
  (ref) => UpdateCategoryUseCase(
    ref.watch(categoryRepositoryProvider),
    ref.watch(authRepositoryProvider),
  ),
);
final deleteCategoryUseCaseProvider = Provider(
  (ref) => DeleteCategoryUseCase(
    ref.watch(categoryRepositoryProvider),
    ref.watch(authRepositoryProvider),
  ),
);
final getCategoriesUseCaseProvider = Provider(
  (ref) => GetCategoriesUseCase(
    ref.watch(categoryRepositoryProvider),
    ref.watch(authRepositoryProvider),
  ),
);

final categoriesProvider =
    StreamProvider.autoDispose<DomainResult<List<Category>>>((ref) {
      // Recreate the subscription when identity changes; never reuse another user's list.
      final uid = ref.watch(
        authStateProvider.select((value) => value.asData?.value?.id),
      );
      if (uid == null) {
        return Stream.value(const Failure(DomainErrorCode.unauthenticated));
      }
      return ref.watch(getCategoriesUseCaseProvider)();
    });
