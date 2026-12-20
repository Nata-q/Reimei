import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reimei/core/mesh/mesh_transport.dart';
import 'package:reimei/core/mesh/outbox_worker.dart';
import 'package:reimei/core/models/message.dart';
import 'package:reimei/core/providers.dart';
import 'package:reimei/core/storage/contacts_repository.dart';
import 'package:reimei/core/storage/database.dart';
import 'package:reimei/core/storage/identity_repository.dart';
import 'package:reimei/core/storage/messages_repository.dart';
import 'package:reimei/core/storage/outbox_repository.dart';
import 'package:reimei/core/storage/private_key_store.dart';

class FakeMeshTransport implements MeshTransport {
  final _incoming = StreamController<MeshPacket>.broadcast();
  final peerEvents = StreamController<List<String>>.broadcast();
  final packets = <MeshPacket>[];
  bool rejectStart = false;
  bool rejectSend = false;
  bool noPeer = false;
  bool started = false;
  int incomingReads = 0;
  Completer<void>? sendGate;
  final sendEntered = Completer<void>();

  @override
  Future<void> start() async {
    if (rejectStart) throw StateError('démarrage impossible');
    started = true;
  }

  @override
  Future<void> stop() async => started = false;

  @override
  Future<void> send(MeshPacket packet) async {
    if (!started) throw StateError('transport non démarré');
    packets.add(packet);
    if (!sendEntered.isCompleted) sendEntered.complete();
    await sendGate?.future;
    if (noPeer) throw const MeshNoPeer();
    if (rejectSend) throw StateError('ERREUR SENSIBLE À NE PAS STOCKER');
    emit(packet); // Même comportement d'écho que le stub.
  }

  void emit(MeshPacket packet) => _incoming.add(packet);

  @override
  Stream<MeshPacket> get incoming {
    incomingReads++;
    return _incoming.stream;
  }

  @override
  Stream<List<String>> get peers => peerEvents.stream;

  Future<void> dispose() async {
    await _incoming.close();
    await peerEvents.close();
  }
}

void main() {
  late AppDatabase db;
  late MessagesRepository messages;
  late OutboxRepository outbox;
  late FakeMeshTransport mesh;
  late OutboxWorker worker;
  late String conversationId;
  const plaintext = 'Eau disponible au refuge';

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    final identity = IdentityRepository(db, MemoryPrivateKeyStore());
    await identity.loadOrCreate();
    final contactId = await ContactsRepository(
      db,
      identity,
    ).add('Alice', base64Encode(List<int>.generate(32, (i) => i + 1)));
    messages = MessagesRepository(db, identity);
    conversationId = await messages.createConversation(contactId);
    outbox = OutboxRepository(db);
    mesh = FakeMeshTransport();
    worker = OutboxWorker(outbox, mesh);
  });

  tearDown(() async {
    await mesh.dispose();
    await db.close();
  });

  Future<OutboxPacket> packet() async =>
      (await db.select(db.outboxPackets).get()).single;
  Future<Message> message() async =>
      (await messages.getMessages(conversationId)).single;

  test('MeshNoPeer conserve pending, compteur et lastError intacts', () async {
    await messages.sendMessage(conversationId, plaintext);
    mesh.noPeer = true;
    for (var i = 0; i < 6; i++) {
      await worker.flush();
    }
    final row = await packet();
    expect(row.state, OutboxState.pending.index);
    expect(row.attempts, 0);
    expect(row.lastError, null);
    expect((await message()).deliveryState, MessageDeliveryState.pending.index);
    mesh.noPeer = false;
    await worker.flush();
    expect((await packet()).state, OutboxState.handedOff.index);
    expect((await packet()).attempts, 1);
  });

  test(
    'nouveau pair : réveille pending sans boucle quand aucun pair',
    () async {
      await messages.sendMessage(conversationId, plaintext);
      mesh.noPeer = true;
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          meshTransportProvider.overrideWithValue(mesh),
        ],
      );
      addTearDown(container.dispose);
      container.read(outboxStartupProvider);
      await pumpEventQueue();
      final sends = mesh.packets.length;
      await pumpEventQueue();
      expect(mesh.packets, hasLength(sends));
      expect((await packet()).attempts, 0);
      expect((await packet()).lastError, null);
      mesh.noPeer = false;
      mesh.peerEvents.add(['pair']);
      await db
          .select(db.outboxPackets)
          .watch()
          .firstWhere(
            (rows) => rows.single.state == OutboxState.handedOff.index,
          )
          .timeout(const Duration(seconds: 5));
      mesh.peerEvents.add(['pair']); // Événement répété : pas de nouvel essai.
      await pumpEventQueue();
      expect(mesh.packets, hasLength(sends + 1));
      expect((await packet()).attempts, 1);
    },
  );

  test(
    'envoi : copie exacte du ciphertext, défauts et aucune colonne claire',
    () async {
      final id = await messages.sendMessage(conversationId, plaintext);
      final row = await packet();
      final stored = await message();
      expect(row.id, id);
      expect(row.messageId, id);
      expect(row.type, 'message');
      expect(row.payload, orderedEquals(stored.ciphertext));
      expect(row.payload, isNot(orderedEquals(utf8.encode(plaintext))));
      expect(row.ttlHops, 5);
      expect(row.attempts, 0);
      expect(row.state, OutboxState.pending.index);
      expect(row.lastError, null);
      expect(stored.deliveryState, MessageDeliveryState.pending.index);
      final columns = await db
          .customSelect('PRAGMA table_info(outbox_packets)')
          .get();
      expect(
        columns.map((row) => row.read<String>('name')),
        unorderedEquals([
          'id',
          'message_id',
          'type',
          'payload',
          'ttl_hops',
          'attempts',
          'state',
          'last_error',
          'created_at',
          'updated_at',
        ]),
      );
    },
  );

  test(
    'échec insertion outbox : transaction annule aussi le message',
    () async {
      await db.customStatement('''
      CREATE TRIGGER reject_outbox BEFORE INSERT ON outbox_packets
      BEGIN SELECT RAISE(ABORT, 'test transaction'); END
    ''');
      await expectLater(
        messages.sendMessage(conversationId, plaintext),
        throwsA(isA<Exception>()),
      );
      expect(await messages.getMessages(conversationId), isEmpty);
      expect(await outbox.getPending(), isEmpty);
    },
  );

  test(
    'échec transport : pending, compteur incrémenté, pas de doublon',
    () async {
      await messages.sendMessage(conversationId, plaintext);
      final original = await packet();
      mesh.rejectSend = true;
      await worker.flush();
      final row = await packet();
      expect(row.state, OutboxState.pending.index);
      expect(row.attempts, 1);
      expect(row.lastError, 'Transport local indisponible.');
      expect(row.payload, original.payload);
      expect(await messages.getMessages(conversationId), hasLength(1));
      expect(
        (await message()).deliveryState,
        MessageDeliveryState.pending.index,
      );
    },
  );

  test(
    'accepté : handedOff et queued, second flush sans second send',
    () async {
      await messages.sendMessage(conversationId, plaintext);
      final original = await packet();
      await worker.flush();
      final row = await packet();
      expect(row.state, OutboxState.handedOff.index);
      expect(row.attempts, 1);
      expect(row.lastError, null);
      expect(
        (await message()).deliveryState,
        MessageDeliveryState.queued.index,
      );
      expect(mesh.packets.single.id, original.id);
      expect(mesh.packets.single.type, 'message');
      expect(mesh.packets.single.payload, original.payload);
      expect(mesh.packets.single.ttlHops, 5);
      expect(mesh.packets.single.createdAt, original.createdAt);
      await worker.flush();
      expect(mesh.packets, hasLength(1));
      expect(await outbox.getPending(), isEmpty);
    },
  );

  test(
    '5 échecs puis reprise : même paquet, nouveau budget et succès',
    () async {
      await messages.sendMessage(conversationId, plaintext);
      final original = await packet();
      mesh.rejectSend = true;
      for (var attempt = 1; attempt <= 5; attempt++) {
        await worker.flush();
        expect((await packet()).attempts, attempt);
      }
      expect((await packet()).state, OutboxState.failed.index);
      expect(
        (await message()).deliveryState,
        MessageDeliveryState.failed.index,
      );
      await worker.flush();
      expect(mesh.packets, hasLength(5));
      await outbox.resume(original.id);
      expect((await packet()).state, OutboxState.pending.index);
      expect((await packet()).attempts, 0);
      expect((await packet()).lastError, null);
      expect(
        (await message()).deliveryState,
        MessageDeliveryState.pending.index,
      );
      mesh.rejectSend = false;
      await worker.flush();
      expect((await packet()).state, OutboxState.handedOff.index);
      expect((await packet()).payload, original.payload);
      expect(
        (await message()).deliveryState,
        MessageDeliveryState.queued.index,
      );
      expect(await messages.getMessages(conversationId), hasLength(1));
    },
  );

  test(
    'retry du worker reprend un failed puis flush, jamais un handedOff',
    () async {
      final id = await messages.sendMessage(conversationId, plaintext);
      mesh.rejectSend = true;
      for (var i = 0; i < 5; i++) {
        await worker.flush();
      }
      mesh.rejectSend = false;
      await worker.retry(id);
      expect((await packet()).state, OutboxState.handedOff.index);
      await worker.retry(id);
      expect(mesh.packets, hasLength(6));
      expect((await packet()).attempts, 1);
    },
  );

  test('échec start : pending intact, puis reprise possible', () async {
    await messages.sendMessage(conversationId, plaintext);
    mesh.rejectStart = true;
    await worker.flush();
    expect(mesh.packets, isEmpty);
    expect((await packet()).attempts, 0);
    expect((await packet()).state, OutboxState.pending.index);
    mesh.rejectStart = false;
    await worker.flush();
    expect((await packet()).state, OutboxState.handedOff.index);
  });

  test('incoming et écho avec le même id ne créent aucun message', () async {
    await messages.sendMessage(conversationId, plaintext);
    await worker.flush();
    mesh.emit(mesh.packets.single);
    await pumpEventQueue();
    expect(mesh.incomingReads, 0);
    expect(await messages.getMessages(conversationId), hasLength(1));
    expect(await db.select(db.outboxPackets).get(), hasLength(1));
  });

  test('flush simultanés : une seule tentative pour le même paquet', () async {
    await messages.sendMessage(conversationId, plaintext);
    mesh.sendGate = Completer<void>();
    final first = worker.flush();
    await mesh.sendEntered.future;
    final second = worker.flush();
    mesh.sendGate!.complete();
    await Future.wait([first, second]);
    expect(mesh.packets, hasLength(1));
    expect((await packet()).attempts, 1);
  });

  test(
    'envoi ajouté pendant un flush : les deux ids sont remis une fois',
    () async {
      await messages.sendMessage(conversationId, plaintext);
      mesh.sendGate = Completer<void>();
      final first = worker.flush();
      await mesh.sendEntered.future;
      await messages.sendMessage(conversationId, 'Deuxième message');
      final second = worker.flush();
      mesh.sendGate!.complete();
      await Future.wait([first, second]);
      expect(mesh.packets, hasLength(2));
      expect(mesh.packets.map((p) => p.id).toSet(), hasLength(2));
      expect(await outbox.getPending(), isEmpty);
    },
  );

  test(
    'provider : flush au lancement et après insertion, sans boucle d’échecs',
    () async {
      await messages.sendMessage(conversationId, plaintext);
      mesh.rejectSend = true;
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          meshTransportProvider.overrideWithValue(mesh),
        ],
      );
      addTearDown(container.dispose);
      container.read(outboxStartupProvider);
      await db
          .select(db.outboxPackets)
          .watch()
          .firstWhere((rows) => rows.single.attempts == 1)
          .timeout(const Duration(seconds: 5));
      await pumpEventQueue();
      expect((await packet()).attempts, 1);
      mesh.rejectSend = false;
      await messages.sendMessage(
        conversationId,
        'Message ajouté après lancement',
      );
      await db
          .select(db.outboxPackets)
          .watch()
          .firstWhere(
            (rows) =>
                rows.length == 2 &&
                rows.every((r) => r.state == OutboxState.handedOff.index),
          )
          .timeout(const Duration(seconds: 5));
      expect(mesh.packets, hasLength(3)); // Un échec, deux remises.
      expect(mesh.incomingReads, 0);
    },
  );

  test(
    'provider : un start impossible ne fait pas échouer le démarrage',
    () async {
      await messages.sendMessage(conversationId, plaintext);
      mesh.rejectStart = true;
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          meshTransportProvider.overrideWithValue(mesh),
        ],
      );
      addTearDown(container.dispose);
      expect(() => container.read(outboxStartupProvider), returnsNormally);
      await pumpEventQueue();
      expect((await packet()).state, OutboxState.pending.index);
      expect((await packet()).attempts, 0);
      expect(mesh.packets, isEmpty);
    },
  );

  test(
    'réouverture SQLite après échec : même blob, id et message repris',
    () async {
      final dir = await Directory.systemTemp.createTemp('reimei-outbox-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/outbox.sqlite');
      final disk = AppDatabase(NativeDatabase(file));
      late OutboxPacket before;
      try {
        final identity = IdentityRepository(disk, MemoryPrivateKeyStore());
        await identity.loadOrCreate();
        final contact = await ContactsRepository(
          disk,
          identity,
        ).add('Alice', base64Encode(List<int>.generate(32, (i) => i + 1)));
        final repo = MessagesRepository(disk, identity);
        final conversation = await repo.createConversation(contact);
        await repo.sendMessage(conversation, plaintext);
        mesh.rejectSend = true;
        final queue = OutboxRepository(disk);
        await OutboxWorker(queue, mesh).flush();
        before = (await queue.getPending()).single;
      } finally {
        await disk.close();
      }
      final reopened = AppDatabase(NativeDatabase(file));
      try {
        final queue = OutboxRepository(reopened);
        final restored = (await queue.getPending()).single;
        expect(restored.id, before.id);
        expect(restored.payload, before.payload);
        expect(restored.attempts, 1);
        mesh.rejectSend = false;
        await OutboxWorker(queue, mesh).flush();
        expect(await queue.getPending(), isEmpty);
        final stored = (await reopened.select(reopened.messages).get()).single;
        expect(stored.id, before.messageId);
        expect(stored.ciphertext, before.payload);
        expect(stored.deliveryState, MessageDeliveryState.queued.index);
      } finally {
        await reopened.close();
      }
    },
  );

  test(
    'migration 8 vers 9 : ajoute seulement une file vide, conserve les blobs',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'reimei-outbox-migration-',
      );
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/migration.sqlite');
      final old = AppDatabase(NativeDatabase(file));
      late Message stored;
      try {
        final identity = IdentityRepository(old, MemoryPrivateKeyStore());
        await identity.loadOrCreate();
        final contact = await ContactsRepository(
          old,
          identity,
        ).add('Alice', base64Encode(List<int>.generate(32, (i) => i + 1)));
        final repo = MessagesRepository(old, identity);
        final conversation = await repo.createConversation(contact);
        await repo.sendMessage(conversation, plaintext);
        stored = (await repo.getMessages(conversation)).single;
        await old.customStatement('DROP TABLE outbox_packets');
        await old.customStatement('ALTER TABLE messages DROP COLUMN read_at');
        await old.customStatement('PRAGMA user_version = 8');
      } finally {
        await old.close();
      }
      final upgraded = AppDatabase(NativeDatabase(file));
      try {
        expect(await upgraded.select(upgraded.outboxPackets).get(), isEmpty);
        final row = (await upgraded.select(upgraded.messages).get()).single;
        expect(row.id, stored.id);
        expect(row.ciphertext, stored.ciphertext);
        expect(row.deliveryState, stored.deliveryState);
        expect(
          await upgraded.select(upgraded.storedIdentities).get(),
          hasLength(1),
        );
        expect(
          await upgraded.select(upgraded.storedContacts).get(),
          hasLength(1),
        );
      } finally {
        await upgraded.close();
      }
    },
  );
}
