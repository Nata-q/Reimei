import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../models/resource_item.dart';
import 'database.dart';

/// CRUD local des ressources, catégories et états.
class ResourcesRepository {
  ResourcesRepository(this._db);

  final AppDatabase _db;
  static const _uuid = Uuid();

  Future<List<StoredResourceCategory>> getCategories() async {
    await _db.seedFixedCategories();
    return (_db.select(_db.storedResourceCategories)
          ..orderBy([
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.name),
          ]))
        .get();
  }

  /// Crée une catégorie personnalisée, ou renvoie celle qui porte déjà ce nom.
  Future<StoredResourceCategory> createCategory(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Le nom de catégorie est vide.');
    }
    final existing = await getCategories();
    for (final category in existing) {
      if (category.name.toLowerCase() == trimmed.toLowerCase()) {
        return category;
      }
    }
    final created = StoredResourceCategory(
      id: _uuid.v4(),
      name: trimmed,
      iconKey: 'custom',
      isFixed: false,
      sortOrder: 100 + existing.where((c) => !c.isFixed).length,
      createdAt: DateTime.now(),
    );
    await _db.into(_db.storedResourceCategories).insert(created);
    return created;
  }

  /// Ressources actives ou partagées, hors résolues.
  Future<List<Resource>> getAll() {
    return (_db.select(_db.resources)
          ..where((t) => t.status.equals(ResourceStatus.resolved.index).not())
          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
        .get();
  }

  Future<void> add({
    required ResourceKind kind,
    required String title,
    required String categoryId,
    String? notes,
    String? approxLocationLabel,
    int quantity = 1,
  }) {
    final now = DateTime.now();
    return _db.into(_db.resources).insert(
          ResourcesCompanion.insert(
            id: _uuid.v4(),
            kind: kind.index,
            category: 0,
            categoryId: Value(categoryId),
            title: title,
            notes: Value(notes),
            approxLocationLabel: Value(approxLocationLabel),
            quantity: Value(quantity < 0 ? 0 : quantity),
            createdAt: now,
            updatedAt: Value(now),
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
      ResourcesCompanion(
        quantity: Value(clamped),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> setStatus(String id, ResourceStatus status) {
    return (_db.update(_db.resources)..where((t) => t.id.equals(id))).write(
      ResourcesCompanion(
        status: Value(status.index),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> delete(String id) {
    return (_db.delete(_db.resources)..where((t) => t.id.equals(id))).go();
  }
}
