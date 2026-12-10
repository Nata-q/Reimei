import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';

/// Paramètres locaux — identité, mesh, à propos.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final identity = ref.watch(localIdentityProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Paramètres')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.badge_outlined),
            title: const Text('Identité locale'),
            subtitle: Text(
              '${identity.displayName} · empreinte ${identity.publicKeyFingerprint}',
            ),
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Édition identité : à brancher (clés + Drift).',
                  ),
                ),
              );
            },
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
