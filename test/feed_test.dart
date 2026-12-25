import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_firebase_kit/src/feed.dart';
import 'package:flutter_firebase_kit/src/posts.dart';
import 'package:flutter_firebase_kit/src/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Post post(int n) => Post(
  id: 'p$n',
  authorId: 'ann',
  title: '$n',
  content: '',
  createdAt: Timestamp(n, 0),
);

/// Posts [newest] down to [oldest].
List<Post> range(int newest, int oldest) => [
  for (var n = newest; n >= oldest; n--) post(n),
];

List<int> numbers(FeedPages pages) => [
  for (final p in pages.all) int.parse(p.title),
];
List<int> down(int from, int to) => [for (var n = from; n >= to; n--) n];

void main() {
  group('FeedPages', () {
    // 100 posts: 100 to 81 are live, 80 to 61 were loaded
    final start = const FeedPages()
        .withLive(range(100, 81))
        .withPage(post(81), range(80, 61));

    test('new posts push others off the live page, not out of the feed', () {
      final pages = start.withLive(range(103, 84));
      expect(numbers(pages), down(103, 61));
      expect(pages.live, hasLength(20));
    });

    test('a deleted post is gone, and its place is not filled twice', () {
      // Firestore fills the page up with 80, which is also in the older ones.
      final next = [...range(100, 91), ...range(89, 80)];
      expect(numbers(start.withLive(next)), down(100, 61)..remove(90));
    });

    test('deleting and new ones at the same time', () {
      final next = [...range(102, 91), ...range(89, 82)]; // 90 deleted, 81 off
      expect(numbers(start.withLive(next)), down(102, 61)..remove(90));
    });

    test('after a long time offline there is no hidden hole', () {
      final pages = start.withLive(range(200, 181));
      expect(numbers(pages), down(200, 181));
      expect(pages.hasMore, isTrue);
    });

    test('a small feed that loses all its posts is empty', () {
      final pages = const FeedPages().withLive(range(3, 1)).withLive([]);
      expect(pages.all, isEmpty);
      expect(pages.hasMore, isFalse);
    });

    test('a page for another end of the feed is not added', () {
      final moved = start.withLive(range(200, 181));
      expect(numbers(moved.withPage(post(61), range(60, 41))), down(200, 181));
    });

    test('the last page is the last', () {
      final pages = start.withPage(post(61), range(60, 58));
      expect(pages.hasMore, isFalse);
      expect(numbers(pages), down(100, 58));
      expect(pages.withLive(range(101, 82)).hasMore, isFalse);
    });

    test('a short answer from the cache is not the whole feed', () {
      final pages = const FeedPages()
          .withLive(range(100, 98))
          .withLive(range(100, 81));
      expect(pages.hasMore, isTrue);
    });
  });

  group('Feed', () {
    late Map<String, _FakePosts> members;
    late NotifierProvider<_Member, String?> member;
    late ProviderContainer container;

    setUp(() {
      members = {'ann': _FakePosts('ann'), 'bob': _FakePosts('bob')};
      member = NotifierProvider(_Member.new);
      container = ProviderContainer(
        overrides: [
          postsProvider.overrideWith((ref) => members[ref.watch(member)]),
        ],
      );
      addTearDown(container.dispose);
      container.listen(feedProvider, (_, _) {});
    });

    FeedState state() => container.read(feedProvider);

    test('two taps load one page', () async {
      final ann = members['ann']!..live.add(range(100, 81));
      await pumpEventQueue();
      final feed = container.read(feedProvider.notifier);
      final both = Future.wait([feed.loadMore(), feed.loadMore()]);
      expect(state().isLoading, isTrue);
      expect(ann.requests, hasLength(1));
      ann.requests.single.complete(range(80, 61));
      await both;
      expect(numbers(state().pages!), down(100, 61));
      expect(state().isLoading, isFalse);
    });

    test('nothing is loaded behind the end', () async {
      final ann = members['ann']!..live.add(range(5, 1));
      await pumpEventQueue();
      await container.read(feedProvider.notifier).loadMore();
      expect(ann.requests, isEmpty);
    });

    test('a deleted post leaves the older pages as well', () async {
      final ann = members['ann']!..live.add(range(100, 81));
      await pumpEventQueue();
      final feed = container.read(feedProvider.notifier);
      final loading = feed.loadMore();
      ann.requests.single.complete(range(80, 61));
      await loading;
      await feed.delete(post(70));
      expect(numbers(state().pages!), down(100, 61)..remove(70));
    });

    test('a failed page keeps the feed and can be tried again', () async {
      final ann = members['ann']!..live.add(range(100, 81));
      await pumpEventQueue();
      final feed = container.read(feedProvider.notifier);
      final loading = feed.loadMore();
      ann.requests.last.completeError(Exception('offline'));
      await loading;
      expect(state().problem, isNotNull);
      expect(state().pages!.all, hasLength(20));
      feed.retry();
      expect(state().pages!.all, hasLength(20));
      ann.requests.last.complete(range(80, 61));
      await pumpEventQueue();
      expect(numbers(state().pages!), down(100, 61));
    });

    test('the next member sees nothing of the last one', () async {
      final ann = members['ann']!..live.add(range(100, 81));
      await pumpEventQueue();
      final loading = container.read(feedProvider.notifier).loadMore();

      container.read(member.notifier).change('bob');
      expect(state().pages, isNull);
      expect(ann.live.hasListener, isFalse);
      ann.requests.single.complete(range(80, 61)); // too late
      await loading;
      expect(state().pages, isNull);

      members['bob']!.live.add([post(7)]);
      await pumpEventQueue();
      expect(numbers(state().pages!), [7]);
    });

    test('after an error a new stream is opened', () async {
      final ann = members['ann']!
        ..live.addError(FirebaseAuthException(code: 'unavailable'));
      await pumpEventQueue();
      expect(state().problem, isNotNull);
      container.read(feedProvider.notifier).retry();
      container.read(feedProvider);
      ann.live.add(range(2, 1));
      await pumpEventQueue();
      expect(numbers(state().pages!), [2, 1]);
      expect(state().problem, isNull);

      // Also with posts on the screen: they would never change again.
      ann.live.addError(FirebaseAuthException(code: 'unavailable'));
      await pumpEventQueue();
      expect(state().pages!.all, hasLength(2));
      container.read(feedProvider.notifier).retry();
      expect(state().pages, isNull);
    });
  });
}

class _Member extends Notifier<String?> {
  @override
  String? build() => 'ann';
  void change(String uid) => state = uid;
}

class _FakePosts extends Fake implements Posts {
  _FakePosts(this.uid);

  @override
  final String uid;
  final live = StreamController<List<Post>>.broadcast();
  final requests = <Completer<List<Post>>>[];

  @override
  Stream<List<Post>> newest() => live.stream;

  @override
  Future<void> delete(Post post) async {}

  @override
  Future<List<Post>> after(Post last) {
    requests.add(Completer());
    return requests.last.future;
  }
}
