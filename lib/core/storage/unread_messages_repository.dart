import 'package:drift/drift.dart';

import 'database.dart';

/// La lecture est un état propre à cet appareil, sans accusé distant.
class UnreadMessagesRepository {
  UnreadMessagesRepository(this._db);

  final AppDatabase _db;

  Expression<bool> _unread(Messages table, String localIdentityId) =>
      table.senderId.equals(localIdentityId).not() & table.readAt.isNull();

  Stream<int> watchCount(String localIdentityId) {
    final count = _db.messages.id.count();
    final query = _db.selectOnly(_db.messages)
      ..addColumns([count])
      ..where(_unread(_db.messages, localIdentityId));
    return query.watchSingle().map((row) => row.read(count) ?? 0).distinct();
  }

  Future<bool> hasUnread(String conversationId, String localIdentityId) async {
    final query = _db.select(_db.messages)
      ..where(
        (t) =>
            t.conversationId.equals(conversationId) &
            _unread(t, localIdentityId),
      )
      ..limit(1);
    return await query.getSingleOrNull() != null;
  }

  Future<void> markConversationRead(
    String conversationId,
    String localIdentityId,
  ) async {
    await (_db.update(_db.messages)..where(
          (t) =>
              t.conversationId.equals(conversationId) &
              _unread(t, localIdentityId),
        ))
        .write(MessagesCompanion(readAt: Value(DateTime.now())));
  }
}
