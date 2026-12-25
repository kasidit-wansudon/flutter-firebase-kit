import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'posts.dart';
import 'providers.dart';

/// The first page is live, the older ones are loaded once. This puts the two
/// together without holes and without showing a post twice.
class FeedPages {
  const FeedPages({
    this.live = const [],
    this.older = const [],
    this.hasMore = false,
  });

  final List<Post> live, older;
  final bool hasMore;

  List<Post> get all => [...live, ...older];

  /// A new version of the first page has arrived.
  FeedPages withLive(List<Post> next) {
    final isFull = next.length >= Posts.pageSize;
    if (live.isEmpty && older.isEmpty) {
      return FeedPages(live: next, hasMore: isFull);
    }
    final ids = {for (final post in next) post.id};
    // This device was offline and more than a page of new posts has come in.
    // Between them and the ones we know there are others that we do not know.
    // So start again from the top.
    if (isFull && live.isNotEmpty && !live.any((p) => ids.contains(p.id))) {
      return FeedPages(live: next, hasMore: true);
    }
    // A post that is missing now was deleted, or newer ones have pushed it off
    // the page. In the second case it is still there, right below.
    final pushedOff = [
      for (final post in live)
        if (isFull && !ids.contains(post.id) && post.compareTo(next.last) > 0)
          post,
    ];
    return FeedPages(
      live: next,
      older: [
        for (final post in [...pushedOff, ...older])
          if (!ids.contains(post.id)) post,
      ],
      // The first version came from the cache and may have been too short.
      hasMore: hasMore || isFull && older.isEmpty,
    );
  }

  /// [page] was loaded after [last]. It is useless if the feed has another end
  /// by now.
  FeedPages withPage(Post last, List<Post> page) {
    if (all.lastOrNull?.id != last.id) return this;
    return FeedPages(
      live: live,
      older: [...older, ...page],
      hasMore: page.length >= Posts.pageSize,
    );
  }

  FeedPages without(String postId) => FeedPages(
    live: [
      for (final p in live)
        if (p.id != postId) p,
    ],
    older: [
      for (final p in older)
        if (p.id != postId) p,
    ],
    hasMore: hasMore,
  );
}

class FeedState {
  const FeedState(this.pages, {this.isLoading = false, this.problem});

  /// Null until the first answer.
  final FeedPages? pages;
  final bool isLoading;
  final Object? problem;
}

class Feed extends Notifier<FeedState> {
  bool _isLive = false;

  @override
  FeedState build() {
    // Another member, another feed: all of this starts anew.
    final posts = ref.watch(postsProvider);
    if (posts == null) return const FeedState(null);
    _isLive = true;
    final live = posts.newest().listen(
      (page) => state = FeedState(
        (state.pages ?? const FeedPages()).withLive(page),
        isLoading: state.isLoading,
      ),
      // Firestore ends the stream after an error; `retry` opens a new one.
      onError: (Object error) {
        _isLive = false;
        state = FeedState(state.pages, problem: error);
      },
    );
    ref.onDispose(live.cancel);
    return const FeedState(null);
  }

  Future<void> loadMore() async {
    final pages = state.pages;
    if (pages == null || !pages.hasMore || state.isLoading) return;
    final last = pages.all.last;
    state = FeedState(pages, isLoading: true);
    try {
      final page = await ref.read(postsProvider)!.after(last);
      if (!ref.mounted) return;
      state = FeedState(state.pages!.withPage(last, page));
    } catch (error) {
      if (ref.mounted) state = FeedState(state.pages, problem: error);
    }
  }

  Future<void> delete(Post post) async {
    await ref.read(postsProvider)!.delete(post);
    // Older pages are not live, so take it out here.
    if (ref.mounted) {
      state = FeedState(
        state.pages?.without(post.id),
        isLoading: state.isLoading,
      );
    }
  }

  /// Only the page that failed, if the rest of the feed is fine.
  void retry() =>
      _isLive && state.pages != null ? loadMore() : ref.invalidateSelf();
}

final feedProvider = NotifierProvider.autoDispose(Feed.new);
