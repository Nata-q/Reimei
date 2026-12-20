import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reimei/core/storage/database.dart';
import 'package:reimei/core/storage/identity_repository.dart';
import 'package:reimei/core/storage/private_key_store.dart';

void main() {
  late AppDatabase db;
  late MemoryPrivateKeyStore keys;
  late IdentityRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    keys = MemoryPrivateKeyStore();
    repo = IdentityRepository(db, keys);
  });

  tearDown(() async {
    await db.close();
  });

  test('loadOrCreate est stable et ne stocke pas la graine dans Drift', () async {
    final first = await repo.loadOrCreate();
    final second = await repo.loadOrCreate();

    expect(second.id, first.id);
    expect(second.publicKeyFingerprint, first.publicKeyFingerprint);
    expect(second.displayName, 'Moi');
    expect(first.publicKeyFingerprint, matches(RegExp(r'^[0-9A-F]{16}$')));

    final seed = await keys.read();
    expect(seed, isNotNull);
    expect(seed, hasLength(32));

    final rows = await db.select(db.storedIdentities).get();
    expect(rows, hasLength(1));
    expect(rows.single.publicKey, isNotEmpty);

    final seedB64 = base64Encode(seed!);
    final seedHex = seed
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join()
        .toUpperCase();
    for (final row in rows) {
      final columns = [
        row.id,
        row.displayName,
        row.publicKeyFingerprint,
        row.publicKey,
        row.createdAt.toIso8601String(),
      ];
      for (final column in columns) {
        expect(column, isNot(contains(seedB64)));
        expect(column.toUpperCase(), isNot(contains(seedHex)));
      }
    }
    final pair = await repo.localKeyPair();
    final restoredPublic = await pair.extractPublicKey();
    expect(restoredPublic.bytes, isNotEmpty);
  });

  test('rename change le nom sans changer l’id ni l’empreinte', () async {
    final created = await repo.loadOrCreate();
    final renamed = await repo.rename('  Camille  ');

    expect(renamed.displayName, 'Camille');
    expect(renamed.id, created.id);
    expect(renamed.publicKeyFingerprint, created.publicKeyFingerprint);

    final reloaded = await repo.loadOrCreate();
    expect(reloaded.displayName, 'Camille');
    expect(reloaded.id, created.id);
    expect(reloaded.publicKeyFingerprint, created.publicKeyFingerprint);
  });

  test('rename refuse un nom vide', () async {
    await repo.loadOrCreate();
    expect(() => repo.rename('   '), throwsArgumentError);
    final identity = await repo.loadOrCreate();
    expect(identity.displayName, 'Moi');
  });

  test('une ligne sans graine est recréée', () async {
    final first = await repo.loadOrCreate();
    await keys.delete();
    final recreated = await repo.loadOrCreate();
    expect(recreated.id, isNot(first.id));
    expect(await keys.read(), isNotNull);
  });
}
