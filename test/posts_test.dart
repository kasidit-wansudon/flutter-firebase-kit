import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_async/fake_async.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:firebase_storage_mocks/firebase_storage_mocks.dart';
import 'package:flutter_firebase_kit/src/picture.dart';
import 'package:flutter_firebase_kit/src/posts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mock_exceptions/mock_exceptions.dart';

import 'fakes.dart';

void main() {
  late FakeFirebaseFirestore firestore;
  late MockFirebaseStorage storage;
  late Posts posts;
  final png = Picture(Uint8List.fromList(pngStart));

  setUp(() {
    firestore = FakeFirebaseFirestore();
    storage = MockFirebaseStorage();
    posts = Posts(firestore, storage, 'ann');
  });

  Future<List<String>> files(String postId) async => [
    for (final file in (await storage.ref('posts/ann/$postId').listAll()).items)
      file.name,
  ];

  test('a post has the form that the rules ask for', () async {
    await posts.publish(
      title: ' Sunrise ',
      content: 'Lake\n',
      pictures: [png, png],
    );
    final doc = (await firestore.collection('posts').get()).docs.single;
    expect(
      doc.data().keys,
      unorderedEquals(['authorId', 'title', 'content', 'images', 'createdAt']),
    );
    expect(doc['title'], 'Sunrise');
    expect(doc['content'], 'Lake');
    expect(doc['authorId'], 'ann');
    expect(doc['images'], ['posts/ann/${doc.id}/0', 'posts/ann/${doc.id}/1']);
    expect(await files(doc.id), ['0', '1']);
    final file = await storage.ref('posts/ann/${doc.id}/0').getMetadata();
    expect(file.contentType, 'image/png');
  });

  test('when the second upload fails the first picture goes too', () async {
    final failing = _FailingStorage();
    await expectLater(
      Posts(
        firestore,
        failing,
        'ann',
      ).publish(title: 'x', pictures: [png, png]),
      throwsA(isA<FirebaseException>()),
    );
    final folder = failing.first!.substring(0, failing.first!.length - 2);
    expect((await failing.ref(folder).listAll()).items, isEmpty);
    expect(await posts.newest().first, isEmpty);
  });

  test('a refused post leaves no pictures behind', () async {
    // The fake makes up the id, so this has to work for every document.
    final refusing = _RefusingFirestore();
    posts = Posts(refusing, storage, 'ann');
    await expectLater(
      posts.publish(title: 'x', pictures: [png]),
      throwsA(
        isA<FirebaseException>().having(
          (e) => e.code,
          'code',
          'permission-denied',
        ),
      ),
    );
    expect(await files('p1'), isEmpty);
  });

  test(
    'without a connection publishing ends, and a late refusal still cleans up',
    () {
      fakeAsync((async) {
        final offline = OfflineFirestore();
        posts = Posts(offline, storage, 'ann');
        var isDone = false;
        posts.publish(title: 'x', pictures: [png]).then((_) => isDone = true);
        async.elapse(const Duration(seconds: 7));
        expect(offline.written, hasLength(1));
        expect(isDone, isFalse);
        async.elapse(const Duration(seconds: 2));
        expect(isDone, isTrue);
        expect(
          storage.ref('posts/ann/p1').listAll().then((r) => r.items),
          completion(hasLength(1)),
        );
        async.flushMicrotasks();

        // An hour later the server says no.
        offline.answer.completeError(
          FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
          ),
        );
        async.flushMicrotasks();
        expect(files('p1'), completion(isEmpty));
        async.flushMicrotasks();
      });
    },
  );

  test('pages neither skip nor repeat posts of the same moment', () async {
    final sameTime = Timestamp(1000, 123456000);
    for (var i = 0; i < 45; i++) {
      await firestore.doc('posts/p${'$i'.padLeft(2, '0')}').set({
        'authorId': 'ann',
        'title': '$i',
        'content': '',
        'images': <String>[],
        'createdAt': i < 30 ? sameTime : Timestamp(1000, 123457000 + i),
      });
    }
    final first = await posts.newest().first;
    final second = await posts.after(first.last);
    final third = await posts.after(second.last);
    expect([first.length, second.length, third.length], [20, 20, 5]);
    final all = [...first, ...second, ...third];
    expect({for (final p in all) p.id}, hasLength(45));
  });

  test('without a connection older posts are an error, not the end', () async {
    await posts.publish(title: 'x');
    final last = (await posts.newest().first).single;
    await expectLater(
      Posts(OfflineFirestore(), storage, 'ann').after(last),
      throwsA(isA<FirebaseException>()),
    );
  });

  test(
    'deleting takes the pictures along, and forgives a missing one',
    () async {
      await posts.publish(title: 'x', pictures: [png, png]);
      final post = (await posts.newest().first).single;
      await storage.ref(post.images.first).delete();
      await posts.delete(post);
      expect(await files(post.id), isEmpty);
      expect(await posts.newest().first, isEmpty);
    },
  );

  test(
    'a picture that cannot be removed does not make the deletion fail',
    () async {
      await posts.publish(title: 'x', pictures: [png]);
      final post = (await posts.newest().first).single;
      await Posts(firestore, _StuckStorage(), 'ann').delete(post);
      expect(await posts.newest().first, isEmpty);
    },
  );

  test('a post that the server has not dated yet comes first', () {
    Post at(String id, Timestamp? time) =>
        Post(id: id, authorId: 'a', title: id, content: '', createdAt: time);
    final sorted = [
      at('old', Timestamp(1, 0)),
      at('new', Timestamp(2, 0)),
      at('waiting', null),
      at('new2', Timestamp(2, 0)),
    ]..sort((a, b) => a.compareTo(b));
    expect(sorted.map((p) => p.id), ['waiting', 'new2', 'new', 'old']);
  });

  group('Picture', () {
    Uint8List bytes(List<int> start, [int length = 32]) =>
        Uint8List(length)..setAll(0, start);

    test('the type comes from the content', () {
      expect(
        Picture(bytes([0xff, 0xd8, 0xff, 0xe0])).contentType,
        'image/jpeg',
      );
      expect(Picture(bytes(pngStart)).contentType, 'image/png');
      expect(Picture(bytes('GIF89a'.codeUnits)).contentType, 'image/gif');
      expect(
        Picture(bytes('RIFF0000WEBP'.codeUnits)).contentType,
        'image/webp',
      );
    });

    test('a web page called photo.png is no picture', () {
      for (final start in [
        '<html>',
        '<svg xmlns=',
        'RIFF0000WAVE',
        '%PDF',
        '',
      ]) {
        expect(
          () => Picture(bytes(start.codeUnits)),
          throwsA(PictureProblem.notAPicture),
          reason: start,
        );
      }
      expect(() => Picture(Uint8List(0)), throwsA(PictureProblem.notAPicture));
    });

    test('5 MB is already too much, as in the storage rules', () {
      expect(
        Picture(bytes(pngStart, Picture.maxBytes - 1)).contentType,
        'image/png',
      );
      expect(
        () => Picture(bytes(pngStart, Picture.maxBytes)),
        throwsA(PictureProblem.tooLarge),
      );
    });
  });
}

class _FailingStorage extends MockFirebaseStorage {
  String? first;

  @override
  Reference ref([String? path]) {
    if (path!.endsWith('/1')) return _StuckFile();
    first = path;
    return super.ref(path);
  }
}

class _StuckStorage extends Fake implements FirebaseStorage {
  @override
  Reference ref([String? path]) => _StuckFile();
}

class _StuckFile extends Fake implements Reference {
  @override
  UploadTask putData(Uint8List data, [SettableMetadata? metadata]) =>
      throw FirebaseException(
        plugin: 'firebase_storage',
        code: 'retry-limit-exceeded',
      );

  @override
  Future<void> delete() => Future.error(
    FirebaseException(plugin: 'firebase_storage', code: 'object-not-found'),
  );
}

class _RefusingFirestore extends FakeFirebaseFirestore {
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) {
    final real = super.collection(path);
    final doc = real.doc('p1');
    whenCalling(Invocation.method(#set, null))
        .on(doc)
        .thenThrow(
          FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
          ),
        );
    return _Fixed(doc);
  }
}

// ignore: subtype_of_sealed_class
class _Fixed extends Fake implements CollectionReference<Map<String, dynamic>> {
  _Fixed(this._doc);

  final DocumentReference<Map<String, dynamic>> _doc;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) => _doc;
}
