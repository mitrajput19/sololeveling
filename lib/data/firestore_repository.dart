import 'package:arise/core/local_date.dart';
import 'package:arise/data/game_repository.dart';
import 'package:arise/domain/models.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;

/// `users/{uid}` holds the player; `users/{uid}/days/{yyyy-mm-dd}` holds days.
/// Days are queried by their `date` field (ISO key, sorts lexicographically).
class FirestoreRepository implements GameRepository {
  FirestoreRepository(this.uid, {FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final String uid;
  final FirebaseFirestore _db;

  /// Call once after Firebase.initializeApp, before any reads/writes.
  static void configure([FirebaseFirestore? firestore]) {
    (firestore ?? FirebaseFirestore.instance).settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );
  }

  DocumentReference<Map<String, dynamic>> get _player =>
      _db.collection('users').doc(uid);
  CollectionReference<Map<String, dynamic>> get _days =>
      _player.collection('days');

  @override
  Future<PlayerState?> loadPlayer() async {
    final snap = await _player.get();
    final data = snap.data();
    return data == null ? null : PlayerState.fromJson(data);
  }

  /// Firestore write futures resolve only on server ack, which never comes
  /// offline. Writes are applied to the local cache synchronously when
  /// issued, so we return immediately and only log a later failure.
  /// Reads (`get()`) resolve from the persistent cache when offline.
  static Future<void> _queued(Future<void> write, String what) {
    write.catchError((Object e) => debugPrint('Firestore $what failed: $e'));
    return Future.value();
  }

  @override
  Future<void> savePlayer(PlayerState p) =>
      _queued(_player.set(p.toJson()), 'savePlayer');

  @override
  Future<Map<LocalDate, DayRecord>> loadDays({required LocalDate from}) async =>
      (await loadHistory(from: from)).days;

  /// Offline, a query answers with whatever is cached and does not fail.
  @override
  Future<SavedDays> loadHistory({required LocalDate from}) async {
    final q = await _days
        .where('date', isGreaterThanOrEqualTo: from.toKey())
        .orderBy('date')
        .get();
    return (
      days: {
        for (final doc in q.docs)
          LocalDate.parse(doc.id): DayRecord.fromJson(doc.data()),
      },
      complete: !q.metadata.isFromCache,
    );
  }

  @override
  Future<void> saveDay(DayRecord d) =>
      _queued(_days.doc(d.date.toKey()).set(d.toJson()), 'saveDay');

  @override
  Future<void> saveDayAndPlayer(DayRecord d, PlayerState p) {
    final batch = _db.batch()
      ..set(_days.doc(d.date.toKey()), d.toJson())
      ..set(_player, p.toJson());
    // One batch: still atomic, but don't wait for the server ack.
    return _queued(batch.commit(), 'saveDayAndPlayer');
  }
}
