// Firebase config for project "aflahecom" (web). Generated from
// `firebase apps:sdkconfig`; regenerate with `flutterfire configure`.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show kIsWeb;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    throw UnsupportedError(
      'DefaultFirebaseOptions are only configured for web. '
      'Run flutterfire configure to add other platforms.',
    );
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyDXBrk9-8lsldy8L1lNcb6_Uu-u4xLDTVQ',
    appId: '1:195241259565:web:a016e347b595bf0642fea4',
    messagingSenderId: '195241259565',
    projectId: 'aflahecom',
    authDomain: 'aflahecom.firebaseapp.com',
    storageBucket: 'aflahecom.firebasestorage.app',
  );
}
