import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reimei/app/theme.dart';
import 'package:reimei/core/mesh/outbox_worker.dart';
import 'package:reimei/core/models/message.dart';
import 'package:reimei/core/providers.dart';
import 'package:reimei/core/storage/database.dart';
import 'package:reimei/core/storage/messages_repository.dart';
import 'package:reimei/features/messages/conversation_screen.dart';

void main() {
  for (final (legacy, delivery, isLocal) in [
    (true, MessageDeliveryState.pending, true),
    (false, MessageDeliveryState.pending, true),
    (false, MessageDeliveryState.queued, true),
    (false, MessageDeliveryState.failed, true),
    (false, MessageDeliveryState.queued, false),
  ]) {
    testWidgets(
      legacy
          ? 'ancien message marqué et fil en lecture seule'
          : 'texte en mémoire, ${delivery.name}, local=$isLocal',
      (tester) async {
        final worker = _RetryWorker();
        final now = DateTime.now();
        final message = Message(
          id: 'm',
          conversationId: 'c',
          senderId: isLocal ? 'local-id' : 'alice',
          ciphertext: Uint8List.fromList(
            utf8.encode('OCTETS À NE PAS AFFICHER'),
          ),
          deliveryState: delivery.index,
          priority: 0,
          createdAt: now,
        );
        final view = ConversationView(
          conversation: Conversation(
            id: 'c',
            title: 'Alice',
            contactId: legacy ? null : 'alice',
            updatedAt: now,
          ),
          contact: legacy
              ? null
              : StoredContact(
                  id: 'alice',
                  displayName: 'Alice',
                  publicKey: 'cle-publique',
                  publicKeyFingerprint: '1234567890ABCDEF',
                  isVerified: false,
                  createdAt: now,
                ),
          localIdentityId: 'local-id',
          messages: [
            ReadableMessage(message, 'Texte affiché', isLegacy: legacy),
          ],
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              conversationViewProvider('c').overrideWith((ref) async => view),
              outboxWorkerProvider.overrideWithValue(worker),
            ],
            child: MaterialApp(
              theme: ReimeiTheme.dark,
              home: const ConversationScreen(conversationId: 'c'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Texte affiché'), findsOneWidget);
        expect(find.text('OCTETS À NE PAS AFFICHER'), findsNothing);
        final send = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Envoyer'),
        );
        if (legacy) {
          expect(find.text('Ancien message non chiffré'), findsOneWidget);
          expect(send.onPressed, null);
        } else {
          expect(find.text(unverifiedKeyWarning), findsOneWidget);
          final label = switch (delivery) {
            MessageDeliveryState.pending => 'En attente d’envoi',
            MessageDeliveryState.queued => 'Remis au réseau local',
            MessageDeliveryState.failed => 'Échec d’envoi',
            MessageDeliveryState.delivered => throw StateError('hors scénario'),
          };
          expect(find.text(label), isLocal ? findsOneWidget : findsNothing);
          if (isLocal && delivery == MessageDeliveryState.failed) {
            await tester.tap(find.text('Réessayer'));
            await tester.pumpAndSettle();
            expect(worker.retried, 'm');
          } else {
            expect(find.text('Réessayer'), findsNothing);
          }
          expect(send.onPressed, isNotNull);
        }
      },
    );
  }
}

class _RetryWorker implements OutboxWorker {
  String? retried;
  @override
  Future<void> flush() async {}
  @override
  Future<void> retry(String id) async => retried = id;
}
