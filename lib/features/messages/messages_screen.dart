import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/storage/database.dart';

/// Conversations locales (Drift), invalidable pour refresh.
final conversationsProvider = FutureProvider<List<Conversation>>((ref) {
  return ref.watch(messagesRepositoryProvider).getConversations();
});

/// Liste des conversations + création via FAB.
class MessagesScreen extends ConsumerWidget {
  const MessagesScreen({super.key});

  Future<void> _promptCreate(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final title = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Nouvelle conversation'),
          content: TextField(
            controller: controller,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Titre',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (value) {
              Navigator.of(dialogContext).pop(value.trim());
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(controller.text.trim());
              },
              child: const Text('Créer'),
            ),
          ],
        );
      },
    );
    controller.dispose();

    if (title == null || title.isEmpty) return;

    await ref.read(messagesRepositoryProvider).createConversation(title);
    ref.invalidate(conversationsProvider);
  }

  void _openConversation(BuildContext context, Conversation conversation) {
    final encodedTitle = Uri.encodeComponent(conversation.title);
    context.push('/messages/${conversation.id}?title=$encodedTitle');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conversationsAsync = ref.watch(conversationsProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Messages')),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _promptCreate(context, ref),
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
