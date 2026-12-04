// File generated/configured for Firebase initialization across Web, Android, and iOS.
// Replace placeholder Web/iOS App IDs from Firebase Console or re-run `flutterfire configure`.
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

/// Default [FirebaseOptions] for use with your Firebase apps.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for macos - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      case TargetPlatform.windows:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for windows - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for linux - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const String _webAppId = String.fromEnvironment(
    'FIREBASE_WEB_APP_ID',
    defaultValue: '1:158033469192:web:0000000000000000000000',
  );

  static const String _iosAppId = String.fromEnvironment(
    'FIREBASE_IOS_APP_ID',
    defaultValue: '1:158033469192:ios:0000000000000000000000',
  );

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyBoO4wvs4MS4TBEB5J3tGaG5WvQ7bcjvvU',
    appId: _webAppId,
    messagingSenderId: '158033469192',
    projectId: 'gen-lang-client-0949049276',
    authDomain: 'gen-lang-client-0949049276.firebaseapp.com',
    storageBucket: 'gen-lang-client-0949049276.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBoO4wvs4MS4TBEB5J3tGaG5WvQ7bcjvvU',
    appId: '1:158033469192:android:ecf89cd48e27097e4896bd',
    messagingSenderId: '158033469192',
    projectId: 'gen-lang-client-0949049276',
    storageBucket: 'gen-lang-client-0949049276.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyBoO4wvs4MS4TBEB5J3tGaG5WvQ7bcjvvU',
    appId: _iosAppId,
    messagingSenderId: '158033469192',
    projectId: 'gen-lang-client-0949049276',
    storageBucket: 'gen-lang-client-0949049276.firebasestorage.app',
    iosBundleId: 'com.aistudio.letterrush.qmvxkp',
  );
}
