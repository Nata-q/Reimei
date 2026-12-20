import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/storage/identity_repository.dart';

/// Paramètres locaux — identité, mesh, à propos.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _editDisplayName(BuildContext context, WidgetRef ref) async {
    final identity = await ref.read(localIdentityProvider.future);
    if (!context.mounted) return;
    final controller = TextEditingController(text: identity.displayName);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Nom affiché'),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLength: IdentityRepository.maxDisplayNameLength,
            decoration: const InputDecoration(
              labelText: 'Nom',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (value) => Navigator.of(ctx).pop(value),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(controller.text),
              child: const Text('Enregistrer'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (name == null) return;

    try {
      await ref.read(identityRepositoryProvider).rename(name);
      ref.invalidate(localIdentityProvider);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nom mis à jour.')),
      );
    } on ArgumentError catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message?.toString() ?? 'Nom invalide.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final identityAsync = ref.watch(localIdentityProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Paramètres')),
      body: ListView(
        children: [
          identityAsync.when(
            loading: () => const ListTile(
              leading: Icon(Icons.badge_outlined),
              title: Text('Identité locale'),
              subtitle: Text('Préparation de l’identité…'),
            ),
            error: (error, _) => ListTile(
              leading: const Icon(Icons.badge_outlined),
              title: const Text('Identité locale'),
              subtitle: Text('Erreur : $error'),
              trailing: TextButton(
                onPressed: () => ref.invalidate(localIdentityProvider),
                child: const Text('Réessayer'),
              ),
            ),
            data: (identity) => ListTile(
              leading: const Icon(Icons.badge_outlined),
              title: const Text('Identité locale'),
              subtitle: Text(
                '${identity.displayName}\n${_groupedFingerprint(identity.publicKeyFingerprint)}',
              ),
              isThreeLine: true,
              onTap: () => _editDisplayName(context, ref),
              trailing: IconButton(
                tooltip: 'Copier ma clé publique',
                icon: const Icon(Icons.copy_outlined),
                onPressed: () async {
                  try {
                    final key = await ref.read(identityRepositoryProvider).ownPublicKeyBase64();
                    await Clipboard.setData(ClipboardData(text: key));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Clé publique copiée')),
                    );
                  } catch (_) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Impossible de copier la clé publique.')),
                    );
                  }
                },
              ),
            ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.people_outline),
            title: const Text('Contacts de confiance'),
            onTap: () => context.go('/settings/contacts'),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.bluetooth),
            title: const Text('Transport mesh'),
            subtitle: const Text('StubMeshTransport (pas de Bluetooth réel)'),
            onTap: () async {
              final mesh = ref.read(meshTransportProvider);
              await mesh.start();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Mesh stub démarré.')),
                );
              }
            },
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.storage_outlined),
            title: const Text('Stockage'),
            subtitle: const Text('Drift / SQLite local (reimei.db)'),
            onTap: () {
              ref.read(appDatabaseProvider);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Base locale prête (schéma généré Drift).'),
                ),
              );
            },
          ),
          const Divider(height: 1),
          AboutListTile(
            icon: const Icon(Icons.info_outline),
            applicationName: 'Reimei',
            applicationVersion: '0.1.0',
            applicationLegalese: 'MIT — gratuit et open source',
            aboutBoxChildren: [
              const SizedBox(height: 12),
              Text(
                'Application de crise offline-first. '
                'UI française uniquement pour le MVP.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Affichage seulement : groupes de 4. La valeur stockée reste le hex continu.
String _groupedFingerprint(String fingerprint) {
  final clean = fingerprint.replaceAll(' ', '');
  final groups = <String>[];
  for (var i = 0; i < clean.length; i += 4) {
    final end = i + 4 > clean.length ? clean.length : i + 4;
    groups.add(clean.substring(i, end));
  }
  return groups.join(' ');
}
