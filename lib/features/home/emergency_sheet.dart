import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/mesh/mesh_transport.dart';
import '../../core/providers.dart';

const kEmergencyMessage = 'URGENCE – J’ai besoin d’aide immédiatement.';
const kEmergencyPriority = 1;

/// Feuille rapide pour envoyer une alerte locale.
Future<void> showEmergencySheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF1C2028),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => const EmergencySheet(),
  );
}

class EmergencySheet extends ConsumerStatefulWidget {
  const EmergencySheet({super.key});

  @override
  ConsumerState<EmergencySheet> createState() => _EmergencySheetState();
}

class _EmergencySheetState extends ConsumerState<EmergencySheet> {
  final _messageCtrl = TextEditingController(text: kEmergencyMessage);
  final _recipientCtrl = TextEditingController();
  String? _conversationId;
  var _sending = false;

  @override
  void dispose() {
    _messageCtrl.dispose();
    _recipientCtrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _messageCtrl.text.trim();
    if (text.isEmpty || _sending) return;

    setState(() => _sending = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final repo = ref.read(messagesRepositoryProvider);
      final typed = _recipientCtrl.text.trim();
      final conversationId = _conversationId ??
          await repo.findOrCreateConversation(
            typed.isEmpty ? 'Urgence' : typed,
          );

      final messageId = await repo.sendMessage(
        conversationId,
        text,
        'local-placeholder',
        priority: kEmergencyPriority,
      );
      ref.invalidate(conversationsProvider);

      var propagated = false;
      try {
        final mesh = ref.read(meshTransportProvider);
        await mesh.start();
        await mesh.send(
          MeshPacket(
            id: messageId,
            type: 'emergency',
            payload: utf8.encode(text),
            createdAt: DateTime.now(),
          ),
        );
        propagated = true;
      } catch (_) {
        propagated = false;
      }

      if (!mounted) return;
      Navigator.of(context).pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            propagated
                ? 'Alerte envoyée'
                : 'Alerte enregistrée et prête à être propagée',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Envoi impossible : $error')),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final conversationsAsync = ref.watch(conversationsProvider);
    final theme = Theme.of(context);
    final bottom = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.outline,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Alerte d’urgence',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Choisis une conversation, ou saisis un nom. Sans destinataire, l’alerte part dans « Urgence ».',
              style: theme.textTheme.bodySmall?.copyWith(
                color: const Color(0xFFC5CAD3),
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            conversationsAsync.when(
              loading: () => const LinearProgressIndicator(),
              error: (error, _) => Text('Conversations indisponibles : $error'),
              data: (conversations) {
                if (conversations.isEmpty) {
                  return Text(
                    'Aucune conversation pour le moment.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: const Color(0xFFC5CAD3),
                    ),
                  );
                }
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final conversation in conversations)
                      ChoiceChip(
                        selected: _conversationId == conversation.id,
                        showCheckmark: false,
                        label: Text(conversation.title),
                        onSelected: (_) {
                          setState(() {
                            _conversationId = conversation.id;
                            _recipientCtrl.clear();
                          });
                        },
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _recipientCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Nom ou identifiant temporaire',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) {
                if (_conversationId != null) {
                  setState(() => _conversationId = null);
                }
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _messageCtrl,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Message',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFD64545),
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: _sending ? null : _send,
              child: Text(_sending ? 'Envoi…' : 'Envoyer l’alerte'),
            ),
          ],
        ),
      ),
    );
  }
}