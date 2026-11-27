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
    apiKey: 'AIzaSyDPo_RaJGuwUBexw1cgmNIQmCgEdx62zGU',
    appId: '1:333521048899:web:c1e63e421ae7b8c73c0bf6',
    messagingSenderId: '333521048899',
    projectId: 'smartwaste-b515b',
    authDomain: 'smartwaste-b515b.firebaseapp.com',
    storageBucket: 'smartwaste-b515b.firebasestorage.app',
    measurementId: 'G-QR4NBZP5YV',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyACREkgcLE6cUVGraYMgOTxmyi6QrJbBws',
    appId: '1:333521048899:android:138268552c123e4a3c0bf6',
    messagingSenderId: '333521048899',
    projectId: 'smartwaste-b515b',
    storageBucket: 'smartwaste-b515b.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyAeo6h3IQUJFN7uAcCbBBgBFcig5Uxy9vk',
    appId: '1:333521048899:ios:986df630272b4bb43c0bf6',
    messagingSenderId: '333521048899',
    projectId: 'smartwaste-b515b',
    storageBucket: 'smartwaste-b515b.firebasestorage.app',
    iosBundleId: 'com.example.smartwaste',
  );

  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyAeo6h3IQUJFN7uAcCbBBgBFcig5Uxy9vk',
    appId: '1:333521048899:ios:986df630272b4bb43c0bf6',
    messagingSenderId: '333521048899',
    projectId: 'smartwaste-b515b',
    storageBucket: 'smartwaste-b515b.firebasestorage.app',
    iosBundleId: 'com.example.smartwaste',
  );

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyDPo_RaJGuwUBexw1cgmNIQmCgEdx62zGU',
    appId: '1:333521048899:web:61accaba4d020cf13c0bf6',
    messagingSenderId: '333521048899',
    projectId: 'smartwaste-b515b',
    authDomain: 'smartwaste-b515b.firebaseapp.com',
    storageBucket: 'smartwaste-b515b.firebasestorage.app',
    measurementId: 'G-43JLMDGK5F',
  );
}