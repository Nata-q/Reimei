import 'package:drift/drift.dart';

import 'database.dart';

class PersonalStockSnapshot {
  const PersonalStockSnapshot({
    required this.peopleCount,
    required this.quantities,
  });

  final int peopleCount;
  final Map<String, double> quantities;
}

/// Stock personnel et taille du foyer, persistés dans Drift.
class PersonalStockRepository {
  PersonalStockRepository(this._db);

  final AppDatabase _db;

  Future<PersonalStockSnapshot> load() async {
    await _db.seedPersonalStock();
    final settings = await (_db.select(_db.householdSettings)
          ..where((t) => t.id.equals(1)))
        .getSingle();
    final rows = await _db.select(_db.personalStockItems).get();
    return PersonalStockSnapshot(
      peopleCount: settings.peopleCount < 1 ? 1 : settings.peopleCount,
      quantities: {
        for (final row in rows) row.id: row.quantity < 0 ? 0 : row.quantity,
      },
    );
  }

  Future<void> setPeopleCount(int people) async {
    final clamped = people < 1 ? 1 : people;
    await (_db.update(_db.householdSettings)..where((t) => t.id.equals(1)))
        .write(HouseholdSettingsCompanion(peopleCount: Value(clamped)));
  }

  Future<void> setQuantity(String id, double quantity) async {
    final clamped = quantity < 0 ? 0.0 : quantity;
    await (_db.update(_db.personalStockItems)..where((t) => t.id.equals(id)))
        .write(
      PersonalStockItemsCompanion(
        quantity: Value(clamped),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> adjustQuantity(String id, double delta) async {
    final row = await (_db.select(_db.personalStockItems)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (row == null) return;
    await setQuantity(id, row.quantity + delta);
  }
}
