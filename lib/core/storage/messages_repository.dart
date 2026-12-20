import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../crypto/crypto_service.dart';
import '../models/message.dart';
import 'database.dart';
import 'identity_repository.dart';

const unverifiedKeyWarning =
    'Clé non vérifiée — le message est chiffré, mais l’empreinte n’a pas été confirmée.';

class MessageException implements Exception {
  const MessageException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Vue éphémère : le texte déchiffré ne retourne jamais dans Drift.
class ReadableMessage {
  const ReadableMessage(this.stored, this.text, {required this.isLegacy});
  final Message stored;
  final String text;
  final bool isLegacy;
}

class ConversationView {
  const ConversationView({
    required this.conversation,
    required this.contact,
    required this.localIdentityId,
    required this.messages,
  });
  final Conversation conversation;
  final StoredContact? contact;
  final String? localIdentityId;
  final List<ReadableMessage> messages;
}

/// Chiffrement via le CryptoService existant et mise en file atomique.
class MessagesRepository {
  MessagesRepository(this._db, this._identity, {CryptoService? crypto})
    : _crypto = crypto ?? CryptoService();

  final AppDatabase _db;
  final IdentityRepository _identity;
  final CryptoService _crypto;
  static const _uuid = Uuid();

  /// Toutes les conversations, plus récentes d'abord.
  Future<List<Conversation>> getConversations() {
    return (_db.select(
      _db.conversations,
    )..orderBy([(t) => OrderingTerm.desc(t.updatedAt)])).get();
  }

  Future<StoredContact> _contact(String id) async {
    final contact = await (_db.select(
      _db.storedContacts,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (contact == null) {
      throw const MessageException(
        'Contact introuvable. Ajoute un contact dans Paramètres.',
      );
    }
    return contact;
  }

  SimplePublicKey _publicKey(StoredContact contact) {
    final bytes = base64Decode(contact.publicKey);
    if (bytes.length != 32) {
      throw const MessageException('Clé publique du contact invalide.');
    }
    return SimplePublicKey(bytes, type: KeyPairType.x25519);
  }

  Future<Conversation> getConversation(String id) async {
    final conversation = await (_db.select(
      _db.conversations,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (conversation == null) {
      throw const MessageException('Conversation introuvable.');
    }
    return conversation;
  }

  /// Un nouveau fil exige un contact enregistré, jamais une clé saisie librement.
  Future<String> createConversation(String contactId) async {
    final contact = await _contact(contactId);
    final id = _uuid.v4();
    final now = DateTime.now();
    await _db
        .into(_db.conversations)
        .insert(
          ConversationsCompanion.insert(
            id: id,
            title: contact.displayName,
            contactId: Value(contact.id),
            updatedAt: now,
          ),
        );
    return id;
  }

  /// Utilisé par l'alerte : retrouve un fil par contact, jamais par titre.
  Future<String> findOrCreateConversation(String contactId) async {
    await _contact(contactId);
    final existing =
        await (_db.select(_db.conversations)
              ..where((t) => t.contactId.equals(contactId))
              ..limit(1))
            .getSingleOrNull();
    if (existing != null) return existing.id;
    return createConversation(contactId);
  }

  /// Messages d'une conversation (ordre chronologique).
  Future<List<Message>> getMessages(String conversationId) {
    return (_db.select(_db.messages)
          ..where((t) => t.conversationId.equals(conversationId))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  /// Relit les messages en mémoire. Aucun repli UTF-8 pour un fil chiffré.
  Future<ConversationView> readConversation(String id) async {
    final conversation = await getConversation(id);
    final rows = await getMessages(id);
    final identities = await _db.select(_db.storedIdentities).get();
    final legacy = conversation.contactId == null;
    StoredContact? contact;
    SimpleKeyPair? pair;
    SimplePublicKey? publicKey;
    if (!legacy) {
      try {
        contact = await _contact(conversation.contactId!);
        publicKey = _publicKey(contact);
        pair = await _identity.localKeyPair();
      } catch (_) {
        // Clé manquante ou contact supprimé : pas d'octets bruts dans l'UI.
      }
    }
    final readable = <ReadableMessage>[];
    for (final message in rows) {
      var text = 'Message illisible';
      try {
        if (legacy) {
          text = utf8.decode(message.ciphertext);
        } else if (pair != null && publicKey != null) {
          text = await _crypto.decryptUtf8(
            blob: message.ciphertext,
            localKeyPair: pair,
            remotePublicKey: publicKey,
          );
        }
      } catch (_) {
        // Ne pas afficher ni journaliser le blob ou l'erreur cryptographique.
      }
      readable.add(ReadableMessage(message, text, isLegacy: legacy));
    }
    return ConversationView(
      conversation: conversation,
      contact: contact,
      localIdentityId: identities.length == 1 ? identities.single.id : null,
      messages: readable,
    );
  }

  /// Chiffre avant l'insertion. Un échec ne persiste aucun texte en clair.
  ///
  /// [priority] : 0 normal, 1 urgence.
  Future<String> sendMessage(
    String conversationId,
    String text, {
    int priority = 0,
  }) async {
    if (text.trim().isEmpty) {
      throw const MessageException('Le message ne peut pas être vide.');
    }
    final conversation = await getConversation(conversationId);
    if (conversation.contactId == null) {
      throw const MessageException(
        'Cette ancienne conversation n’a pas de contact. Crée une nouvelle conversation avec un contact pour envoyer un message chiffré.',
      );
    }
    final contact = await _contact(conversation.contactId!);
    final identity = await _identity.loadOrCreate();
    final ciphertext = await _crypto.encryptUtf8(
      plaintext: text,
      localKeyPair: await _identity.localKeyPair(),
      remotePublicKey: _publicKey(contact),
    );
    final id = _uuid.v4();
    final now = DateTime.now();
    await _db.transaction(() async {
      // Le contact peut avoir été supprimé pendant le chiffrement asynchrone.
      await _contact(conversation.contactId!);
      await _db
          .into(_db.messages)
          .insert(
            MessagesCompanion.insert(
              id: id,
              conversationId: conversationId,
              senderId: identity.id,
              ciphertext: ciphertext,
              deliveryState: Value(MessageDeliveryState.pending.index),
              priority: Value(priority),
              createdAt: now,
              readAt: Value(now),
            ),
          );

      await _db
          .into(_db.outboxPackets)
          .insert(
            OutboxPacketsCompanion.insert(
              id: id,
              messageId: id,
              type: 'message',
              payload: ciphertext,
              createdAt: now,
              updatedAt: now,
            ),
          );

      await (_db.update(_db.conversations)
            ..where((t) => t.id.equals(conversationId)))
          .write(ConversationsCompanion(updatedAt: Value(now)));
    });
    return id;
  }
}
