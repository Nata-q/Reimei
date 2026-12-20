import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/message.dart';
import '../../core/providers.dart';
import '../../core/storage/messages_repository.dart';

/// Fil de discussion local + champ d'envoi.
class ConversationScreen extends ConsumerWidget {
  const ConversationScreen({
    required this.conversationId,
    this.title = 'Conversation',
    super.key,
  });

  final String conversationId;
  final String title;

  Future<void> _send(WidgetRef ref, String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    await ref
        .read(messagesRepositoryProvider)
        .sendMessage(conversationId, trimmed);
    ref.invalidate(conversationViewProvider(conversationId));
    ref.invalidate(conversationsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncMessages = ref.watch(conversationViewProvider(conversationId));
    final view = asyncMessages.asData?.value;
    final canSend =
        view?.conversation.contactId != null && view?.contact != null;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Column(
        children: [
          if (view != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                view.conversation.contactId == null
                    ? 'Ancienne conversation sans contact : lecture seule. Crée une nouvelle conversation pour envoyer un message chiffré.'
                    : view.contact == null
                    ? 'Contact introuvable. Envoi indisponible.'
                    : !view.contact!.isVerified
                    ? unverifiedKeyWarning
                    : 'Messages chiffrés · remise au transport local uniquement.',
              ),
            ),
          Expanded(
            child: asyncMessages.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Impossible de charger les messages.\n$error',
                        textAlign: TextAlign.center,
                      ),
                      TextButton(
                        onPressed: () => ref.invalidate(
                          conversationViewProvider(conversationId),
                        ),
                        child: const Text('Réessayer'),
                      ),
                    ],
                  ),
                ),
              ),
              data: (view) {
                final messages = view.messages;
                if (messages.isEmpty) {
                  return Center(
                    child: Text(
                      'Aucun message — écrivez le premier.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final readable = messages[index];
                    final message = readable.stored;
                    final isLocal = message.senderId == view.localIdentityId;

                    return Align(
                      alignment: isLocal
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
                        ),
                        decoration: BoxDecoration(
                          color: isLocal
                              ? theme.colorScheme.primary.withValues(
                                  alpha: 0.22,
                                )
                              : theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: theme.colorScheme.outline.withValues(
                              alpha: 0.35,
                            ),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (message.priority == 1) ...[
                              Text(
                                'URGENCE',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: const Color(0xFFE57373),
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                ),
                              ),
                              const SizedBox(height: 4),
                            ],
                            if (readable.isLegacy) ...[
                              const Text('Ancien message non chiffré'),
                              const SizedBox(height: 4),
                            ],
                            Text(readable.text),
                            const SizedBox(height: 4),
                            Text(
                              _formatTime(message.createdAt),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            if (!readable.isLegacy && isLocal) ...[
                              Text(_deliveryLabel(message.deliveryState)),
                              if (message.deliveryState ==
                                  MessageDeliveryState.failed.index)
                                TextButton(
                                  onPressed: () async {
                                    try {
                                      await ref
                                          .read(outboxWorkerProvider)
                                          .retry(message.id);
                                    } catch (_) {
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                'Reprise impossible. Réessaie plus tard.',
                                              ),
                                            ),
                                          );
                                    }
                                  },
                                  child: const Text('Réessayer'),
                                ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          _MessageComposer(
            enabled: canSend,
            onSend: (text) => _send(ref, text),
          ),
        ],
      ),
    );
  }
}

class _MessageComposer extends StatefulWidget {
  const _MessageComposer({required this.onSend, required this.enabled});

  final Future<void> Function(String text) onSend;
  final bool enabled;

  @override
  State<_MessageComposer> createState() => _MessageComposerState();
}

class _MessageComposerState extends State<_MessageComposer> {
  final _controller = TextEditingController();
  var _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_sending || !widget.enabled) return;
    final text = _controller.text;
    setState(() => _sending = true);
    try {
      await widget.onSend(text);
      if (mounted) _controller.clear();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Envoi impossible : $error')));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                enabled: widget.enabled && !_sending,
                controller: _controller,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Écrire un message…',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onSubmitted: (_) => _submit(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _sending || !widget.enabled ? null : _submit,
              child: const Text('Envoyer'),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatTime(DateTime dt) {
  final local = dt.toLocal();
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}

String _deliveryLabel(int state) {
  if (state == MessageDeliveryState.pending.index) {
    return 'En attente d’envoi';
  }
  if (state == MessageDeliveryState.queued.index) {
    return 'Remis au réseau local';
  }
  if (state == MessageDeliveryState.failed.index) return 'Échec d’envoi';
  return 'Statut indisponible';
}
