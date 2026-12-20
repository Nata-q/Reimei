import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reimei/core/crypto/crypto_service.dart';
import 'package:reimei/core/storage/contacts_repository.dart';
import 'package:reimei/core/storage/database.dart';
import 'package:reimei/core/storage/identity_repository.dart';
import 'package:reimei/core/storage/private_key_store.dart';

void main() {
  late AppDatabase db;
  late IdentityRepository identity;
  late ContactsRepository repo;
  final bytes = List<int>.generate(32, (i) => i + 1);
  final key = base64Encode(bytes);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    identity = IdentityRepository(db, MemoryPrivateKeyStore());
    await identity.loadOrCreate();
    repo = ContactsRepository(db, identity);
  });
  tearDown(() => db.close());

  test('ajout, canonicalisation, relecture et empreinte calculée', () async {
    final id = await repo.add(
      '  Alice  ',
      ' \n${key.substring(0, 20)} ${key.substring(20)}\n',
    );
    final contact = (await repo.getAll()).single;
    expect(contact.id, id);
    expect(contact.displayName, 'Alice');
    expect(contact.publicKey, key);
    expect(contact.isVerified, false);
    expect(
      contact.publicKeyFingerprint,
      await CryptoService().fingerprint(
        SimplePublicKey(bytes, type: KeyPairType.x25519),
      ),
    );
    expect((await ContactsRepository(db, identity).getAll()).single.id, id);
  });

  test(
    'noms, clé illisible, mauvaise longueur, doublon et propre clé rejetés',
    () async {
      for (final name in ['', ' ', List.filled(41, 'a').join()]) {
        await expectLater(
          repo.add(name, key),
          throwsA(isA<ContactException>()),
        );
      }
      for (final bad in [
        '',
        '%%%!',
        base64Encode([1, 2]),
        base64Encode(List.filled(33, 1)),
      ]) {
        await expectLater(
          repo.add('Alice', bad),
          throwsA(isA<ContactException>()),
        );
      }
      await expectLater(
        repo.add('Moi', await identity.ownPublicKeyBase64()),
        throwsA(isA<ContactException>()),
      );
      await repo.add('Alice', key);
      await expectLater(
        repo.add('Autre', '  $key  '),
        throwsA(isA<ContactException>()),
      );
      expect(await repo.getAll(), hasLength(1));
    },
  );

  test('clé locale vide ou absente : échec explicite', () async {
    await db.customStatement("UPDATE stored_identities SET public_key = ''");
    await expectLater(repo.add('Alice', key), throwsA(isA<ContactException>()));
    await db.delete(db.storedIdentities).go();
    await expectLater(repo.add('Alice', key), throwsA(isA<ContactException>()));
    expect(await repo.getAll(), isEmpty);
  });

  test(
    'renommer conserve id, clé et empreinte ; vérifier puis supprimer',
    () async {
      final id = await repo.add('Alice', key);
      final before = (await repo.getAll()).single;
      await repo.rename(id, '  Aline ');
      final after = (await repo.getAll()).single;
      expect(after.displayName, 'Aline');
      expect(after.id, before.id);
      expect(after.publicKey, before.publicKey);
      expect(after.publicKeyFingerprint, before.publicKeyFingerprint);
      await expectLater(repo.rename(id, ' '), throwsA(isA<ContactException>()));
      await repo.setVerified(id, true);
      expect((await repo.getAll()).single.isVerified, true);
      await repo.setVerified(id, false);
      expect((await repo.getAll()).single.isVerified, false);
      await repo.delete(id);
      expect(await repo.getAll(), isEmpty);
    },
  );

  test(
    'migration 6 vers 7 conserve l’identité et les données existantes',
    () async {
      final dir = await Directory.systemTemp.createTemp('reimei-contacts-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/migration.sqlite');
      final old = AppDatabase(NativeDatabase(file));
      final keys = MemoryPrivateKeyStore();
      final oldIdentity = await IdentityRepository(old, keys).loadOrCreate();
      await old.customStatement(
        "INSERT INTO conversations (id, title, updated_at) VALUES ('test', 'Voisins', 1)",
      );
      await old.customStatement('DROP TABLE stored_contacts');
      await old.customStatement('ALTER TABLE conversations DROP COLUMN contact_id');
      await old.customStatement('DROP TABLE outbox_packets');
      await old.customStatement('ALTER TABLE messages DROP COLUMN read_at');
      await old.customStatement('PRAGMA user_version = 6');
      await old.close();
      final migrated = AppDatabase(NativeDatabase(file));
      try {
        expect(await migrated.select(migrated.storedContacts).get(), isEmpty);
        expect(
          (await migrated.select(migrated.storedIdentities).get()).single.id,
          oldIdentity.id,
        );
        expect(
          (await migrated.select(migrated.conversations).get()).single.title,
          'Voisins',
        );
      } finally {
        await migrated.close();
      }
    },
  );
}
