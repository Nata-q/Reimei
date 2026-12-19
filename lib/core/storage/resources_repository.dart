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
  }) {
    return _db.into(_db.resources).insert(
          ResourcesCompanion.insert(
            id: _uuid.v4(),
            kind: kind.index,
            category: category.index,
            title: title,
            notes: Value(notes),
            createdAt: DateTime.now(),
          ),
        );
  }
}
