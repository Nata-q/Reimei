import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/resource_item.dart';
import '../../core/providers.dart';

/// Ressources locales (surplus / besoin) persistées dans Drift.
class ResourcesScreen extends ConsumerStatefulWidget {
  const ResourcesScreen({super.key});

  @override
  ConsumerState<ResourcesScreen> createState() => _ResourcesScreenState();
}

class _ResourcesScreenState extends ConsumerState<ResourcesScreen> {
  ResourceKind _filter = ResourceKind.surplus;

  Future<void> _addResource() async {
    final result = await showDialog<_NewResource>(
      context: context,
      builder: (ctx) => const _AddResourceDialog(),
    );
    if (result == null) return;

    try {
      await ref.read(resourcesRepositoryProvider).add(
            kind: result.kind,
            title: result.title,
            notes: result.notes,
          );
      ref.invalidate(resourcesProvider);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ajout impossible : $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final asyncItems = ref.watch(resourcesProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Ressources')),
      floatingActionButton: FloatingActionButton(
        onPressed: _addResource,
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: SegmentedButton<ResourceKind>(
              segments: const [
                ButtonSegment(
                  value: ResourceKind.surplus,
                  label: Text('Surplus'),
                  icon: Icon(Icons.north_east),
                ),
                ButtonSegment(
                  value: ResourceKind.need,
                  label: Text('Besoins'),
                  icon: Icon(Icons.south_west),
                ),
              ],
              selected: {_filter},
              onSelectionChanged: (value) {
                setState(() => _filter = value.first);
              },
            ),
          ),
          Expanded(
            child: asyncItems.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(
                child: Text(
                  'Erreur de chargement : $error',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
              data: (all) {
                final items = all
                    .where((e) => e.kind == _filter.index)
                    .toList(growable: false);
                if (items.isEmpty) {
                  return Center(
                    child: Text(
                      'Aucune annonce',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return Card(
                      child: ListTile(
                        title: Text(item.title),
                        subtitle: item.notes == null || item.notes!.isEmpty
                            ? null
                            : Text(item.notes!),
                        trailing: Icon(
                          item.kind == ResourceKind.surplus.index
                              ? Icons.inventory_2_outlined
                              : Icons.priority_high,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _NewResource {
  const _NewResource({
    required this.title,
    required this.kind,
    this.notes,
  });

  final String title;
  final ResourceKind kind;
  final String? notes;
}

class _AddResourceDialog extends StatefulWidget {
  const _AddResourceDialog();

  @override
  State<_AddResourceDialog> createState() => _AddResourceDialogState();
}

class _AddResourceDialogState extends State<_AddResourceDialog> {
  final _titleCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  ResourceKind _kind = ResourceKind.surplus;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) return;
    final notes = _notesCtrl.text.trim();
    Navigator.of(context).pop(
      _NewResource(
        title: title,
        kind: _kind,
        notes: notes.isEmpty ? null : notes,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nouvelle ressource'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _titleCtrl,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Titre',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          SegmentedButton<ResourceKind>(
            segments: const [
              ButtonSegment(
                value: ResourceKind.surplus,
                label: Text('Surplus'),
              ),
              ButtonSegment(
                value: ResourceKind.need,
                label: Text('Besoin'),
              ),
            ],
            selected: {_kind},
            onSelectionChanged: (value) {
              setState(() => _kind = value.first);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notesCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Notes (optionnel)',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Ajouter'),
        ),
      ],
    );
  }
}
