import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:firebase_storage_mocks/firebase_storage_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_firebase_kit/main.dart';
import 'package:flutter_firebase_kit/src/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeFirebaseFirestore firestore;
  late MockFirebaseAuth auth;

  Future<void> open(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(390, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    firestore = FakeFirebaseFirestore();
    auth = MockFirebaseAuth(
      mockUser: MockUser(
        uid: 'ann',
        email: 'ann@example.com',
        displayName: 'Ann',
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWithValue(auth),
          firestoreProvider.overrideWithValue(firestore),
          storageProvider.overrideWithValue(MockFirebaseStorage()),
        ],
        child: const KitApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> signIn(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField).first, 'ann@example.com');
    await tester.enterText(find.byType(TextField).last, 'secret1');
    await tap(tester, find.text('Sign in'));
  }

  testWidgets('sign in, write, delete, sign out', (tester) async {
    await open(tester);
    await signIn(tester);
    expect(find.text('Nothing here yet.'), findsOne);

    await tap(tester, find.text('Write'));
    await tap(tester, find.text('Publish'));
    expect(find.text('A post needs a title.'), findsOne);
    await tester.enterText(find.byType(TextField).first, 'Sunrise');
    await tap(tester, find.text('Publish'));
    expect(find.text('Sunrise'), findsOne);
    expect(find.textContaining('Ann  ·'), findsOne);

    await tap(tester, find.byTooltip('Delete'));
    await tap(tester, find.text('Delete'));
    expect(find.text('Nothing here yet.'), findsOne);

    await tap(tester, find.text('Write'));
    expect(find.text('New post'), findsOne);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, find.text('Sign out'));
    expect(find.text('Welcome back'), findsOne);
  });

  testWidgets('a sign-out in another tab closes the half written post', (
    tester,
  ) async {
    await open(tester);
    await signIn(tester);
    await tap(tester, find.text('Write'));
    await tester.enterText(find.byType(TextField).first, 'My secret');
    await auth.signOut();
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOne);
    expect(find.text('My secret', skipOffstage: false), findsNothing);
  });

  testWidgets('a title is counted as the rules count it', (tester) async {
    await open(tester);
    await signIn(tester);
    await tap(tester, find.text('Write'));
    await tester.enterText(find.byType(TextField).first, 'ที่' * 41);
    await tap(tester, find.text('Publish'));
    expect(find.text('123/120'), findsOne);
    expect(find.text('This is too long.'), findsOne);
    await tester.enterText(find.byType(TextField).first, 'ที่' * 40);
    await tap(tester, find.text('Publish'));
    expect(find.text('ที่' * 40), findsOne);
  });

  testWidgets('only the author can delete', (tester) async {
    await open(tester);
    await firestore.doc('posts/p1').set({
      'authorId': 'bob',
      'title': 'By Bob',
      'content': '',
      'images': ['posts/bob/p1/0'],
      'createdAt': DateTime(2026, 12, 25),
    });
    await signIn(tester);
    expect(find.text('By Bob'), findsOne);
    expect(find.byTooltip('Delete'), findsNothing);
    expect(find.text('This picture is missing'), findsOne);
  });
}
