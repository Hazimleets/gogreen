import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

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
    apiKey: 'AIzaSyCqiShdeOzv7YMMdO1i-AR-a-rh1xJOx3c',
    appId: '1:709662675404:web:719cba19a5dad9b0bc4d69',
    messagingSenderId: '709662675404',
    projectId: 'gogreenapp-8de1b',
    authDomain: 'gogreenapp-8de1b.firebaseapp.com',
    storageBucket: 'gogreenapp-8de1b.firebasestorage.app',
    measurementId: 'G-XPPH95PHZ5',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDv_Hsnz3j6u5FUDTgJcqNSClw6IxYfEk4',
    appId: '1:709662675404:android:849e3d6c75781987bc4d69',
    messagingSenderId: '709662675404',
    projectId: 'gogreenapp-8de1b',
    storageBucket: 'gogreenapp-8de1b.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyBfhiP1sSekWb_O4LkEd6N9ynhWzLfawmo',
    appId: '1:709662675404:ios:6e8441339ff1c0a2bc4d69',
    messagingSenderId: '709662675404',
    projectId: 'gogreenapp-8de1b',
    storageBucket: 'gogreenapp-8de1b.firebasestorage.app',
    iosClientId: '709662675404-aosu83fg8l0thhg29l41fggobp2ealvo.apps.googleusercontent.com',
    iosBundleId: 'com.example.projectApp',
  );

  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyBfhiP1sSekWb_O4LkEd6N9ynhWzLfawmo',
    appId: '1:709662675404:ios:6e8441339ff1c0a2bc4d69',
    messagingSenderId: '709662675404',
    projectId: 'gogreenapp-8de1b',
    storageBucket: 'gogreenapp-8de1b.firebasestorage.app',
    iosClientId: '709662675404-aosu83fg8l0thhg29l41fggobp2ealvo.apps.googleusercontent.com',
    iosBundleId: 'com.example.projectApp',
  );

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyCqiShdeOzv7YMMdO1i-AR-a-rh1xJOx3c',
    appId: '1:709662675404:web:fe9961e80c57a103bc4d69',
    messagingSenderId: '709662675404',
    projectId: 'gogreenapp-8de1b',
    authDomain: 'gogreenapp-8de1b.firebaseapp.com',
    storageBucket: 'gogreenapp-8de1b.firebasestorage.app',
    measurementId: 'G-69YB4PF9FM',
  );

}