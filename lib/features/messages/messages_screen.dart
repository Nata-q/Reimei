import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/storage/database.dart';
import 'contact_picker.dart';

/// Alias local (même instance que [conversationsProvider]).
final _conversationsProvider = conversationsProvider;

/// Liste des conversations + création via FAB.
class MessagesScreen extends ConsumerWidget {
  const MessagesScreen({super.key});

  /// Un nouveau fil choisit son destinataire parmi les contacts locaux.
  Future<void> _createConversation(BuildContext context, WidgetRef ref) async {
    final contact = await pickMessageContact(context);
    if (contact == null || !context.mounted) return;
    try {
      final id = await ref
          .read(messagesRepositoryProvider)
          .createConversation(contact.id);
      ref.invalidate(_conversationsProvider);
      if (!context.mounted) return;
      context.push(
        '/messages/$id?title=${Uri.encodeComponent(contact.displayName)}',
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Création impossible : $error')));
    }
  }

  void _openConversation(BuildContext context, Conversation conversation) {
    final encodedTitle = Uri.encodeComponent(conversation.title);
    context.push('/messages/${conversation.id}?title=$encodedTitle');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conversationsAsync = ref.watch(_conversationsProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Messages')),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _createConversation(context, ref),
        child: const Icon(Icons.add),
      ),
      body: conversationsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Erreur de chargement : $error',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        ),
        data: (conversations) {
          if (conversations.isEmpty) {
            return Center(
              child: Text(
                'Aucune conversation',
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
            itemCount: conversations.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final conversation = conversations[index];
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.chat_bubble_outline),
                  title: Text(conversation.title),
                  subtitle: Text(
                    conversation.contactId == null
                        ? 'Ancienne conversation non chiffrée'
                        : 'Messages chiffrés · stockage local',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _openConversation(context, conversation),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
