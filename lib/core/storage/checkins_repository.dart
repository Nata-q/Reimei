import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../models/checkin_status.dart';
import 'database.dart';

/// Persistance du dernier check-in local.
class CheckinsRepository {
  CheckinsRepository(this._db);

  final AppDatabase _db;
  static const _uuid = Uuid();

  Future<Checkin?> getLatestFor(String identityId) {
    return (_db.select(_db.checkins)
          ..where((t) => t.identityId.equals(identityId))
          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)])
          ..limit(1))
        .getSingleOrNull();
  }

  Future<void> save({
    required String identityId,
    required CheckinStatusKind status,
    String? note,
    String? approxLocationLabel,
  }) async {
    final existing = await getLatestFor(identityId);
    final now = DateTime.now();
    final noteValue = (note == null || note.trim().isEmpty) ? null : note.trim();
    final locValue = (approxLocationLabel == null ||
            approxLocationLabel.trim().isEmpty)
        ? null
        : approxLocationLabel.trim();

    if (existing == null) {
      await _db.into(_db.checkins).insert(
            CheckinsCompanion.insert(
              id: _uuid.v4(),
              identityId: identityId,
              status: status.index,
              note: Value(noteValue),
              approxLocationLabel: Value(locValue),
              updatedAt: now,
            ),
          );
      return;
    }

    await (_db.update(_db.checkins)..where((t) => t.id.equals(existing.id)))
        .write(
      CheckinsCompanion(
        status: Value(status.index),
        note: Value(noteValue),
        approxLocationLabel: Value(locValue),
        updatedAt: Value(now),
      ),
    );
  }
}
