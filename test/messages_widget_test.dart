import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reimei/app/theme.dart';
import 'package:reimei/core/providers.dart';
import 'package:reimei/core/storage/database.dart';
import 'package:reimei/core/storage/messages_repository.dart';
import 'package:reimei/features/messages/conversation_screen.dart';

void main() {
  for (final legacy in [true, false]) {
    testWidgets(
      legacy
          ? 'ancien message marqué et fil en lecture seule'
          : 'texte en mémoire, avertissement et statut pending affichés',
      (tester) async {
        final now = DateTime.now();
        final message = Message(
          id: 'm',
          conversationId: 'c',
          senderId: 'local-id',
          ciphertext: Uint8List.fromList(
            utf8.encode('OCTETS À NE PAS AFFICHER'),
          ),
          deliveryState: 0,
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
          expect(find.text('En attente · non propagé'), findsOneWidget);
          expect(send.onPressed, isNotNull);
        }
      },
    );
  }
}
