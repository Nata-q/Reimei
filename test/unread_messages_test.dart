import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reimei/core/crypto/crypto_service.dart';
import 'package:reimei/core/mesh/message_receiver.dart';
import 'package:reimei/core/mesh/mesh_transport.dart';
import 'package:reimei/core/notifications/message_alerts.dart';
import 'package:reimei/core/notifications/message_notifications.dart';
import 'package:reimei/core/storage/contacts_repository.dart';
import 'package:reimei/core/storage/database.dart';
import 'package:reimei/core/storage/identity_repository.dart';
import 'package:reimei/core/storage/messages_repository.dart';
import 'package:reimei/core/storage/private_key_store.dart';
import 'package:reimei/core/storage/unread_messages_repository.dart';

class FakeNotifications implements MessageNotifications {
  bool allowed = true;
  bool unavailable = false;
  Completer<bool>? permission;
  final shown = <Map<String, String>>[];
  final cancelled = <String>[];
  int requests = 0;

  @override
  Future<bool> requestPermissionOnce() async {
    requests++;
    if (unavailable) throw StateError('Notifications indisponibles');
    return permission?.future ?? allowed;
  }

  @override
  Future<void> show({
    required String conversationId,
    required String contactName,
  }) async =>
      shown.add({'conversationId': conversationId, 'contactName': contactName});

  @override
  Future<void> cancel(String conversationId) async {
    cancelled.add(conversationId);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late IdentityRepository identity;
  late UnreadMessagesRepository unread;
  late MessagesRepository messages;
  late String localId;
  late String conversationId;
  late FakeNotifications notifications;
  late MessageAlerts alerts;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    identity = IdentityRepository(db, MemoryPrivateKeyStore());
    localId = (await identity.loadOrCreate()).id;
    unread = UnreadMessagesRepository(db);
    messages = MessagesRepository(db, identity);
    final contactId = await ContactsRepository(
      db,
      identity,
    ).add('Alice', base64Encode(List.generate(32, (i) => i + 1)));
    conversationId = await messages.createConversation(contactId);
    notifications = FakeNotifications();
    alerts = MessageAlerts(unread, identity, notifications);
  });
  tearDown(() => db.close());

  Future<void> insertReceived(String id, {String? senderId}) async {
    await db
        .into(db.messages)
        .insert(
          MessagesCompanion.insert(
            id: id,
            conversationId: conversationId,
            senderId: senderId ?? 'alice',
            ciphertext: Uint8List.fromList([1, 2, 3]),
            createdAt: DateTime.now(),
          ),
        );
  }

  test('un reçu vaut 1 ; lecture locale remet le flux à 0', () async {
    final counts = StreamIterator(unread.watchCount(localId));
    try {
      expect(await counts.moveNext(), true);
      expect(counts.current, 0);
      await insertReceived('received');
      expect(await counts.moveNext(), true);
      expect(counts.current, 1);
      await alerts.setActiveConversation(conversationId);
      expect(await counts.moveNext(), true);
      expect(counts.current, 0);
      expect(
        (await messages.getMessages(conversationId)).single.readAt,
        isNotNull,
      );
      expect(notifications.cancelled, contains(conversationId));
    } finally {
      await counts.cancel();
    }
  });

  test('mon envoi est déjà lu et ne compte jamais', () async {
    await messages.sendMessage(conversationId, 'secret sortant');
    final sent = (await messages.getMessages(conversationId)).single;
    expect(sent.readAt, sent.createdAt);
    expect(await unread.watchCount(localId).first, 0);
    // Même une ligne locale mal renseignée n'est pas comptée comme reçue.
    await insertReceived('own-null', senderId: localId);
    expect(await unread.watchCount(localId).first, 0);
  });

  test(
    'notification : métadonnées seulement ; lecture annule le bon fil',
    () async {
      await insertReceived('received');
      await alerts.received(conversationId, 'Alice');
      expect(notifications.shown, [
        {'conversationId': conversationId, 'contactName': 'Alice'},
      ]);
      expect(notifications.shown.toString(), isNot(contains('secret')));
      await alerts.setActiveConversation(conversationId);
      expect(notifications.cancelled.last, conversationId);
      expect(await unread.watchCount(localId).first, 0);
    },
  );

  test('fil ouvert : reçu lu immédiatement, aucune notification', () async {
    await alerts.setActiveConversation(conversationId);
    await insertReceived('visible');
    await alerts.received(conversationId, 'Alice');
    expect(await unread.watchCount(localId).first, 0);
    expect(notifications.shown, isEmpty);
    // L'onglet masqué / l'app en arrière-plan ne vaut pas un fil ouvert.
    await alerts.setActiveConversation(null);
    await insertReceived('hidden');
    await alerts.received(conversationId, 'Alice');
    expect(await unread.watchCount(localId).first, 1);
    expect(notifications.shown, hasLength(1));
  });

  test('permission refusée ou API en panne : compteur conservé', () async {
    await insertReceived('received');
    notifications.allowed = false;
    await alerts.received(conversationId, 'Alice');
    notifications.unavailable = true;
    await alerts.received(conversationId, 'Alice');
    expect(notifications.shown, isEmpty);
    expect(await unread.watchCount(localId).first, 1);
  });

  test(
    'ouvrir pendant la permission puis quitter ne publie pas une alerte lue',
    () async {
      await insertReceived('received');
      notifications.permission = Completer<bool>();
      final receipt = alerts.received(conversationId, 'Alice');
      await alerts.setActiveConversation(conversationId);
      await alerts.setActiveConversation(null);
      notifications.permission!.complete(true);
      await receipt;
      expect(notifications.shown, isEmpty);
      expect(await unread.watchCount(localId).first, 0);
    },
  );

  test('lire un fil laisse les autres non lus', () async {
    await insertReceived('first');
    final otherId = await messages.createConversation(
      (await db.select(db.storedContacts).get()).single.id,
    );
    await db
        .into(db.messages)
        .insert(
          MessagesCompanion.insert(
            id: 'other',
            conversationId: otherId,
            senderId: 'alice',
            ciphertext: Uint8List.fromList([4, 5]),
            createdAt: DateTime.now(),
          ),
        );
    await alerts.setActiveConversation(conversationId);
    expect(await unread.watchCount(localId).first, 1);
    expect(await unread.hasUnread(otherId, localId), true);
  });

  test('réception réelle : readAt nul, un seul signal après commit', () async {
    final crypto = CryptoService();
    final pair = await crypto.generateKeyPair();
    final key = (await pair.extractPublicKey()).bytes;
    await ContactsRepository(db, identity).add('Bob', base64Encode(key));
    var signals = 0;
    final receiver = MessageReceiver(
      db,
      identity,
      onStored: (id, name) {
        expect(name, 'Bob');
        signals++;
      },
    );
    final packet = MeshPacket(
      id: 'packet',
      type: 'message',
      payload: await crypto.encryptUtf8(
        plaintext: 'secret reçu',
        localKeyPair: pair,
        remotePublicKey: SimplePublicKey(
          base64Decode(await identity.ownPublicKeyBase64()),
          type: KeyPairType.x25519,
        ),
      ),
      senderPublicKey: key,
      createdAt: DateTime.now(),
    );
    expect(await receiver.receive(packet), ReceiveResult.stored);
    expect(await receiver.receive(packet), ReceiveResult.duplicate);
    expect(signals, 1);
    final stored = (await db.select(db.messages).get()).single;
    expect(stored.readAt, null);
    expect(await unread.watchCount(localId).first, 1);
    expect(
      (await messages.readConversation(stored.conversationId))
          .messages
          .single
          .text,
      'secret reçu',
    );
  });

  test('pont Android : aucun clair transmis à la notification', () async {
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(AndroidMessageNotifications.channel, (
      call,
    ) async {
      calls.add(call);
      return call.method == 'requestPermissionOnce' ? true : null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(
        AndroidMessageNotifications.channel,
        null,
      ),
    );
    final native = AndroidMessageNotifications();
    expect(await native.requestPermissionOnce(), true);
    await native.show(conversationId: 'conversation', contactName: 'Alice');
    await native.cancel('conversation');
    expect(calls.map((c) => c.method), [
      'requestPermissionOnce',
      'show',
      'cancel',
    ]);
    expect(calls[1].arguments, {
      'conversationId': 'conversation',
      'contactName': 'Alice',
    });
    expect(calls[1].arguments.toString(), isNot(contains('secret reçu')));
  });

  test('migration 9→10 : historique déjà lu, blob et file inchangés', () async {
    final directory = await Directory.systemTemp.createTemp('reimei-unread-');
    final file = File('${directory.path}/history.sqlite');
    var history = AppDatabase(NativeDatabase(file));
    try {
      final now = DateTime(2026, 12, 20, 12);
      await history
          .into(history.conversations)
          .insert(
            ConversationsCompanion.insert(
              id: 'old-conversation',
              title: 'Historique',
              updatedAt: now,
            ),
          );
      await history
          .into(history.messages)
          .insert(
            MessagesCompanion.insert(
              id: 'old-message',
              conversationId: 'old-conversation',
              senderId: 'old-contact',
              ciphertext: Uint8List.fromList([9, 8, 7]),
              createdAt: now,
            ),
          );
      await history
          .into(history.outboxPackets)
          .insert(
            OutboxPacketsCompanion.insert(
              id: 'old-message',
              messageId: 'old-message',
              type: 'message',
              payload: Uint8List.fromList([9, 8, 7]),
              createdAt: now,
              updatedAt: now,
            ),
          );
      // Reconstitue exactement l'absence de colonne en version 9.
      await history.customStatement('ALTER TABLE messages DROP COLUMN read_at');
      await history.customStatement('PRAGMA user_version = 9');
      await history.close();
      history = AppDatabase(NativeDatabase(file));
      final row = (await history.select(history.messages).get()).single;
      expect(row.readAt, row.createdAt);
      expect(row.ciphertext, [9, 8, 7]);
      expect(await UnreadMessagesRepository(history).watchCount('me').first, 0);
      final pending =
          (await history.select(history.outboxPackets).get()).single;
      expect(pending.payload, [9, 8, 7]);
      expect(pending.attempts, 0);
      expect(pending.state, 0);
      expect(
        (await history.customSelect('PRAGMA user_version').getSingle())
            .read<int>('user_version'),
        10,
      );
    } finally {
      await history.close();
      await directory.delete(recursive: true);
    }
  });
}
