import 'package:firebase_core/firebase_core.dart';

import 'picture.dart';

/// What to tell a person about [error].
String explain(Object error) => switch (error) {
  PictureProblem(:final message) => message,
  FirebaseException(:final code) => switch (code) {
    // One text for all of them. "Wrong password" would tell a stranger that
    // the address belongs to a member.
    'invalid-credential' ||
    'wrong-password' ||
    'user-not-found' => 'E-mail address or password is wrong.',
    'invalid-email' => 'This is not an e-mail address.',
    'weak-password' => 'The password needs at least 6 characters.',
    'email-already-in-use' =>
      'There is an account with this address. Sign in instead.',
    'account-exists-with-different-credential' =>
      'You signed up in another way before. Use that one again.',
    'user-disabled' => 'This account is blocked.',
    'too-many-requests' => 'Too many tries. Wait a few minutes.',
    'popup-blocked' => 'The browser blocked the sign-in window.',
    'popup-closed-by-user' ||
    'cancelled-popup-request' => 'The sign-in window was closed.',
    'network-request-failed' ||
    'unavailable' ||
    'retry-limit-exceeded' => 'No connection to the server.',
    'permission-denied' || 'unauthorized' => 'You are not allowed to do this.',
    _ => 'That did not work ($code).',
  },
  _ => 'That did not work.',
};
