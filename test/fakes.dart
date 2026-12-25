// ignore_for_file: subtype_of_sealed_class
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

/// A connection that is gone: Firestore keeps the write and never answers, and
/// reads from its cache, unless the server is asked for.
class OfflineFirestore extends Fake implements FirebaseFirestore {
  final answer = Completer<void>();
  final written = <Map<String, dynamic>>[];

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _Collection(this);
}

class _Collection extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  _Collection(this._offline);

  final OfflineFirestore _offline;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      _Document(_offline, path ?? 'p1');

  @override
  Query<Map<String, dynamic>> orderBy(
    Object field, {
    bool descending = false,
  }) => this;
  @override
  Query<Map<String, dynamic>> startAfterDocument(DocumentSnapshot document) =>
      this;
  @override
  Query<Map<String, dynamic>> limit(int limit) => this;

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([
    GetOptions? options,
  ]) async => options?.source == Source.server
      ? throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable')
      : _EmptyCache();
}

class _EmptyCache extends Fake implements QuerySnapshot<Map<String, dynamic>> {
  @override
  final docs = const [];
}

class _Document extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  _Document(this._offline, this.id);

  final OfflineFirestore _offline;

  @override
  final String id;

  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) {
    _offline.written.add(data);
    return _offline.answer.future;
  }

  @override
  Future<void> delete() => _offline.answer.future;
}

/// The first bytes of a PNG file are enough for [Picture].
const pngStart = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
