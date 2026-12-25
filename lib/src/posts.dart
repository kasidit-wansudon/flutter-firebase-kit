import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

import 'picture.dart';

class Post {
  const Post({
    required this.id,
    required this.authorId,
    required this.title,
    required this.content,
    this.images = const [],
    this.createdAt,
    this.isWaiting = false,
    this.snapshot,
  });

  factory Post.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> snapshot) {
    final data = snapshot.data()!;
    return Post(
      id: snapshot.id,
      authorId: data['authorId'] as String,
      title: data['title'] as String,
      content: data['content'] as String,
      images: List<String>.from(data['images'] as List),
      createdAt: data['createdAt'] as Timestamp?,
      isWaiting: snapshot.metadata.hasPendingWrites,
      snapshot: snapshot,
    );
  }

  final String id, authorId, title, content;

  /// Paths in the storage, not download addresses. Whoever has a download
  /// address can open the file for ever, whatever the rules say.
  final List<String> images;

  /// Null until the server has set it, so for a moment after publishing.
  final Timestamp? createdAt;

  /// Not on the server yet.
  final bool isWaiting;

  /// Where the next page starts. Better than the time alone: posts of the same
  /// moment would be skipped or repeated.
  final DocumentSnapshot? snapshot;

  /// The order of the feed: newest first, new ones without a time on top.
  int compareTo(Post other) {
    final mine = createdAt, others = other.createdAt;
    if (mine == null || others == null) {
      return (mine == null ? 0 : 1) - (others == null ? 0 : 1);
    }
    final byTime = others.compareTo(mine);
    return byTime != 0 ? byTime : other.id.compareTo(id);
  }
}

/// The posts, as the member [uid] sees and writes them.
class Posts {
  Posts(
    this._firestore,
    this._storage,
    this.uid, {
    this._patience = const Duration(seconds: 8),
  });

  static const pageSize = 20;
  static const maxPictures = 4;

  /// As in the rules, which count as `String.length` does. A Thai letter with
  /// its vowel and tone mark is three.
  static const maxTitle = 120, maxContent = 5000;

  final FirebaseFirestore _firestore;
  final FirebaseStorage _storage;
  final String uid;
  final Duration _patience;

  CollectionReference<Map<String, dynamic>> get _posts =>
      _firestore.collection('posts');

  Query<Map<String, dynamic>> get _newestFirst =>
      _posts.orderBy('createdAt', descending: true);

  /// The first page, again after every change.
  Stream<List<Post>> newest() => _newestFirst
      .limit(pageSize)
      // Otherwise there is no event when a waiting post has arrived.
      .snapshots(includeMetadataChanges: true)
      .map(_read);

  /// Fails without a connection. By itself Firestore would answer from its
  /// cache, with nothing, and that looks like the end of the feed.
  Future<List<Post>> after(Post last) async => _read(
    await _newestFirst
        .startAfterDocument(last.snapshot!)
        .limit(pageSize)
        .get(const GetOptions(source: Source.server)),
  );

  static List<Post> _read(QuerySnapshot<Map<String, dynamic>> page) => [
    for (final doc in page.docs) Post.fromSnapshot(doc),
  ];

  /// Completes when the server has the post, or when it is safe on this device
  /// and the server does not answer.
  ///
  /// The second part matters. Without a connection the future of a Firestore
  /// write does not fail, it stays open until there is one. Waiting for it
  /// would freeze the page, although the post is already in the feed.
  Future<void> publish({
    required String title,
    String content = '',
    List<Picture> pictures = const [],
  }) async {
    final post = _posts.doc();
    final files = <Reference>[];
    // Pictures first. The other way round, others would see a post whose
    // pictures are missing, for good if the upload fails.
    try {
      for (final (i, picture) in pictures.indexed) {
        final file = _storage.ref('posts/$uid/${post.id}/$i');
        await file.putData(
          picture.bytes,
          SettableMetadata(
            contentType: picture.contentType,
            // The rules make sure that a file never changes.
            cacheControl: 'private, max-age=31536000, immutable',
          ),
        );
        files.add(file);
      }
    } catch (_) {
      await _remove(files);
      rethrow;
    }
    await _write(post, files, {
      'authorId': uid,
      'title': title.trim(),
      'content': content.trim(),
      'images': [for (final file in files) file.fullPath],
      'createdAt': FieldValue.serverTimestamp(),
    }).timeout(_patience, onTimeout: () {});
  }

  Future<void> _write(
    DocumentReference post,
    List<Reference> files,
    Map<String, Object?> data,
  ) async {
    try {
      await post.set(data);
    } catch (_) {
      await _remove(files); // the server refused, nobody will ever see them
      rethrow;
    }
  }

  /// The post first, for the same reason as above.
  Future<void> delete(Post post) async {
    await _posts.doc(post.id).delete().timeout(_patience, onTimeout: () {});
    await _remove([for (final path in post.images) _storage.ref(path)]);
  }

  Future<Uint8List?> picture(String path) =>
      _storage.ref(path).getData(Picture.maxBytes);

  /// A file that stays behind costs a little space. That is no reason to tell
  /// the person that something went wrong.
  static Future<void> _remove(List<Reference> files) async {
    for (final file in files) {
      try {
        await file.delete();
      } on FirebaseException {
        // left behind
      }
    }
  }
}
