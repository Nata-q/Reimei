import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../crypto/crypto_service.dart';
import '../models/identity.dart';
import 'database.dart';
import 'private_key_store.dart';

/// Charge ou crée l'identité locale (une seule ligne Drift).
///
/// La graine privée est écrite dans [PrivateKeyStore] avant l'insertion Drift.
/// Elle n'est jamais journalisée.
class IdentityRepository {
  IdentityRepository(
    this._db,
    this._keys, {
    CryptoService? crypto,
  }) : _crypto = crypto ?? CryptoService();

  final AppDatabase _db;
  final PrivateKeyStore _keys;
  final CryptoService _crypto;
  static const _uuid = Uuid();
  static const maxDisplayNameLength = 40;

  Future<LocalIdentity>? _inFlight;

  /// Retourne l'identité existante, ou en crée une. Sûr si appelé deux fois.
  Future<LocalIdentity> loadOrCreate() {
    return _inFlight ??= _loadOrCreate().whenComplete(() => _inFlight = null);
  }

  Future<LocalIdentity> _loadOrCreate() async {
    final rows = await _db.select(_db.storedIdentities).get();
    final seed = await _keys.read();

    if (rows.length == 1 &&
        seed != null &&
        seed.isNotEmpty &&
        rows.first.publicKey.isNotEmpty) {
      return _map(rows.first);
    }

    // Aucune identité n'a encore été partagée avec des pairs.
    // Si la ligne Drift existe sans graine, on la supprime et on recrée.
    // Dès que des pairs connaîtront cette identité, ce cas devra devenir
    // une erreur explicite au lieu d'une recréation silencieuse.
    if (rows.isNotEmpty || seed != null) {
      await _db.delete(_db.storedIdentities).go();
      await _keys.delete();
    }

    return _create();
  }

  Future<LocalIdentity> _create() async {
    final keyPair = await _crypto.generateKeyPair();
    final keyData = await keyPair.extract();
    final publicKey = await keyPair.extractPublicKey();
    final seed = Uint8List.fromList(keyData.bytes);
    final fingerprint = await _crypto.fingerprint(publicKey);
    final id = _uuid.v4();

    // La graine part dans le stockage sécurisé avant la ligne SQLite.
    await _keys.write(seed);

    await _db.into(_db.storedIdentities).insert(
          StoredIdentitiesCompanion.insert(
            id: id,
            displayName: 'Moi',
            publicKeyFingerprint: fingerprint,
            publicKey: Value(base64Encode(publicKey.bytes)),
            createdAt: DateTime.now(),
          ),
        );

    return LocalIdentity(
      id: id,
      displayName: 'Moi',
      publicKeyFingerprint: fingerprint,
    );
  }

  /// Renomme l'identité. Les clés ne changent pas.
  Future<LocalIdentity> rename(String displayName) async {
    final trimmed = displayName.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Le nom ne peut pas être vide.');
    }
    if (trimmed.length > maxDisplayNameLength) {
      throw ArgumentError('Le nom ne peut pas dépasser 40 caractères.');
    }

    final identity = await loadOrCreate();
    await (_db.update(_db.storedIdentities)
          ..where((t) => t.id.equals(identity.id)))
        .write(StoredIdentitiesCompanion(displayName: Value(trimmed)));

    return LocalIdentity(
      id: identity.id,
      displayName: trimmed,
      publicKeyFingerprint: identity.publicKeyFingerprint,
    );
  }

  /// Paire locale pour un usage ultérieur (chiffrement). Ne pas appeler depuis l'UI.
  Future<SimpleKeyPair> localKeyPair() async {
    final seed = await _keys.read();
    if (seed == null || seed.isEmpty) {
      throw StateError('Graine privée absente.');
    }
    return X25519().newKeyPairFromSeed(seed);
  }

  /// Lecture seule : aucune création ni modification de l'identité.
  Future<String> ownPublicKeyBase64() async {
    final rows = await _db.select(_db.storedIdentities).get();
    if (rows.length != 1 || rows.single.publicKey.isEmpty) {
      throw StateError('Clé publique locale indisponible. Prépare ton identité.');
    }
    return rows.single.publicKey;
  }

  LocalIdentity _map(StoredIdentity row) {
    return LocalIdentity(
      id: row.id,
      displayName: row.displayName,
      publicKeyFingerprint: row.publicKeyFingerprint,
    );
  }
}
