import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../models/identity.dart';
import 'database.dart';

/// Charge ou crée l'identité locale (une seule ligne Drift).
class IdentityRepository {
  IdentityRepository(this._db);

  final AppDatabase _db;
  static const _uuid = Uuid();

  Future<LocalIdentity> loadOrCreate() async {
    final existing = await _db.select(_db.storedIdentities).get();
    if (existing.isNotEmpty) {
      return _map(existing.first);
    }

    final id = _uuid.v4();
    final fingerprint = id.replaceAll('-', '').substring(0, 8).toUpperCase();
    await _db.into(_db.storedIdentities).insert(
          StoredIdentitiesCompanion.insert(
            id: id,
            displayName: 'Moi',
            publicKeyFingerprint: fingerprint,
            createdAt: DateTime.now(),
          ),
        );

    return LocalIdentity(
      id: id,
      displayName: 'Moi',
      publicKeyFingerprint: fingerprint,
    );
  }

  Future<void> updateDisplayName(String displayName) async {
    final identity = await loadOrCreate();
    await (_db.update(_db.storedIdentities)
          ..where((t) => t.id.equals(identity.id)))
        .write(StoredIdentitiesCompanion(displayName: Value(displayName)));
  }

  LocalIdentity _map(StoredIdentity row) {
    return LocalIdentity(
      id: row.id,
      displayName: row.displayName,
      publicKeyFingerprint: row.publicKeyFingerprint,
    );
  }
}
