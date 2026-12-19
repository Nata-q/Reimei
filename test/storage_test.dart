import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reimei/core/models/checkin_status.dart';
import 'package:reimei/core/models/resource_item.dart';
import 'package:reimei/core/storage/checkins_repository.dart';
import 'package:reimei/core/storage/database.dart';
import 'package:reimei/core/storage/identity_repository.dart';
import 'package:reimei/core/storage/messages_repository.dart';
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
    final repo = IdentityRepository(db);
    final first = await repo.loadOrCreate();
    final second = await repo.loadOrCreate();
    expect(second.id, first.id);
    expect(second.displayName, 'Moi');
  });

  test('conversation et message persistent', () async {
    final repo = MessagesRepository(db);
    await repo.createConversation('Voisins');
    final conversations = await repo.getConversations();
    expect(conversations, hasLength(1));

    await repo.sendMessage(
      conversations.first.id,
      'Eau disponible',
      'local-placeholder',
    );
    final messages = await repo.getMessages(conversations.first.id);
    expect(messages, hasLength(1));
  });

  test('ressource et check-in persistent', () async {
    final resources = ResourcesRepository(db);
    await resources.add(
      kind: ResourceKind.surplus,
      title: '6 bouteilles',
      category: ResourceCategory.water,
    );
    final stored = await resources.getAll();
    expect(stored, hasLength(1));
    expect(stored.first.category, ResourceCategory.water.index);
    expect(stored.first.title, '6 bouteilles');
    expect(stored.first.quantity, 1);

    await resources.adjustQuantity(stored.first.id, 2);
    await resources.adjustQuantity(stored.first.id, -1);
    final adjusted = await resources.getAll();
    expect(adjusted.first.quantity, 2);

    await resources.adjustQuantity(stored.first.id, -5);
    expect((await resources.getAll()).first.quantity, 0);

    final identity = await IdentityRepository(db).loadOrCreate();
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
}
