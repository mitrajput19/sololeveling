import 'package:arise/core/local_date.dart';
import 'package:arise/data/game_repository.dart';
import 'package:arise/domain/models.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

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

  @override
  Future<void> savePlayer(PlayerState p) => _player.set(p.toJson());

  @override
  Future<Map<LocalDate, DayRecord>> loadDays({required LocalDate from}) async {
    final q = await _days
        .where('date', isGreaterThanOrEqualTo: from.toKey())
        .orderBy('date')
        .get();
    return {
      for (final doc in q.docs)
        LocalDate.parse(doc.id): DayRecord.fromJson(doc.data()),
    };
  }

  @override
  Future<void> saveDay(DayRecord d) =>
      _days.doc(d.date.toKey()).set(d.toJson());

  @override
  Future<void> saveDayAndPlayer(DayRecord d, PlayerState p) {
    final batch = _db.batch()
      ..set(_days.doc(d.date.toKey()), d.toJson())
      ..set(_player, p.toJson());
    return batch.commit();
  }
}
