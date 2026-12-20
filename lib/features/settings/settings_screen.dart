import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/storage/identity_repository.dart';
import 'mesh_settings_tile.dart';

/// Paramètres locaux — identité, mesh, à propos.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _editDisplayName(BuildContext context, WidgetRef ref) async {
    try {
      final identity = await ref.read(localIdentityProvider.future);
      if (!context.mounted) return;
      final name = await showDialog<String>(
        context: context,
        builder: (_) => _DisplayNameDialog(initialName: identity.displayName),
      );
      if (name == null || !context.mounted) return;
      await ref.read(identityRepositoryProvider).rename(name);
      if (!context.mounted) return;
      ref.invalidate(localIdentityProvider);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Nom mis à jour.')));
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is ArgumentError
                ? error.message?.toString() ?? 'Nom invalide.'
                : 'Impossible de modifier le nom. Réessaie.',
          ),
        ),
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
                    final key = await ref
                        .read(identityRepositoryProvider)
                        .ownPublicKeyBase64();
                    await Clipboard.setData(ClipboardData(text: key));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Clé publique copiée')),
                    );
                  } catch (_) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Impossible de copier la clé publique.'),
                      ),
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
          const MeshSettingsTile(),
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

/// La route peut encore animer le champ après la résolution de showDialog.
/// Son contrôleur reste donc vivant jusqu'au démontage effectif du dialogue.
class _DisplayNameDialog extends StatefulWidget {
  const _DisplayNameDialog({required this.initialName});
  final String initialName;

  @override
  State<_DisplayNameDialog> createState() => _DisplayNameDialogState();
}

class _DisplayNameDialogState extends State<_DisplayNameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nom affiché'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: IdentityRepository.maxDisplayNameLength,
        decoration: const InputDecoration(
          labelText: 'Nom',
          border: OutlineInputBorder(),
        ),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Enregistrer'),
        ),
      ],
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
