import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reimei/app/app.dart';
import 'package:reimei/app/router.dart';
import 'package:reimei/core/notifications/message_notifications.dart';
import 'package:reimei/core/providers.dart';
import 'package:reimei/core/storage/database.dart';
import 'package:reimei/core/storage/identity_repository.dart';
import 'package:reimei/core/storage/private_key_store.dart';

class _Notifications extends NoMessageNotifications {
  final cancelled = <String>[];

  @override
  Future<void> cancel(String conversationId) async {
    cancelled.add(conversationId);
  }
}

void main() {
  late AppDatabase db;
  late MemoryPrivateKeyStore keys;
  late _Notifications notifications;
  final now = DateTime(2026, 12, 20, 12);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    keys = MemoryPrivateKeyStore();
    await IdentityRepository(db, keys).loadOrCreate();
    notifications = _Notifications();
    await db
        .into(db.conversations)
        .insert(
          ConversationsCompanion.insert(
            id: 'alice',
            title: 'Alice',
            updatedAt: now,
          ),
        );
    appRouter.go('/home');
  });
  tearDown(() => db.close());

  Future<void> received(String id) async {
    await db
        .into(db.messages)
        .insert(
          MessagesCompanion.insert(
            id: id,
            conversationId: 'alice',
            senderId: 'contact-alice',
            ciphertext: Uint8List.fromList([65]),
            createdAt: now,
          ),
        );
  }

  Future<void> pumpUi(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
  }

  testWidgets('compteur direct partagé ; ouvrir puis quitter un fil', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(600, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await received('one');
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        privateKeyStoreProvider.overrideWithValue(keys),
        messageNotificationsProvider.overrideWithValue(notifications),
      ],
    );
    try {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const ReimeiApp(),
        ),
      );
      await pumpUi(tester);
      expect(find.text('1 non lu'), findsOneWidget);
      expect(find.byType(Badge), findsWidgets);

      await received('two');
      await pumpUi(tester);
      expect(find.text('2 non lus'), findsOneWidget);
      final badges = tester.widgetList<Badge>(find.byType(Badge));
      expect(badges.every((badge) => (badge.label as Text).data == '2'), true);
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Messages'),
        ),
      );
      await pumpUi(tester);
      await tester.tap(find.text('Alice'));
      await pumpUi(tester);
      expect(appRouter.state.uri.path, '/messages/alice');
      expect(await container.read(unreadMessagesCountProvider.future), 0);
      expect(find.byType(Badge), findsNothing);
      expect(notifications.cancelled, contains('alice'));

      // L'écran de conversation reste monté dans le StatefulShell :
      // seul l'onglet réellement visible peut faire passer un message à lu.
      await tester.tap(find.text('Accueil'));
      await pumpUi(tester);
      await received('hidden');
      await container.read(messageAlertsProvider).received('alice', 'Alice');
      await pumpUi(tester);
      expect(find.text('1 non lu'), findsOneWidget);
      expect(find.byType(Badge), findsWidgets);

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Messages'),
        ),
      );
      await pumpUi(tester);
      expect(await container.read(unreadMessagesCountProvider.future), 0);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await received('background');
      await container.read(messageAlertsProvider).received('alice', 'Alice');
      await pumpUi(tester);
      expect(await container.read(unreadMessagesCountProvider.future), 1);
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await pumpUi(tester);
      expect(await container.read(unreadMessagesCountProvider.future), 0);
      expect(tester.takeException(), null);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      await tester.pump(Duration.zero);
    }
  });
}
