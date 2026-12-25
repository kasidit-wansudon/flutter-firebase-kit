import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'account.dart';
import 'posts.dart';

// Tests replace these three by fakes.
final authProvider = Provider((_) => FirebaseAuth.instance);
final firestoreProvider = Provider((_) => FirebaseFirestore.instance);
final storageProvider = Provider((_) => FirebaseStorage.instance);

final accountProvider = Provider(
  (ref) => Account(ref.watch(authProvider), ref.watch(firestoreProvider)),
);

final userProvider = StreamProvider(
  (ref) => ref.watch(accountProvider).changes,
);

/// Null while nobody is signed in. Depends on the id only, so that a new token
/// of the same member does not reload the feed.
final postsProvider = Provider((ref) {
  final uid = ref.watch(userProvider.select((user) => user.value?.uid));
  if (uid == null) return null;
  return Posts(ref.watch(firestoreProvider), ref.watch(storageProvider), uid);
});

final nameProvider = FutureProvider.autoDispose.family<String, String>(
  (ref, uid) => ref.watch(accountProvider).nameOf(uid),
);

final pictureProvider = FutureProvider.autoDispose.family<Uint8List?, String>(
  (ref, path) async => ref.watch(postsProvider)?.picture(path),
  retry: (_, _) => null, // a file that is gone does not come back
);
