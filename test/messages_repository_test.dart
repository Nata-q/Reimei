import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reimei/core/crypto/crypto_service.dart';
import 'package:reimei/core/storage/contacts_repository.dart';
import 'package:reimei/core/storage/database.dart';
import 'package:reimei/core/storage/identity_repository.dart';
import 'package:reimei/core/storage/messages_repository.dart';
import 'package:reimei/core/storage/private_key_store.dart';

void main() {
  late AppDatabase db;
  late MemoryPrivateKeyStore keys;
  late IdentityRepository identity;
  late MessagesRepository repo;
  late CryptoService crypto;
  late String contactId;
  late String conversationId;
  const text = 'Bonjour, rendez-vous à l’abri à 18 h 🔒';

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    keys = MemoryPrivateKeyStore();
    identity = IdentityRepository(db, keys);
    await identity.loadOrCreate();
    crypto = CryptoService();
    final remote = await crypto.generateKeyPair();
    final public = await remote.extractPublicKey();
    contactId = await ContactsRepository(
      db,
      identity,
    ).add('Alice', base64Encode(public.bytes));
    repo = MessagesRepository(db, identity, crypto: crypto);
    conversationId = await repo.createConversation(contactId);
  });
  tearDown(() => db.close());

  test(
    'nouveau message chiffré, relu uniquement en mémoire après réouverture',
    () async {
      final id = await repo.sendMessage(conversationId, text);
      final raw = (await repo.getMessages(conversationId)).single;
      expect(raw.id, id);
      expect(raw.ciphertext, isNot(orderedEquals(utf8.encode(text))));
      expect(raw.ciphertext.length, utf8.encode(text).length + 12 + 16);
      expect(raw.deliveryState, 0);
      expect(raw.senderId, (await identity.loadOrCreate()).id);
      expect((await repo.getConversation(conversationId)).contactId, contactId);
      expect((await repo.getConversation(conversationId)).title, 'Alice');

      final reopened = MessagesRepository(
        db,
        IdentityRepository(db, keys),
        crypto: CryptoService(),
      );
      final view = await reopened.readConversation(conversationId);
      expect(view.messages.single.text, text);
      expect(view.messages.single.isLegacy, false);
      expect(view.contact!.isVerified, false);
      expect(
        (await reopened.getMessages(conversationId)).single.ciphertext,
        raw.ciphertext,
      );
      final columns = await db
          .customSelect('PRAGMA table_info(messages)')
          .get();
      expect(
        columns.map((c) => c.read<String>('name')),
        unorderedEquals([
          'id',
          'conversation_id',
          'sender_id',
          'ciphertext',
          'delivery_state',
          'priority',
          'created_at',
          'read_at',
        ]),
      );
    },
  );

  test(
    'la même phrase produit deux blobs différents et reste pending',
    () async {
      await repo.sendMessage(conversationId, text);
      await repo.sendMessage(conversationId, text, priority: 1);
      final rows = await repo.getMessages(conversationId);
      expect(rows[0].ciphertext, isNot(orderedEquals(rows[1].ciphertext)));
      expect(rows.every((m) => m.deliveryState == 0), true);
      expect(rows.map((m) => m.priority), containsAll([0, 1]));
    },
  );

  test(
    'autre clé publique : authentification échoue, UI Message illisible',
    () async {
      await repo.sendMessage(conversationId, text);
      final raw = (await repo.getMessages(conversationId)).single;
      final wrong = await (await crypto.generateKeyPair()).extractPublicKey();
      await expectLater(
        crypto.decryptUtf8(
          blob: raw.ciphertext,
          localKeyPair: await identity.localKeyPair(),
          remotePublicKey: wrong,
        ),
        throwsA(isA<Exception>()),
      );
      await (db.update(
        db.storedContacts,
      )..where((t) => t.id.equals(contactId))).write(
        StoredContactsCompanion(publicKey: Value(base64Encode(wrong.bytes))),
      );
      expect(
        (await repo.readConversation(conversationId)).messages.single.text,
        'Message illisible',
      );
    },
  );

  test(
    'ancienne conversation : UTF-8 préservé et nouvel envoi refusé',
    () async {
      await db
          .into(db.conversations)
          .insert(
            ConversationsCompanion.insert(
              id: 'legacy',
              title: 'Ancien fil',
              updatedAt: DateTime.now(),
            ),
          );
      final bytes = Uint8List.fromList(utf8.encode(text));
      await db
          .into(db.messages)
          .insert(
            MessagesCompanion.insert(
              id: 'old',
              conversationId: 'legacy',
              senderId: 'ancien-expediteur',
              ciphertext: bytes,
              createdAt: DateTime.now(),
            ),
          );
      final view = await repo.readConversation('legacy');
      expect(view.messages.single.text, text);
      expect(view.messages.single.isLegacy, true);
      await expectLater(
        repo.sendMessage('legacy', 'Nouveau'),
        throwsA(isA<MessageException>()),
      );
      expect(await repo.getMessages('legacy'), hasLength(1));
      expect((await repo.getMessages('legacy')).single.ciphertext, bytes);
      expect((await repo.getConversation('legacy')).contactId, null);
    },
  );

  test(
    'pas de repli UTF-8 dans un fil chiffré ou avec une clé absente',
    () async {
      await db
          .into(db.messages)
          .insert(
            MessagesCompanion.insert(
              id: 'corrupt',
              conversationId: conversationId,
              senderId: 'test',
              ciphertext: Uint8List.fromList(utf8.encode('NE PAS AFFICHER')),
              createdAt: DateTime.now(),
            ),
          );
      expect(
        (await repo.readConversation(conversationId)).messages.single.text,
        'Message illisible',
      );
      final own = await identity.ownPublicKeyBase64();
      await keys.delete();
      expect(
        (await repo.readConversation(conversationId)).messages.single.text,
        'Message illisible',
      );
      expect(await keys.read(), null);
      expect(await identity.ownPublicKeyBase64(), own);
    },
  );

  test('contact supprimé : fil jamais reclassé en ancien UTF-8', () async {
    await repo.sendMessage(conversationId, text);
    await db.delete(db.storedContacts).go();
    await expectLater(
      repo.sendMessage(conversationId, 'Nouveau'),
      throwsA(isA<MessageException>()),
    );
    await expectLater(
      repo.createConversation(contactId),
      throwsA(isA<MessageException>()),
    );
    final view = await repo.readConversation(conversationId);
    expect(view.messages.single.text, 'Message illisible');
    expect(view.messages.single.isLegacy, false);
    expect(await repo.getMessages(conversationId), hasLength(1));
  });

  test(
    'migration 7 vers 8 conserve les anciens blobs et laisse contactId null',
    () async {
      final dir = await Directory.systemTemp.createTemp('reimei-messages-');
      final file = File('${dir.path}/migration.sqlite');
      final old = AppDatabase(NativeDatabase(file));
      final persistedKeys = MemoryPrivateKeyStore();
      late String ownId;
      late String ownFingerprint;
      late String ownPublic;
      late String savedContactId;
      try {
        final oldIdentity = IdentityRepository(old, persistedKeys);
        final own = await oldIdentity.loadOrCreate();
        ownId = own.id;
        ownFingerprint = own.publicKeyFingerprint;
        ownPublic = await oldIdentity.ownPublicKeyBase64();
        savedContactId = await ContactsRepository(old, oldIdentity).add(
          'Contact conservé',
          base64Encode(List<int>.generate(32, (i) => i + 1)),
        );
        await old
            .into(old.conversations)
            .insert(
              ConversationsCompanion.insert(
                id: 'legacy',
                title: 'Voisins',
                updatedAt: DateTime.now(),
              ),
            );
        await old
            .into(old.messages)
            .insert(
              MessagesCompanion.insert(
                id: 'old',
                conversationId: 'legacy',
                senderId: 'ancien',
                ciphertext: Uint8List.fromList(utf8.encode(text)),
                createdAt: DateTime.now(),
              ),
            );
        await old.customStatement(
          'ALTER TABLE conversations DROP COLUMN contact_id',
        );
        await old.customStatement('DROP TABLE outbox_packets');
        await old.customStatement('ALTER TABLE messages DROP COLUMN read_at');
        await old.customStatement('PRAGMA user_version = 7');
      } finally {
        await old.close();
      }
      final migrated = AppDatabase(NativeDatabase(file));
      try {
        final migratedIdentity = IdentityRepository(migrated, persistedKeys);
        final own = await migratedIdentity.loadOrCreate();
        expect(own.id, ownId);
        expect(own.publicKeyFingerprint, ownFingerprint);
        expect(await migratedIdentity.ownPublicKeyBase64(), ownPublic);
        expect(
          (await migrated.select(migrated.storedContacts).get()).single.id,
          savedContactId,
        );
        final migratedRepo = MessagesRepository(migrated, migratedIdentity);
        final view = await migratedRepo.readConversation('legacy');
        expect(view.conversation.contactId, null);
        expect(view.messages.single.text, text);
        expect(view.messages.single.isLegacy, true);
        expect(
          (await migratedRepo.getMessages('legacy')).single.ciphertext,
          orderedEquals(utf8.encode(text)),
        );
      } finally {
        await migrated.close();
        await dir.delete(recursive: true);
      }
    },
  );
}
