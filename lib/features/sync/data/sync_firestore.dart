import 'dart:async';

import 'package:anilord/features/sync/domain/sync_rules.dart';
import 'package:anilord/features/sync/domain/sync_usage.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// One cloud document as the sync layer sees it.
class RemoteDoc {
  const RemoteDoc(this.id, this.data);

  final String id;
  final Map<String, Object?> data;

  DateTime? get updatedAt => remoteDate(data['updatedAt']);
}

/// Reads a date from a Firestore timestamp, an ISO string or a plain map.
DateTime? remoteDate(Object? value) {
  if (value is Timestamp) return value.toDate().toUtc();
  if (value is String) return DateTime.tryParse(value)?.toUtc();
  if (value is Map) {
    final int? seconds = (value['seconds'] as num?)?.toInt();
    if (seconds != null) {
      return DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
    }
  }
  return null;
}

/// Converts Firestore values to plain JSON-friendly values.
Map<String, Object?> plainRemoteMap(Map<String, dynamic> data) =>
    data.map<String, Object?>(
      (String key, dynamic value) =>
          MapEntry<String, Object?>(key, plainRemoteValue(value)),
    );

Object? plainRemoteValue(Object? value) {
  if (value is Timestamp) return value.toDate().toUtc().toIso8601String();
  if (value is Map) {
    return value.map<String, Object?>(
      (Object? key, Object? item) =>
          MapEntry<String, Object?>(key.toString(), plainRemoteValue(item)),
    );
  }
  if (value is List) return value.map<Object?>(plainRemoteValue).toList();
  return value;
}

/// The only place that talks to Firestore for sync.
///
/// Every read, listener document, write and delete goes through here, so the
/// per-collection counters and the daily budget policy cannot be bypassed.
/// Cursor queries always filter on `updatedAt`, which Firestore serves from
/// the automatic single-field index (also declared in firestore.indexes.json).
class SyncFirestore {
  SyncFirestore({
    required this._firestore,
    required this._usage,
  });

  final FirebaseFirestore _firestore;
  final SyncUsage _usage;
  String? _uid;

  String? get uid => _uid;

  void setAccount(String? uid) => _uid = uid;

  String _collectionPath(String collection) => 'users/$_uid/$collection';

  String _docPath(String collection, String id) =>
      'users/$_uid/$collection/$id';

  Map<String, Object?> _toPlain(Map<String, dynamic> data) =>
      plainRemoteMap(data);

  /// Full collection read, used only for documented reconciliation cases.
  Future<List<RemoteDoc>> fetchCollection(String collection) async {
    final QuerySnapshot<Map<String, dynamic>> snap = await _firestore
        .collection(_collectionPath(collection))
        .get();
    _usage.recordRead(collection, snap.docs.length);
    return <RemoteDoc>[
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snap.docs)
        RemoteDoc(doc.id, _toPlain(doc.data())),
    ];
  }

  /// Cursor query: documents whose `updatedAt` is at or after [since].
  Future<List<RemoteDoc>> fetchSince(
    String collection,
    DateTime since,
  ) async {
    final QuerySnapshot<Map<String, dynamic>> snap = await _firestore
        .collection(_collectionPath(collection))
        .where(
          'updatedAt',
          isGreaterThanOrEqualTo: Timestamp.fromDate(since.toUtc()),
        )
        .orderBy('updatedAt')
        .get();
    _usage.recordRead(collection, snap.docs.length);
    return <RemoteDoc>[
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snap.docs)
        RemoteDoc(doc.id, _toPlain(doc.data())),
    ];
  }

  /// One document read (settings, or a stats day before a merge).
  Future<RemoteDoc?> fetchDoc(String collection, String id) async {
    final DocumentSnapshot<Map<String, dynamic>> snap = await _firestore
        .doc(_docPath(collection, id))
        .get();
    _usage.recordRead(collection, 1);
    if (!snap.exists) return null;
    return RemoteDoc(id, _toPlain(snap.data()!));
  }

  /// Live cursor listener. The first snapshot only holds documents matching
  /// the cursor query, never the whole collection.
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>> watchCollection(
    String collection, {
    required DateTime since,
    required void Function(List<RemoteDoc> docs) onDocs,
    required void Function(Object error) onError,
  }) {
    final Query<Map<String, dynamic>> query = _firestore
        .collection(_collectionPath(collection))
        .where(
          'updatedAt',
          isGreaterThanOrEqualTo: Timestamp.fromDate(since.toUtc()),
        )
        .orderBy('updatedAt');
    final Map<String, String> seen = <String, String>{};
    return query.snapshots().listen(
      (QuerySnapshot<Map<String, dynamic>> snap) {
        final List<RemoteDoc> docs = <RemoteDoc>[];
        int reads = 0;
        for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
            in snap.docs) {
          final Map<String, Object?> raw = _toPlain(doc.data());
          final String fingerprint =
              '${remoteDate(raw['updatedAt'])?.millisecondsSinceEpoch}:${raw['deleted'] == true}:${raw['positionMs']}:${raw['section']}:${raw['watchedSeconds']}';
          if (seen[doc.id] == fingerprint) continue;
          seen[doc.id] = fingerprint;
          reads++;
          docs.add(RemoteDoc(doc.id, raw));
        }
        _usage.recordRead(collection, reads);
        if (docs.isNotEmpty) onDocs(docs);
      },
      onError: onError,
    );
  }

  /// One-document listener for settings.
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>> watchDoc(
    String collection,
    String id, {
    required void Function(RemoteDoc? doc) onDoc,
    required void Function(Object error) onError,
  }) {
    return _firestore.doc(_docPath(collection, id)).snapshots().listen(
      (DocumentSnapshot<Map<String, dynamic>> snap) {
        if (!snap.exists) {
          onDoc(null);
          return;
        }
        _usage.recordRead(collection, 1);
        onDoc(RemoteDoc(id, _toPlain(snap.data()!)));
      },
      onError: onError,
    );
  }

  /// Batched set. Returns true only when every chunk committed.
  Future<bool> setDocs(
    String collection,
    Map<String, Map<String, Object?>> docs,
  ) async {
    if (docs.isEmpty) return true;
    final List<MapEntry<String, Map<String, Object?>>> entries =
        docs.entries.toList();
    for (final List<MapEntry<String, Map<String, Object?>>> chunk
        in chunked(entries)) {
      try {
        final WriteBatch batch = _firestore.batch();
        for (final MapEntry<String, Map<String, Object?>> entry in chunk) {
          batch.set(
            _firestore.doc(_docPath(collection, entry.key)),
            <String, Object?>{
              ...entry.value,
              'updatedAt': FieldValue.serverTimestamp(),
            },
          );
        }
        await batch.commit();
        _usage.recordWrite(collection, chunk.length);
      } on Object {
        return false;
      }
    }
    return true;
  }

  /// Deletes tombstones by document id, in bounded batches. No query is used.
  Future<int> deleteDocs(String collection, List<String> ids) async {
    if (ids.isEmpty) return 0;
    int deleted = 0;
    for (final List<String> chunk in chunked(ids)) {
      try {
        final WriteBatch batch = _firestore.batch();
        for (final String id in chunk) {
          batch.delete(_firestore.doc(_docPath(collection, id)));
        }
        await batch.commit();
        _usage.recordWrite(collection, chunk.length);
        deleted += chunk.length;
      } on Object {
        break;
      }
    }
    return deleted;
  }
}
