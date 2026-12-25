import 'package:firebase_core/firebase_core.dart';

/// Placeholder that `flutterfire configure` replaces with your own project.
///
/// Project ids that start with `demo-` exist only in the Firebase emulators, so
/// nothing in here is a key and no request leaves this computer.
class DefaultFirebaseOptions {
  static const currentPlatform = FirebaseOptions(
    apiKey: 'demo',
    appId: '1:1:web:1',
    messagingSenderId: '1',
    projectId: 'demo-firebase-kit',
    authDomain: 'demo-firebase-kit.firebaseapp.com',
    storageBucket: 'demo-firebase-kit.appspot.com',
  );
}
