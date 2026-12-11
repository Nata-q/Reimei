import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import 'database.dart';

/// Accès Drift aux conversations / messages (couche storage).
///
/// Note MVP : [sendMessage] encode le texte en bytes via [utf8.encode]
/// (placeholder ciphertext). Remplacer par [CryptoService] avant prod.
class MessagesRepository {
  MessagesRepository(this._db);

  final AppDatabase _db;
  static const _uuid = Uuid();

  /// Toutes les conversations, plus récentes d'abord.
  Future<List<Conversation>> getConversations() {
    return (_db.select(_db.conversations)
          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
        .get();
  }

  /// Crée une conversation locale avec un titre.
  Future<void> createConversation(String title) async {
    final now = DateTime.now();
    await _db.into(_db.conversations).insert(
          ConversationsCompanion.insert(
            id: _uuid.v4(),
            title: title,
            updatedAt: now,
          ),
        );
  }

  /// Messages d'une conversation (ordre chronologique).
  Future<List<Message>> getMessages(String conversationId) {
    return (_db.select(_db.messages)
          ..where((t) => t.conversationId.equals(conversationId))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  /// Insère un message et rafraîchit [Conversations.updatedAt].
  Future<void> sendMessage(
    String conversationId,
    String text,
    String senderId,
  ) async {
    final now = DateTime.now();
    final ciphertext = Uint8List.fromList(utf8.encode(text));

    await _db.transaction(() async {
      await _db.into(_db.messages).insert(
            MessagesCompanion.insert(
              id: _uuid.v4(),
              conversationId: conversationId,
              senderId: senderId,
              ciphertext: ciphertext,
              createdAt: now,
            ),
          );

      await (_db.update(_db.conversations)
            ..where((t) => t.id.equals(conversationId)))
          .write(ConversationsCompanion(updatedAt: Value(now)));
    });
  }
}
