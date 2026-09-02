// Mock Firebase options to prevent compilation errors before firebase configuration.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError(
        'DefaultFirebaseOptions are not configured for web.',
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyB-skH5UJxF9tgzO6Dh5ety-E75YZ1BROg',
    appId: '1:885231111892:android:c80e966a0873ef872b7541',
    messagingSenderId: '885231111892',
    projectId: 'moldo-0',
    storageBucket: 'moldo-0.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyB_K2eZf4DoJHcJmGs__JZ2chmBS0fdqys',
    appId: '1:885231111892:ios:acda323d52fc8bef2b7541',
    messagingSenderId: '885231111892',
    projectId: 'moldo-0',
    storageBucket: 'moldo-0.firebasestorage.app',
    iosClientId:
        '885231111892-i7911l1q8p165p243j3cbqhfse4poi79.apps.googleusercontent.com',
    iosBundleId: 'com.beomseok.moldo',
  );
}
