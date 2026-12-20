import 'package:drift/drift.dart';

import '../models/message.dart';
import 'database.dart';

/// États de la file uniquement, distincts de MessageDeliveryState.
enum OutboxState { pending, handedOff, failed }

class OutboxRepository {
  OutboxRepository(this._db);

  final AppDatabase _db;
  static const maxAttempts = 5;

  SimpleSelectStatement<$OutboxPacketsTable, OutboxPacket> _pending() {
    return _db.select(_db.outboxPackets)
      ..where((t) => t.state.equals(OutboxState.pending.index))
      ..orderBy([
        (t) => OrderingTerm.asc(t.createdAt),
        (t) => OrderingTerm.asc(t.id),
      ]);
  }

  Future<List<OutboxPacket>> getPending() => _pending().get();

  /// Ne réveille pas le worker lorsque seul le compteur d'échecs change.
  /// Sinon un transport indisponible provoquerait une boucle de reprises.
  Stream<List<String>> watchPendingIds() => _pending()
      .watch()
      .map((rows) => rows.map((row) => row.id).toList())
      .distinct((a, b) {
        if (a.length != b.length) return false;
        for (var i = 0; i < a.length; i++) {
          if (a[i] != b[i]) return false;
        }
        return true;
      });

  Future<OutboxPacket?> _find(String id) => (_db.select(
    _db.outboxPackets,
  )..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<void> markHandedOff(String id) => _db.transaction(() async {
    final row = await _find(id);
    if (row == null || row.state != OutboxState.pending.index) return;
    await (_db.update(_db.outboxPackets)..where((t) => t.id.equals(id))).write(
      OutboxPacketsCompanion(
        state: Value(OutboxState.handedOff.index),
        attempts: Value(row.attempts + 1),
        lastError: const Value(null),
        updatedAt: Value(DateTime.now()),
      ),
    );
    await (_db.update(
      _db.messages,
    )..where((t) => t.id.equals(row.messageId))).write(
      MessagesCompanion(
        deliveryState: Value(MessageDeliveryState.queued.index),
      ),
    );
  });

  /// Un échec conserve pending jusqu'à la cinquième tentative.
  /// Ne jamais enregistrer l'exception du transport : elle peut être sensible.
  Future<void> markFailed(String id) => _db.transaction(() async {
    final row = await _find(id);
    if (row == null || row.state != OutboxState.pending.index) return;
    final attempts = row.attempts + 1;
    final exhausted = attempts >= maxAttempts;
    await (_db.update(_db.outboxPackets)..where((t) => t.id.equals(id))).write(
      OutboxPacketsCompanion(
        attempts: Value(attempts),
        state: Value(
          exhausted ? OutboxState.failed.index : OutboxState.pending.index,
        ),
        lastError: const Value('Transport local indisponible.'),
        updatedAt: Value(DateTime.now()),
      ),
    );
    if (exhausted) {
      await (_db.update(
        _db.messages,
      )..where((t) => t.id.equals(row.messageId))).write(
        MessagesCompanion(
          deliveryState: Value(MessageDeliveryState.failed.index),
        ),
      );
    }
  });

  /// Reprise manuelle : nouveau budget de cinq tentatives, même id et blob.
  Future<void> resume(String id) => _db.transaction(() async {
    final row = await _find(id);
    if (row == null || row.state != OutboxState.failed.index) return;
    await (_db.update(_db.outboxPackets)..where((t) => t.id.equals(id))).write(
      OutboxPacketsCompanion(
        state: Value(OutboxState.pending.index),
        attempts: const Value(0),
        lastError: const Value(null),
        updatedAt: Value(DateTime.now()),
      ),
    );
    await (_db.update(
      _db.messages,
    )..where((t) => t.id.equals(row.messageId))).write(
      MessagesCompanion(
        deliveryState: Value(MessageDeliveryState.pending.index),
      ),
    );
  });
}
