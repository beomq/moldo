import 'package:firebase_auth/firebase_auth.dart';
import 'package:moldo/core/constants.dart';

User? get currentFirebaseUser =>
    isFirebaseInitialized ? FirebaseAuth.instance.currentUser : null;

String get currentUserUid => currentFirebaseUser?.uid ?? 'local_test_user';

String get currentUserDisplayName =>
    currentFirebaseUser?.displayName ?? '테스트 유저';

String? get currentUserPhotoUrl => currentFirebaseUser?.photoURL;
