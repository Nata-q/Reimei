import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';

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
            decoration: const InputDecoration(
              labelText: 'Nom',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (value) => Navigator.of(ctx).pop(value.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
              child: const Text('Enregistrer'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (name == null || name.isEmpty) return;
    await ref.read(identityRepositoryProvider).updateDisplayName(name);
    ref.invalidate(localIdentityProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final identityAsync = ref.watch(localIdentityProvider);
    final theme = Theme.of(context);
    final identitySubtitle = identityAsync.when(
      data: (identity) =>
          '${identity.displayName} · ${identity.id.substring(0, 8)}…',
      loading: () => 'Chargement…',
      error: (error, _) => 'Erreur : $error',
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Paramètres')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.badge_outlined),
            title: const Text('Identité locale'),
            subtitle: Text(identitySubtitle),
            onTap: () => _editDisplayName(context, ref),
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
              // Touch provider to ensure DB can open when wired to UI.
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
