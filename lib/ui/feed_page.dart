import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../src/explain.dart';
import '../src/feed.dart';
import '../src/posts.dart';
import '../src/providers.dart';
import 'compose_page.dart';

class FeedPage extends ConsumerWidget {
  const FeedPage({super.key, required this.uid});

  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(feedProvider);
    final posts = feed.pages?.all;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Posts'),
        actions: [
          TextButton(
            onPressed: ref.read(accountProvider).signOut,
            child: const Text('Sign out'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => const ComposePage())),
        icon: const Icon(Icons.edit),
        label: const Text('Write'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: posts == null
              ? feed.problem == null
                    ? const CircularProgressIndicator()
                    : _Problem(feed.problem!)
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 96),
                  itemCount: posts.length + 1,
                  separatorBuilder: (_, _) => const Divider(height: 40),
                  itemBuilder: (_, i) => i == posts.length
                      ? _End(feed, isEmpty: posts.isEmpty)
                      : _PostView(
                          posts[i],
                          isMine: posts[i].authorId == uid,
                          key: ValueKey(posts[i].id),
                        ),
                ),
        ),
      ),
    );
  }
}

class _Problem extends ConsumerWidget {
  const _Problem(this.problem);

  final Object problem;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    mainAxisSize: MainAxisSize.min,
    spacing: 12,
    children: [
      Text(explain(problem)),
      OutlinedButton(
        onPressed: ref.read(feedProvider.notifier).retry,
        child: const Text('Try again'),
      ),
    ],
  );
}

class _End extends ConsumerWidget {
  const _End(this.feed, {required this.isEmpty});

  final FeedState feed;
  final bool isEmpty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (feed.problem case final problem?) return _Problem(problem);
    if (isEmpty) return const Center(child: Text('Nothing here yet.'));
    if (!feed.pages!.hasMore) return const SizedBox();
    return Center(
      child: OutlinedButton(
        onPressed: feed.isLoading
            ? null
            : ref.read(feedProvider.notifier).loadMore,
        child: const Text('Older posts'),
      ),
    );
  }
}

class _PostView extends ConsumerWidget {
  const _PostView(this.post, {super.key, required this.isMine});

  final Post post;
  final bool isMine;

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this post?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (sure != true || !context.mounted) return;
    try {
      await ref.read(feedProvider.notifier).delete(post);
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(explain(error))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final name = ref.watch(nameProvider(post.authorId)).value ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        for (final path in post.images) _PictureView(path),
        Text(post.title, style: text.titleLarge),
        if (post.content.isNotEmpty) Text(post.content, style: text.bodyLarge),
        Row(
          children: [
            Expanded(
              child: Text('$name  ·  ${_when(context)}', style: text.bodySmall),
            ),
            if (isMine)
              IconButton(
                tooltip: 'Delete',
                onPressed: () => _delete(context, ref),
                icon: const Icon(Icons.delete_outline, size: 20),
              ),
          ],
        ),
      ],
    );
  }

  String _when(BuildContext context) {
    final time = post.createdAt?.toDate();
    if (post.isWaiting || time == null) return 'waiting for the server';
    final day = MaterialLocalizations.of(context).formatMediumDate(time);
    return '$day, ${TimeOfDay.fromDateTime(time).format(context)}';
  }
}

class _PictureView extends ConsumerWidget {
  const _PictureView(this.path);

  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final picture = ref.watch(pictureProvider(path));
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainer,
        // The same height before and after loading, so that nothing jumps.
        child: AspectRatio(
          aspectRatio: 4 / 3,
          child: switch (picture) {
            AsyncData(:final value?) => Image.memory(value, fit: BoxFit.cover),
            AsyncLoading() => const SizedBox(),
            _ => const Center(child: Text('This picture is missing')),
          },
        ),
      ),
    );
  }
}
