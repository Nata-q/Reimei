import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../models/resource_item.dart';
import 'database.dart';

/// CRUD local des ressources (surplus / besoins).
class ResourcesRepository {
  ResourcesRepository(this._db);

  final AppDatabase _db;
  static const _uuid = Uuid();

  Future<List<Resource>> getAll() {
    return (_db.select(_db.resources)
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
  }

  Future<void> add({
    required ResourceKind kind,
    required String title,
    required ResourceCategory category,
    String? notes,
    int quantity = 1,
  }) {
    return _db.into(_db.resources).insert(
          ResourcesCompanion.insert(
            id: _uuid.v4(),
            kind: kind.index,
            category: category.index,
            title: title,
            notes: Value(notes),
            quantity: Value(quantity < 0 ? 0 : quantity),
            createdAt: DateTime.now(),
          ),
        );
  }

  /// Ajuste la quantité. Elle ne descend pas sous 0.
  Future<void> adjustQuantity(String id, int delta) async {
    final row = await (_db.select(_db.resources)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (row == null) return;
    final next = row.quantity + delta;
    final clamped = next < 0 ? 0 : next;
    if (clamped == row.quantity) return;
    await (_db.update(_db.resources)..where((t) => t.id.equals(id))).write(
      ResourcesCompanion(quantity: Value(clamped)),
    );
  }
}
