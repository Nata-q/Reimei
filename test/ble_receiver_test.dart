import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reimei/core/crypto/crypto_service.dart';
import 'package:reimei/core/mesh/mesh_transport.dart';
import 'package:reimei/core/mesh/message_receiver.dart';
import 'package:reimei/core/storage/contacts_repository.dart';
import 'package:reimei/core/storage/database.dart';
import 'package:reimei/core/storage/identity_repository.dart';
import 'package:reimei/core/storage/messages_repository.dart';
import 'package:reimei/core/storage/private_key_store.dart';

class CountingCrypto extends CryptoService {
  int decryptions = 0;
  @override
  Future<String> decryptUtf8({
    required List<int> blob,
    required SimpleKeyPair localKeyPair,
    required SimplePublicKey remotePublicKey,
  }) {
    decryptions++;
    return super.decryptUtf8(
      blob: blob,
      localKeyPair: localKeyPair,
      remotePublicKey: remotePublicKey,
    );
  }
}

void main() {
  late AppDatabase db;
  late IdentityRepository identity;
  late MessageReceiver receiver;
  late CountingCrypto crypto;
  late MeshPacket packet;
  late SimpleKeyPair remote;
  late List<int> remotePublic;
  late int unknown;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    identity = IdentityRepository(db, MemoryPrivateKeyStore());
    await identity.loadOrCreate();
    crypto = CountingCrypto();
    unknown = 0;
    receiver = MessageReceiver(
      db,
      identity,
      crypto: crypto,
      onUnknownKey: () => unknown++,
    );
    remote = await crypto.generateKeyPair();
    remotePublic = (await remote.extractPublicKey()).bytes;
    final own = SimplePublicKey(
      base64Decode(await identity.ownPublicKeyBase64()),
      type: KeyPairType.x25519,
    );
    packet = MeshPacket(
      id: 'c5fdf097-9568-4eaf-9338-687096811a3d',
      type: 'message',
      payload: await crypto.encryptUtf8(
        plaintext: 'secret',
        localKeyPair: remote,
        remotePublicKey: own,
      ),
      senderPublicKey: remotePublic,
      createdAt: DateTime.now(),
      ttlHops: 0,
    );
  });
  tearDown(() => db.close());

  test(
    'clé inconnue : compteur, aucun contact, aucune insertion ni déchiffrement',
    () async {
      expect(await receiver.receive(packet), ReceiveResult.unknownKey);
      expect(unknown, 1);
      expect(crypto.decryptions, 0);
      expect(await db.select(db.messages).get(), isEmpty);
      expect(await db.select(db.conversations).get(), isEmpty);
      expect(await db.select(db.storedContacts).get(), isEmpty);
      expect(await db.select(db.outboxPackets).get(), isEmpty);
    },
  );

  test(
    'ma propre clé est ignorée sans déchiffrement ni comptage inconnu',
    () async {
      final ownPacket = MeshPacket(
        id: packet.id,
        type: 'message',
        payload: packet.payload,
        senderPublicKey: base64Decode(await identity.ownPublicKeyBase64()),
        createdAt: DateTime.now(),
      );
      expect(await receiver.receive(ownPacket), ReceiveResult.ownKey);
      expect(unknown, 0);
      expect(crypto.decryptions, 0);
      expect(await db.select(db.messages).get(), isEmpty);
    },
  );

  test(
    'contact connu : valide une fois, stocke seulement le blob, sans relais',
    () async {
      final id = await ContactsRepository(
        db,
        identity,
      ).add('Alice', base64Encode(remotePublic));
      final results = await Future.wait([
        receiver.receive(packet),
        receiver.receive(packet),
        receiver.receive(packet),
      ]);
      expect(results, [
        ReceiveResult.stored,
        ReceiveResult.duplicate,
        ReceiveResult.duplicate,
      ]);
      expect(crypto.decryptions, 1);
      final stored = (await db.select(db.messages).get()).single;
      expect(stored.id, packet.id);
      expect(stored.senderId, id);
      expect(stored.ciphertext, packet.payload);
      expect(stored.ciphertext, isNot(orderedEquals(utf8.encode('secret'))));
      expect(await db.select(db.outboxPackets).get(), isEmpty);
      final conversation = (await db.select(db.conversations).get()).single;
      expect(conversation.contactId, id);
      expect(
        (await db.select(db.storedContacts).get()).single.isVerified,
        false,
      );
      final view = await MessagesRepository(
        db,
        identity,
      ).readConversation(conversation.id);
      expect(view.messages.single.text, 'secret');
      expect(view.contact!.isVerified, false);
      final restarted = MessageReceiver(db, identity, crypto: crypto);
      expect(await restarted.receive(packet), ReceiveResult.duplicate);
      expect(crypto.decryptions, 1);
    },
  );

  test('réutilise le fil existant ; paquet corrompu ne crée rien', () async {
    final contactId = await ContactsRepository(
      db,
      identity,
    ).add('Alice', base64Encode(remotePublic));
    final conversationId = await MessagesRepository(
      db,
      identity,
    ).createConversation(contactId);
    expect(await receiver.receive(packet), ReceiveResult.stored);
    expect(
      (await db.select(db.messages).get()).single.conversationId,
      conversationId,
    );
    final bad = MeshPacket(
      id: 'd5fdf097-9568-4eaf-9338-687096811a3d',
      type: 'message',
      payload: List.filled(30, 0),
      senderPublicKey: remotePublic,
      createdAt: DateTime.now(),
    );
    expect(await receiver.receive(bad), ReceiveResult.ignored);
    expect(await db.select(db.messages).get(), hasLength(1));
    expect(await db.select(db.conversations).get(), hasLength(1));
    expect(await db.select(db.outboxPackets).get(), isEmpty);
  });
}
