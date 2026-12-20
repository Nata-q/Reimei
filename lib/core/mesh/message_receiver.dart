import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../crypto/crypto_service.dart';
import '../models/message.dart';
import '../storage/database.dart';
import '../storage/identity_repository.dart';
import 'mesh_transport.dart';

enum ReceiveResult { stored, duplicate, ownKey, unknownKey, ignored }

/// Authentifie via le CryptoService existant avant toute insertion. Le clair
/// retourné pour validation reste éphémère, sans log ni colonne Drift.
class MessageReceiver {
  MessageReceiver(
    this._db,
    this._identity, {
    CryptoService? crypto,
    this.onUnknownKey,
    this.onStored,
  }) : _crypto = crypto ?? CryptoService();

  final AppDatabase _db;
  final IdentityRepository _identity;
  final CryptoService _crypto;
  final void Function()? onUnknownKey;
  final void Function(String conversationId, String contactName)? onStored;
  final _ignored = <String>{};
  Future<void> _tail = Future.value();
  static const _uuid = Uuid();

  /// Sérialise les événements : les doubles connexions BLE ne déchiffrent pas
  /// deux fois le même id. La table Messages déduplique aussi après redémarrage.
  Future<ReceiveResult> receive(MeshPacket packet) {
    final result = _tail.then((_) => _receive(packet));
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<ReceiveResult> _receive(MeshPacket packet) async {
    final key = packet.senderPublicKey;
    if (packet.type != 'message' || key == null || key.length != 32) {
      return ReceiveResult.ignored;
    }
    final publicKey = base64Encode(key);
    final ignoredId = '$publicKey:${packet.id}';
    if (_ignored.contains(ignoredId)) return ReceiveResult.duplicate;
    final ownKey = await _identity.ownPublicKeyBase64();
    if (ownKey == publicKey) {
      _remember(ignoredId);
      return ReceiveResult.ownKey;
    }
    if (await _exists(packet.id)) return ReceiveResult.duplicate;
    final contact = await (_db.select(
      _db.storedContacts,
    )..where((t) => t.publicKey.equals(publicKey))).getSingleOrNull();
    if (contact == null) {
      _remember(ignoredId);
      onUnknownKey?.call();
      return ReceiveResult.unknownKey;
    }
    try {
      await _crypto.decryptUtf8(
        blob: packet.payload,
        localKeyPair: await _identity.localKeyPair(),
        remotePublicKey: SimplePublicKey(key, type: KeyPairType.x25519),
      );
    } catch (_) {
      _remember(ignoredId);
      return ReceiveResult.ignored;
    }
    String? storedConversationId;
    final result = await _db.transaction(() async {
      if (await _exists(packet.id)) return ReceiveResult.duplicate;
      final stillKnown =
          await (_db.select(_db.storedContacts)..where(
                (t) => t.id.equals(contact.id) & t.publicKey.equals(publicKey),
              ))
              .getSingleOrNull();
      if (stillKnown == null) return ReceiveResult.ignored;
      final now = DateTime.now();
      final existing =
          await (_db.select(_db.conversations)
                ..where((t) => t.contactId.equals(contact.id))
                ..limit(1))
              .getSingleOrNull();
      final conversationId = existing?.id ?? _uuid.v4();
      if (existing == null) {
        await _db
            .into(_db.conversations)
            .insert(
              ConversationsCompanion.insert(
                id: conversationId,
                title: contact.displayName,
                contactId: Value(contact.id),
                updatedAt: now,
              ),
            );
      }
      await _db
          .into(_db.messages)
          .insert(
            MessagesCompanion.insert(
              id: packet.id,
              conversationId: conversationId,
              senderId: contact.id,
              ciphertext: Uint8List.fromList(packet.payload),
              deliveryState: Value(MessageDeliveryState.queued.index),
              createdAt: now,
            ),
          );
      await (_db.update(_db.conversations)
            ..where((t) => t.id.equals(conversationId)))
          .write(ConversationsCompanion(updatedAt: Value(now)));
      // Aucun OutboxPacket : un message reçu n'est jamais relayé.
      storedConversationId = conversationId;
      return ReceiveResult.stored;
    });
    if (result == ReceiveResult.stored) {
      try {
        onStored?.call(storedConversationId!, contact.displayName);
      } catch (_) {
        // Le message est déjà enregistré : une alerte ne doit pas annuler
        // la réception ni exposer le contenu dans les logs.
      }
    }
    return result;
  }

  Future<bool> _exists(String id) async =>
      await (_db.select(
        _db.messages,
      )..where((t) => t.id.equals(id))).getSingleOrNull() !=
      null;

  void _remember(String id) {
    if (_ignored.length >= 1024) _ignored.remove(_ignored.first);
    _ignored.add(id);
  }
}
