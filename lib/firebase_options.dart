import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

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
        return macos;
      case TargetPlatform.windows:
        return windows;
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

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyDMp43cMeKcuqcN-5s6SQ-Ju9dKngPSQDc',
    appId: '1:305321855695:web:cdf082b2ab0001490cc5ba',
    messagingSenderId: '305321855695',
    projectId: 'edustream-live',
    authDomain: 'edustream-live.firebaseapp.com',
    storageBucket: 'edustream-live.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDMp43cMeKcuqcN-5s6SQ-Ju9dKngPSQDc',
    appId: '1:305321855695:android:cdf082b2ab0001490cc5ba',
    messagingSenderId: '305321855695',
    projectId: 'edustream-live',
    storageBucket: 'edustream-live.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyDMp43cMeKcuqcN-5s6SQ-Ju9dKngPSQDc',
    appId: '1:305321855695:ios:cdf082b2ab0001490cc5ba',
    messagingSenderId: '305321855695',
    projectId: 'edustream-live',
    storageBucket: 'edustream-live.firebasestorage.app',
    iosBundleId: 'com.example.agoracall',
  );

  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyDMp43cMeKcuqcN-5s6SQ-Ju9dKngPSQDc',
    appId: '1:305321855695:ios:cdf082b2ab0001490cc5ba',
    messagingSenderId: '305321855695',
    projectId: 'edustream-live',
    storageBucket: 'edustream-live.firebasestorage.app',
    iosBundleId: 'com.example.agoracall',
  );

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyDMp43cMeKcuqcN-5s6SQ-Ju9dKngPSQDc',
    appId: '1:305321855695:web:cdf082b2ab0001490cc5ba',
    messagingSenderId: '305321855695',
    projectId: 'edustream-live',
    authDomain: 'edustream-live.firebaseapp.com',
    storageBucket: 'edustream-live.firebasestorage.app',
  );
}
