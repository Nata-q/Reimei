import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/storage/database.dart';

String groupedContactFingerprint(String value) =>
    RegExp(r'.{1,4}').allMatches(value).map((m) => m.group(0)).join(' ');

class ContactsScreen extends ConsumerWidget {
  const ContactsScreen({super.key, this.contactId});
  final String? contactId;

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref, [
    StoredContact? contact,
  ]) async {
    final name = TextEditingController(text: contact?.displayName);
    final key = TextEditingController();
    var saving = false;
    String? error;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(contact == null ? 'Ajouter un contact' : 'Renommer'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  onChanged: (_) {
                    if (error != null) setState(() => error = null);
                  },
                  maxLength: 40,
                  enabled: !saving,
                  decoration: const InputDecoration(labelText: 'Nom'),
                ),
                if (contact == null)
                  TextField(
                    controller: key,
                    onChanged: (_) {
                      if (error != null) setState(() => error = null);
                    },
                    enabled: !saving,
                    minLines: 2,
                    maxLines: 4,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'Clé publique base64',
                    ),
                  ),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dialogContext),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      setState(() {
                        saving = true;
                        error = null;
                      });
                      try {
                        final repo = ref.read(contactsRepositoryProvider);
                        if (contact == null) {
                          await repo.add(name.text, key.text);
                        } else {
                          await repo.rename(contact.id, name.text);
                        }
                        ref.invalidate(contactsProvider);
                        if (dialogContext.mounted) Navigator.pop(dialogContext);
                      } catch (e) {
                        if (dialogContext.mounted) {
                          setState(() {
                            error = e.toString();
                            saving = false;
                          });
                        }
                      }
                    },
              child: Text(saving ? 'Enregistrement…' : 'Enregistrer'),
            ),
          ],
        ),
      ),
    );
    // Le dialogue termine sa transition avant de libérer ses contrôleurs.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    name.dispose();
    key.dispose();
  }

  Future<void> _change(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function() action,
  ) async {
    try {
      await action();
      ref.invalidate(contactsProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<bool> _confirm(BuildContext context, String title, String text) async {
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(title),
            content: Text(text),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Confirmer'),
              ),
            ],
          ),
        ) ??
        false;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncContacts = ref.watch(contactsProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(contactId == null ? 'Contacts de confiance' : 'Contact'),
      ),
      body: asyncContacts.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Chargement impossible : $error'),
              TextButton(
                onPressed: () => ref.invalidate(contactsProvider),
                child: const Text('Réessayer'),
              ),
            ],
          ),
        ),
        data: (contacts) {
          if (contactId != null) {
            final found = contacts.where((c) => c.id == contactId);
            if (found.isEmpty) {
              return const Center(child: Text('Contact introuvable.'));
            }
            final contact = found.single;
            return ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  contact.displayName,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 16),
                SelectableText(
                  groupedContactFingerprint(contact.publicKeyFingerprint),
                ),
                const SizedBox(height: 8),
                Text(
                  contact.isVerified ? 'Vérifié manuellement' : 'Non vérifié',
                ),
                const SizedBox(height: 24),
                OutlinedButton(
                  onPressed: () => _edit(context, ref, contact),
                  child: const Text('Renommer'),
                ),
                OutlinedButton(
                  onPressed: () => _change(context, ref, () async {
                    await Clipboard.setData(
                      ClipboardData(text: contact.publicKey),
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Clé publique copiée')),
                      );
                    }
                  }),
                  child: const Text('Copier la clé publique'),
                ),
                OutlinedButton(
                  onPressed: () async {
                    if (!contact.isVerified &&
                        !await _confirm(
                          context,
                          'Vérifier l’empreinte',
                          '${groupedContactFingerprint(contact.publicKeyFingerprint)}\n\nCompare cette empreinte avec ton contact par un autre moyen fiable. Une clé non vérifiée n’est pas une preuve d’identité.',
                        )) {
                      return;
                    }
                    if (!context.mounted) return;
                    await _change(
                      context,
                      ref,
                      () => ref
                          .read(contactsRepositoryProvider)
                          .setVerified(contact.id, !contact.isVerified),
                    );
                  },
                  child: Text(
                    contact.isVerified
                        ? 'Retirer la vérification'
                        : 'Vérifier manuellement',
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    if (!await _confirm(
                      context,
                      'Supprimer le contact ?',
                      'Supprimer ${contact.displayName} de cet appareil ?',
                    )) {
                      return;
                    }
                    if (!context.mounted) return;
                    await _change(context, ref, () async {
                      await ref
                          .read(contactsRepositoryProvider)
                          .delete(contact.id);
                      if (context.mounted) context.go('/settings/contacts');
                    });
                  },
                  child: const Text('Supprimer'),
                ),
              ],
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Ces contacts restent sur cet appareil, rien n’est envoyé.',
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => _edit(context, ref),
                icon: const Icon(Icons.person_add_outlined),
                label: const Text('Ajouter un contact'),
              ),
              for (final contact in contacts)
                ListTile(
                  title: Text(contact.displayName),
                  subtitle: Text(
                    '${groupedContactFingerprint(contact.publicKeyFingerprint)}\n${contact.isVerified ? 'Vérifié manuellement' : 'Non vérifié'}',
                  ),
                  isThreeLine: true,
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.go('/settings/contacts/${contact.id}'),
                ),
            ],
          );
        },
      ),
    );
  }
}
