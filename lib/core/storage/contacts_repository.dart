import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../crypto/crypto_service.dart';
import 'database.dart';
import 'identity_repository.dart';

class ContactException implements Exception {
  const ContactException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Contacts locaux uniquement : aucune propagation ni modification des clés.
class ContactsRepository {
  ContactsRepository(this._db, this._identity, {CryptoService? crypto})
    : _crypto = crypto ?? CryptoService();

  final AppDatabase _db;
  final IdentityRepository _identity;
  final CryptoService _crypto;

  Future<List<StoredContact>> getAll() => (_db.select(
    _db.storedContacts,
  )..orderBy([(t) => OrderingTerm.desc(t.createdAt)])).get();

  String _name(String value) {
    final name = value.trim();
    if (name.isEmpty) {
      throw const ContactException('Le nom ne peut pas être vide.');
    }
    if (name.runes.length > 40) {
      throw const ContactException(
        'Le nom ne peut pas dépasser 40 caractères.',
      );
    }
    return name;
  }

  List<int> _decode(String value) {
    final clean = value.trim().replaceAll(RegExp(r'\s'), '');
    if (!RegExp(r'^[A-Za-z0-9+/]+={0,2}$').hasMatch(clean)) {
      throw const ContactException(
        'Clé illisible : colle une clé publique base64.',
      );
    }
    try {
      final bytes = base64Decode(clean);
      if (bytes.length == 32) return bytes;
    } on FormatException {
      throw const ContactException('Clé illisible : base64 invalide.');
    }
    throw const ContactException(
      'La clé publique doit contenir exactement 32 octets.',
    );
  }

  Future<String> add(String displayName, String publicKey) async {
    final name = _name(displayName);
    final bytes = _decode(publicKey);
    final canonical = base64Encode(bytes);
    String own;
    try {
      own = base64Encode(_decode(await _identity.ownPublicKeyBase64()));
    } catch (_) {
      throw const ContactException(
        'Clé publique locale indisponible. Prépare ton identité avant d’ajouter un contact.',
      );
    }
    if (canonical == own) {
      throw const ContactException('C’est ta propre clé publique.');
    }
    final fingerprint = await _crypto.fingerprint(
      SimplePublicKey(bytes, type: KeyPairType.x25519),
    );
    return _db.transaction(() async {
      final duplicate = await (_db.select(
        _db.storedContacts,
      )..where((t) => t.publicKey.equals(canonical))).getSingleOrNull();
      if (duplicate != null) {
        throw const ContactException('Cette clé est déjà enregistrée.');
      }
      final id = const Uuid().v4();
      await _db
          .into(_db.storedContacts)
          .insert(
            StoredContactsCompanion.insert(
              id: id,
              displayName: name,
              publicKey: canonical,
              publicKeyFingerprint: fingerprint,
              createdAt: DateTime.now(),
            ),
          );
      return id;
    });
  }

  Future<void> rename(String id, String displayName) async {
    final name = _name(displayName);
    await (_db.update(_db.storedContacts)..where((t) => t.id.equals(id))).write(
      StoredContactsCompanion(displayName: Value(name)),
    );
  }

  Future<void> setVerified(String id, bool verified) async {
    await (_db.update(_db.storedContacts)..where((t) => t.id.equals(id))).write(
      StoredContactsCompanion(isVerified: Value(verified)),
    );
  }

  Future<void> delete(String id) async {
    await (_db.delete(_db.storedContacts)..where((t) => t.id.equals(id))).go();
  }
}
