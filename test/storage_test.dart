import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reimei/core/models/checkin_status.dart';
import 'package:reimei/core/models/resource_item.dart';
import 'package:reimei/core/storage/checkins_repository.dart';
import 'package:reimei/core/storage/database.dart';
import 'package:reimei/core/storage/identity_repository.dart';
import 'package:reimei/core/storage/private_key_store.dart';
import 'package:reimei/core/models/personal_stock.dart';
import 'package:reimei/core/storage/messages_repository.dart';
import 'package:reimei/core/storage/contacts_repository.dart';
import 'package:reimei/core/storage/personal_stock_repository.dart';
import 'package:reimei/core/storage/resources_repository.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('identité locale persistée après redémarrage simulé', () async {
    final repo = IdentityRepository(db, MemoryPrivateKeyStore());
    final first = await repo.loadOrCreate();
    final second = await repo.loadOrCreate();
    expect(second.id, first.id);
    expect(second.displayName, 'Moi');
  });

  test('conversation et message persistent', () async {
    final identity = IdentityRepository(db, MemoryPrivateKeyStore());
    await identity.loadOrCreate();
    final contactId = await ContactsRepository(
      db,
      identity,
    ).add('Voisins', base64Encode(List<int>.generate(32, (i) => i + 1)));
    final repo = MessagesRepository(db, identity);
    await repo.createConversation(contactId);
    final conversations = await repo.getConversations();
    expect(conversations, hasLength(1));

    await repo.sendMessage(conversations.first.id, 'Eau disponible');
    final messages = await repo.getMessages(conversations.first.id);
    expect(messages, hasLength(1));
    expect(messages.first.priority, 0);

    final alertId = await repo.sendMessage(
      conversations.first.id,
      'URGENCE – J’ai besoin d’aide immédiatement.',
      priority: 1,
    );
    final withAlert = await repo.getMessages(conversations.first.id);
    expect(withAlert, hasLength(2));
    expect(withAlert.last.id, alertId);
    expect(withAlert.last.priority, 1);
  });

  test('ressource et check-in persistent', () async {
    final resources = ResourcesRepository(db);
    final categories = await resources.getCategories();
    expect(categories.where((c) => c.isFixed), hasLength(5));
    expect(categories.map((c) => c.name), containsAll(['Eau', 'Nourriture']));

    final custom = await resources.createCategory('Vêtements');
    expect(custom.name, 'Vêtements');
    expect(
      (await resources.getCategories()).any((c) => c.id == custom.id),
      isTrue,
    );

    await resources.add(
      kind: ResourceKind.surplus,
      title: '6 bouteilles',
      categoryId: 'fixed-water',
      notes: 'eau potable',
      approxLocationLabel: 'hall',
    );
    final stored = await resources.getAll();
    expect(stored, hasLength(1));
    expect(stored.first.categoryId, 'fixed-water');
    expect(stored.first.title, '6 bouteilles');
    expect(stored.first.quantity, 1);
    expect(stored.first.notes, 'eau potable');
    expect(stored.first.approxLocationLabel, 'hall');

    await resources.adjustQuantity(stored.first.id, 2);
    await resources.adjustQuantity(stored.first.id, -1);
    final adjusted = await resources.getAll();
    expect(adjusted.first.quantity, 2);

    await resources.adjustQuantity(stored.first.id, -5);
    expect((await resources.getAll()).first.quantity, 0);

    await resources.setStatus(stored.first.id, ResourceStatus.shared);
    expect(
      (await resources.getAll()).first.status,
      ResourceStatus.shared.index,
    );

    await resources.setStatus(stored.first.id, ResourceStatus.resolved);
    expect(await resources.getAll(), isEmpty);

    await resources.add(
      kind: ResourceKind.need,
      title: 'Couverture',
      categoryId: custom.id,
    );
    final need = (await resources.getAll()).single;
    await resources.delete(need.id);
    expect(await resources.getAll(), isEmpty);

    final identity = await IdentityRepository(
      db,
      MemoryPrivateKeyStore(),
    ).loadOrCreate();
    final checkins = CheckinsRepository(db);
    await checkins.save(
      identityId: identity.id,
      status: CheckinStatusKind.needHelp,
      note: 'batterie faible',
    );
    final latest = await checkins.getLatestFor(identity.id);
    expect(latest, isNotNull);
    expect(latest!.status, CheckinStatusKind.needHelp.index);
  });

  test('stock personnel et autonomie persistent', () async {
    final stock = PersonalStockRepository(db);
    var snapshot = await stock.load();
    expect(snapshot.peopleCount, 1);
    expect(snapshot.quantities['stock-water'], 0);

    await stock.setQuantity('stock-water', 8);
    await stock.setQuantity('stock-food', 5);
    await stock.setPeopleCount(2);
    snapshot = await stock.load();

    expect(snapshot.peopleCount, 2);
    expect(snapshot.quantities['stock-water'], 8);
    expect(snapshot.quantities['stock-food'], 5);

    final autonomy = estimateAutonomy(
      people: snapshot.peopleCount,
      quantities: snapshot.quantities,
    );
    // 8 L / (2 personnes * 2 L) = 2 jours ; 5 rations / 2 = 2,5 jours.
    expect(autonomy.days, 2);
    expect(autonomy.limitingName, 'Eau');

    await stock.adjustQuantity('stock-water', -20);
    expect((await stock.load()).quantities['stock-water'], 0);
  });
}
