import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/storage/messages_repository.dart';
import '../messages/contact_picker.dart';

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
  String? _conversationId;
  String? _contactId;
  String? _contactName;
  var _sending = false;

  @override
  void dispose() {
    _messageCtrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _messageCtrl.text.trim();
    if (text.isEmpty || _sending) return;

    setState(() => _sending = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final repo = ref.read(messagesRepositoryProvider);
      if (_conversationId == null && _contactId == null) {
        throw const MessageException(
          'Choisis un contact pour chiffrer l’alerte.',
        );
      }
      final conversationId =
          _conversationId ?? await repo.findOrCreateConversation(_contactId!);

      await repo.sendMessage(
        conversationId,
        text,
        priority: kEmergencyPriority,
      );
      ref.invalidate(conversationsProvider);
      ref.invalidate(conversationViewProvider(conversationId));

      if (!mounted) return;
      Navigator.of(context).pop();
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Alerte chiffrée enregistrée dans la file d’envoi locale.',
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
    final contacts = ref.watch(contactsProvider).asData?.value;
    final selectedContacts = contacts?.where((c) => c.id == _contactId);
    final unverified =
        selectedContacts?.isNotEmpty == true &&
        !selectedContacts!.first.isVerified;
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
              'Choisis une conversation liée à un contact ou un contact enregistré. L’alerte sera chiffrée et mise en file. La remise au transport local ne garantit pas sa réception par le contact.',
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
                final eligible = conversations
                    .where((c) => c.contactId != null)
                    .toList();
                if (eligible.isEmpty) {
                  return Text(
                    'Aucune conversation liée à un contact pour le moment.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: const Color(0xFFC5CAD3),
                    ),
                  );
                }
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final conversation in eligible)
                      ChoiceChip(
                        selected: _conversationId == conversation.id,
                        showCheckmark: false,
                        label: Text(conversation.title),
                        onSelected: (_) {
                          setState(() {
                            _conversationId = conversation.id;
                            _contactId = conversation.contactId;
                            _contactName = null;
                          });
                        },
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _sending
                  ? null
                  : () async {
                      final contact = await pickMessageContact(context);
                      if (!mounted || contact == null) return;
                      setState(() {
                        _conversationId = null;
                        _contactId = contact.id;
                        _contactName = contact.displayName;
                      });
                    },
              child: Text(_contactName ?? 'Choisir un contact'),
            ),
            if (unverified) const Text(unverifiedKeyWarning),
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
