import 'package:characters/characters.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Signing in and out, and the public profile that goes with an account.
class Account {
  Account(this._auth, this._firestore);

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  Stream<User?> get changes => _auth.authStateChanges();

  Future<void> signUp(String name, String email, String password) async {
    final signedIn = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    await signedIn.user!.updateDisplayName(name.trim());
    // The name is passed on: `user` does not have it yet.
    await _ensureProfile(signedIn.user!, name);
  }

  Future<void> signIn(String email, String password) async {
    final signedIn = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    await _ensureProfile(signedIn.user!, signedIn.user!.displayName);
  }

  /// Only in a browser. Phones need the google_sign_in package for this.
  Future<void> signInWithGoogle() async {
    final signedIn = await _auth.signInWithPopup(GoogleAuthProvider());
    await _ensureProfile(signedIn.user!, signedIn.user!.displayName);
  }

  /// Does not tell whether there is an account: otherwise anybody could find
  /// out who is a member.
  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (error) {
      if (error.code != 'user-not-found') rethrow;
    }
  }

  Future<void> signOut() => _auth.signOut();

  Future<String> nameOf(String uid) async {
    final profile = await _firestore.doc('users/$uid').get();
    return profile.data()?['displayName'] as String? ?? 'Member';
  }

  /// Runs at every sign-in, not only at the first: an app that is closed
  /// between creating the account and the profile would leave the account
  /// without one.
  ///
  /// This is not done in a listener on [changes]. That fires before the name is
  /// set, and the profile would be created without it.
  Future<void> _ensureProfile(User user, String? name) async {
    final profile = _firestore.doc('users/${user.uid}');
    try {
      if ((await profile.get()).exists) return;
      await profile.set({
        'displayName': _fit(name),
        'createdAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException {
      // The person is signed in, and that is what was asked for. The profile
      // gets its next chance at the next sign-in.
    }
  }

  /// The rules allow 1 to 60 and count as Dart does: an emoji is two. Never fall
  /// back to the e-mail address here, the profile is public.
  static String _fit(String? name) {
    final text = (name ?? '').trim();
    if (text.isEmpty) return 'Member';
    final fitting = StringBuffer();
    for (final character in text.characters) {
      if (fitting.length + character.length > 60) break;
      fitting.write(character);
    }
    return fitting.toString().trim();
  }
}
