// Firebase configuration for project `sptsp-324f2`.
// These values match the checked-in Android Firebase config files and are used
// by `Firebase.initializeApp` at startup.

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

class DefaultFirebaseOptions {
  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyDs0qfr2nzF6SPT4ZYbxTb1_It1g5V0WE4',
    appId: '1:804884054845:web:7d6fb1cb3deab4a8887b54',
    messagingSenderId: '804884054845',
    projectId: 'sptsp-324f2',
    authDomain: 'sptsp-324f2.firebaseapp.com',
    storageBucket: 'sptsp-324f2.firebasestorage.app',
    measurementId: 'G-GZL2DR2HB6',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCHekcpfwMx5K5BYXKo0aeIq6oNkWPD3yM',
    appId: '1:804884054845:android:c754af48a2d1ef17887b54',
    messagingSenderId: '804884054845',
    projectId: 'sptsp-324f2',
    storageBucket: 'sptsp-324f2.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyD72eoTslHBHAT7GhGr7fJRs9fWS3glKeM',
    appId: '1:804884054845:ios:53a9e69d8a07e9dd887b54',
    messagingSenderId: '804884054845',
    projectId: 'sptsp-324f2',
    storageBucket: 'sptsp-324f2.firebasestorage.app',
    iosClientId:
        '804884054845-q9u7p88mhekhmrs8oarun0n5ethtoflq.apps.googleusercontent.com',
    iosBundleId: 'com.example.spt',
  );

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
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
}
