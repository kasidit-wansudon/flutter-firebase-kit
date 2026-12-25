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

  Future<void> open(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(390, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    firestore = FakeFirebaseFirestore();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWithValue(
            MockFirebaseAuth(
              mockUser: MockUser(
                uid: 'ann',
                email: 'ann@example.com',
                displayName: 'Ann',
              ),
            ),
          ),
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

  testWidgets('sign in, write, delete, sign out', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField).first, 'ann@example.com');
    await tester.enterText(find.byType(TextField).last, 'secret1');
    await tap(tester, find.text('Sign in'));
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

  testWidgets('only the author can delete', (tester) async {
    await open(tester);
    await firestore.doc('posts/p1').set({
      'authorId': 'bob',
      'title': 'By Bob',
      'content': '',
      'images': ['posts/bob/p1/0'],
      'createdAt': DateTime(2026, 12, 25),
    });
    await tester.enterText(find.byType(TextField).first, 'ann@example.com');
    await tester.enterText(find.byType(TextField).last, 'secret1');
    await tap(tester, find.text('Sign in'));
    expect(find.text('By Bob'), findsOne);
    expect(find.byTooltip('Delete'), findsNothing);
    expect(find.text('This picture is missing'), findsOne);
  });
}
