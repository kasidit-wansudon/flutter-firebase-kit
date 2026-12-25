import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_firebase_kit/src/account.dart';
import 'package:flutter_firebase_kit/src/explain.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mock_exceptions/mock_exceptions.dart';

void main() {
  late FakeFirebaseFirestore firestore;
  setUp(() => firestore = FakeFirebaseFirestore());

  Account account({String? name, MockFirebaseAuth? auth}) => Account(
    auth ??
        MockFirebaseAuth(
          mockUser: MockUser(
            uid: 'ann',
            email: 'ann@example.com',
            displayName: name,
          ),
        ),
    firestore,
  );
  Future<Map<String, dynamic>?> profile(String uid) async =>
      (await firestore.doc('users/$uid').get()).data();

  test(
    'signing up creates a public profile without the e-mail address',
    () async {
      final auth = MockFirebaseAuth();
      await account(auth: auth).signUp('  Ann ', 'ann@example.com', 'secret1');
      final data = (await profile(auth.currentUser!.uid))!;
      expect(data.keys, unorderedEquals(['displayName', 'createdAt']));
      expect(data['displayName'], 'Ann');
    },
  );

  test('a missing profile is made up for at the next sign-in, an existing one stays', () async {
    await account(name: 'Ann').signIn('ann@example.com', 'secret1');
    expect((await profile('ann'))!['displayName'], 'Ann');
    await account(name: 'Other').signIn('ann@example.com', 'secret1');
    expect((await profile('ann'))!['displayName'], 'Ann');
  });

  test('names always fit the rules', () async {
    await account(name: null).signIn('ann@example.com', 'secret1');
    expect((await profile('ann'))!['displayName'], 'Member');

    firestore = FakeFirebaseFirestore();
    await account(name: 'x' * 54 + '👩‍🚀👩‍🚀').signInWithGoogle();
    final name = (await profile('ann'))!['displayName'] as String;
    expect(name, 'x' * 54 + '👩‍🚀'); // 59, and half an astronaut is none
  });

  test('a profile that cannot be saved does not stop the sign-in', () async {
    whenCalling(Invocation.method(#get, null))
        .on(firestore.doc('users/ann'))
        .thenThrow(
          FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
        );
    await account(name: 'Ann').signIn('ann@example.com', 'secret1');
  });

  test('nobody finds out who is a member', () async {
    final auth = MockFirebaseAuth();
    whenCalling(Invocation.method(#sendPasswordResetEmail, null))
        .on(auth)
        .thenThrow(FirebaseAuthException(code: 'user-not-found'));
    await account(auth: auth).sendPasswordReset('stranger@example.com');

    final texts = {
      for (final code in [
        'user-not-found',
        'wrong-password',
        'invalid-credential',
      ])
        explain(FirebaseAuthException(code: code)),
    };
    expect(texts, hasLength(1));

    final strict = MockFirebaseAuth();
    whenCalling(Invocation.method(#sendPasswordResetEmail, null))
        .on(strict)
        .thenThrow(FirebaseAuthException(code: 'invalid-email'));
    await expectLater(
      account(auth: strict).sendPasswordReset('nonsense'),
      throwsA(isA<FirebaseAuthException>()),
    );
  });
}
