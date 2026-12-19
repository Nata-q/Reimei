import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/resource_item.dart';
import '../../core/providers.dart';
import '../../core/storage/database.dart';
import 'resource_category_icon.dart';

/// Ressources locales (surplus / besoin) persistées dans Drift.
class ResourcesScreen extends ConsumerStatefulWidget {
  const ResourcesScreen({super.key});

  @override
  ConsumerState<ResourcesScreen> createState() => _ResourcesScreenState();
}

class _ResourcesScreenState extends ConsumerState<ResourcesScreen> {
  ResourceKind _filter = ResourceKind.surplus;

  Future<void> _adjustQuantity(Resource item, int delta) async {
    try {
      await ref.read(resourcesRepositoryProvider).adjustQuantity(item.id, delta);
      ref.invalidate(resourcesProvider);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Mise à jour impossible : $error')),
      );
    }
  }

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
            category: result.category,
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
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                  children: [
                    for (final category in kPrincipalResourceCategories)
                      _CategorySection(
                        category: category,
                        items: items
                            .where(
                              (item) =>
                                  resourceCategoryFromIndex(item.category)
                                      .principalGroup ==
                                  category,
                            )
                            .toList(growable: false),
                        onAdjust: _adjustQuantity,
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CategorySection extends StatelessWidget {
  const _CategorySection({
    required this.category,
    required this.items,
    required this.onAdjust,
  });

  final ResourceCategory category;
  final List<Resource> items;
  final Future<void> Function(Resource item, int delta) onAdjust;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                ResourceCategoryIcon(category: category, size: 32),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    category.labelFr,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '${items.length}',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 38, bottom: 4),
              child: Text(
                'Aucun article',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            ...items.map((item) {
              final notes = item.notes;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.fromLTRB(16, 2, 4, 2),
                    leading: ResourceCategoryIcon(
                      category: resourceCategoryFromIndex(item.category),
                      size: 22,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    title: Text(item.title),
                    subtitle: notes == null || notes.isEmpty ? null : Text(notes),
                    trailing: _QuantityStepper(
                      quantity: item.quantity,
                      onMinus: item.quantity <= 0
                          ? null
                          : () => onAdjust(item, -1),
                      onPlus: () => onAdjust(item, 1),
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _QuantityStepper extends StatelessWidget {
  const _QuantityStepper({
    required this.quantity,
    required this.onMinus,
    required this.onPlus,
  });

  final int quantity;
  final VoidCallback? onMinus;
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Diminuer',
          onPressed: onMinus,
          icon: const Icon(Icons.remove),
        ),
        SizedBox(
          width: 28,
          child: Text(
            '$quantity',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Augmenter',
          onPressed: onPlus,
          icon: const Icon(Icons.add),
        ),
      ],
    );
  }
}

class _NewResource {
  const _NewResource({
    required this.title,
    required this.kind,
    required this.category,
    this.notes,
  });

  final String title;
  final ResourceKind kind;
  final ResourceCategory category;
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
  ResourceCategory _category = ResourceCategory.water;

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
        category: _category,
        notes: notes.isEmpty ? null : notes,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nouvelle ressource'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _titleCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Article',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Catégorie',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final category in kPrincipalResourceCategories)
                  ChoiceChip(
                    selected: _category == category,
                    showCheckmark: false,
                    avatar: ResourceCategoryIcon(
                      category: category,
                      size: 20,
                    ),
                    label: Text(category.labelFr),
                    onSelected: (_) {
                      setState(() => _category = category);
                    },
                  ),
              ],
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
