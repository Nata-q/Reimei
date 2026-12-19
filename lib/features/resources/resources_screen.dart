import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/resource_item.dart';
import '../../core/providers.dart';
import '../../core/storage/database.dart';
import 'resource_category_icon.dart';

/// Inventaire local : surplus et besoins, persistés dans Drift.
class ResourcesScreen extends ConsumerStatefulWidget {
  const ResourcesScreen({super.key});

  @override
  ConsumerState<ResourcesScreen> createState() => _ResourcesScreenState();
}

class _ResourcesScreenState extends ConsumerState<ResourcesScreen> {
  ResourceKind _filter = ResourceKind.surplus;

  void _refresh() {
    ref.invalidate(resourcesProvider);
    ref.invalidate(resourceCategoriesProvider);
  }

  Future<void> _run(Future<void> Function() action, String failure) async {
    try {
      await action();
      _refresh();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$failure : $error')),
      );
    }
  }

  Future<void> _adjustQuantity(Resource item, int delta) {
    return _run(
      () => ref.read(resourcesRepositoryProvider).adjustQuantity(item.id, delta),
      'Mise à jour impossible',
    );
  }

  Future<void> _delete(Resource item) async {
    await _run(
      () => ref.read(resourcesRepositoryProvider).delete(item.id),
      'Suppression impossible',
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('« ${item.title} » supprimé')),
    );
  }

  Future<void> _setStatus(Resource item, ResourceStatus status) {
    return _run(
      () => ref.read(resourcesRepositoryProvider).setStatus(item.id, status),
      'Mise à jour impossible',
    );
  }

  Future<void> _createCategory() async {
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => const _NameDialog(
        title: 'Nouvelle catégorie',
        label: 'Nom de la catégorie',
      ),
    );
    if (name == null) return;
    await _run(
      () => ref.read(resourcesRepositoryProvider).createCategory(name),
      'Création impossible',
    );
  }

  Future<void> _addResource() async {
    final categories = await ref.read(resourceCategoriesProvider.future);
    if (!mounted) return;
    final result = await showDialog<_NewResource>(
      context: context,
      builder: (ctx) => _AddResourceDialog(categories: categories),
    );
    if (result == null) return;

    await _run(() async {
      final repo = ref.read(resourcesRepositoryProvider);
      var categoryId = result.categoryId;
      final newName = result.newCategoryName;
      if (newName != null && newName.isNotEmpty) {
        final created = await repo.createCategory(newName);
        categoryId = created.id;
      }
      await repo.add(
        kind: result.kind,
        title: result.title,
        categoryId: categoryId,
        notes: result.notes,
        approxLocationLabel: result.location,
      );
    }, 'Ajout impossible');
  }

  @override
  Widget build(BuildContext context) {
    final asyncItems = ref.watch(resourcesProvider);
    final asyncCategories = ref.watch(resourceCategoriesProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ressources'),
        actions: [
          IconButton(
            tooltip: 'Mon stock',
            onPressed: () => context.go('/home/stock?from=resources'),
            icon: const Icon(Icons.kitchen_outlined),
          ),
          IconButton(
            tooltip: 'Nouvelle catégorie',
            onPressed: _createCategory,
            icon: const Icon(Icons.create_new_folder_outlined),
          ),
        ],
      ),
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
                final categories = asyncCategories.maybeWhen(
                  data: (value) => value,
                  orElse: () => const <StoredResourceCategory>[],
                );
                final surplusCount =
                    all.where((e) => e.kind == ResourceKind.surplus.index).length;
                final needCount =
                    all.where((e) => e.kind == ResourceKind.need.index).length;
                final filtered = all
                    .where((e) => e.kind == _filter.index)
                    .toList(growable: false);

                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
                  children: [
                    Text(
                      _summaryLabel(surplusCount, needCount),
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: theme.colorScheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (filtered.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 24),
                        child: Text(
                          _filter == ResourceKind.surplus
                              ? 'Aucun surplus'
                              : 'Aucun besoin',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    else
                      ..._sections(categories, filtered),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _sections(
    List<StoredResourceCategory> categories,
    List<Resource> items,
  ) {
    final byId = {for (final category in categories) category.id: category};
    final grouped = <String, List<Resource>>{};
    for (final item in items) {
      grouped.putIfAbsent(item.categoryId, () => []).add(item);
    }
    for (final list in grouped.values) {
      list.sort((a, b) {
        final aDate = a.updatedAt ?? a.createdAt;
        final bDate = b.updatedAt ?? b.createdAt;
        return bDate.compareTo(aDate);
      });
    }

    final orderedIds = <String>[
      ...categories.map((c) => c.id).where(grouped.containsKey),
      ...grouped.keys.where((id) => !byId.containsKey(id)),
    ];

    return [
      for (final id in orderedIds)
        _CategorySection(
          name: byId[id]?.name ?? 'Autre',
          iconKey: byId[id]?.iconKey ?? 'other',
          items: grouped[id]!,
          onAdjust: _adjustQuantity,
          onDelete: _delete,
          onStatus: _setStatus,
        ),
    ];
  }

  String _summaryLabel(int surplus, int needs) {
    final needLabel = needs == 1 ? '1 besoin' : '$needs besoins';
    return '$surplus surplus · $needLabel';
  }
}

class _CategorySection extends StatelessWidget {
  const _CategorySection({
    required this.name,
    required this.iconKey,
    required this.items,
    required this.onAdjust,
    required this.onDelete,
    required this.onStatus,
  });

  final String name;
  final String iconKey;
  final List<Resource> items;
  final Future<void> Function(Resource item, int delta) onAdjust;
  final Future<void> Function(Resource item) onDelete;
  final Future<void> Function(Resource item, ResourceStatus status) onStatus;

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
                ResourceCategoryIcon(iconKey: iconKey, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    name,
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
          ...items.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Dismissible(
                key: ValueKey(item.id),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 16),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.error.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.delete_outline, color: theme.colorScheme.error),
                ),
                onDismissed: (_) => onDelete(item),
                child: _ResourceTile(
                  item: item,
                  onAdjust: onAdjust,
                  onDelete: onDelete,
                  onStatus: onStatus,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ResourceTile extends StatelessWidget {
  const _ResourceTile({
    required this.item,
    required this.onAdjust,
    required this.onDelete,
    required this.onStatus,
  });

  final Resource item;
  final Future<void> Function(Resource item, int delta) onAdjust;
  final Future<void> Function(Resource item) onDelete;
  final Future<void> Function(Resource item, ResourceStatus status) onStatus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final kind = item.kind == ResourceKind.need.index
        ? ResourceKind.need
        : ResourceKind.surplus;
    final status = resourceStatusFromIndex(item.status);
    final details = <String>[
      if (item.notes != null && item.notes!.trim().isNotEmpty) item.notes!.trim(),
      if (item.approxLocationLabel != null &&
          item.approxLocationLabel!.trim().isNotEmpty)
        item.approxLocationLabel!.trim(),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                _QuantityStepper(
                  quantity: item.quantity,
                  onMinus:
                      item.quantity <= 0 ? null : () => onAdjust(item, -1),
                  onPlus: () => onAdjust(item, 1),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Actions',
                  onSelected: (value) {
                    switch (value) {
                      case 'share':
                        onStatus(
                          item,
                          status == ResourceStatus.shared
                              ? ResourceStatus.active
                              : ResourceStatus.shared,
                        );
                      case 'resolve':
                        onStatus(item, ResourceStatus.resolved);
                      case 'delete':
                        onDelete(item);
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'share',
                      child: Text(
                        status == ResourceStatus.shared
                            ? 'Retirer le partage'
                            : 'Marquer partagée',
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'resolve',
                      child: Text('Marquer résolue'),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Supprimer'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                _Badge(
                  label: kind == ResourceKind.surplus ? 'Surplus' : 'Besoin',
                  color: kind == ResourceKind.surplus
                      ? theme.colorScheme.primary
                      : const Color(0xFFE0A15A),
                ),
                if (status == ResourceStatus.shared)
                  _Badge(
                    label: 'Partagée',
                    color: theme.colorScheme.secondary,
                  ),
              ],
            ),
            if (details.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                details.join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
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
          visualDensity: VisualDensity.compact,
          onPressed: onMinus,
          icon: const Icon(Icons.remove),
        ),
        SizedBox(
          width: 24,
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
          visualDensity: VisualDensity.compact,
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
    required this.categoryId,
    this.newCategoryName,
    this.notes,
    this.location,
  });

  final String title;
  final ResourceKind kind;
  final String categoryId;
  final String? newCategoryName;
  final String? notes;
  final String? location;
}

class _AddResourceDialog extends StatefulWidget {
  const _AddResourceDialog({required this.categories});

  final List<StoredResourceCategory> categories;

  @override
  State<_AddResourceDialog> createState() => _AddResourceDialogState();
}

class _AddResourceDialogState extends State<_AddResourceDialog> {
  final _titleCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _newCategoryCtrl = TextEditingController();
  ResourceKind _kind = ResourceKind.surplus;
  late String _categoryId;
  bool _creatingCategory = false;

  @override
  void initState() {
    super.initState();
    _categoryId = widget.categories.isEmpty
        ? 'fixed-water'
        : widget.categories.first.id;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    _locationCtrl.dispose();
    _newCategoryCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) return;
    final newName = _newCategoryCtrl.text.trim();
    if (_creatingCategory && newName.isEmpty) return;
    final notes = _notesCtrl.text.trim();
    final location = _locationCtrl.text.trim();
    Navigator.of(context).pop(
      _NewResource(
        title: title,
        kind: _kind,
        categoryId: _categoryId,
        newCategoryName: _creatingCategory ? newName : null,
        notes: notes.isEmpty ? null : notes,
        location: location.isEmpty ? null : location,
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
                for (final category in widget.categories)
                  ChoiceChip(
                    selected: !_creatingCategory && _categoryId == category.id,
                    showCheckmark: false,
                    avatar: ResourceCategoryIcon(
                      iconKey: category.iconKey,
                      size: 18,
                    ),
                    label: Text(
                      category.name,
                      overflow: TextOverflow.visible,
                    ),
                    onSelected: (_) {
                      setState(() {
                        _creatingCategory = false;
                        _categoryId = category.id;
                      });
                    },
                  ),
                ChoiceChip(
                  selected: _creatingCategory,
                  showCheckmark: false,
                  avatar: const Icon(Icons.add, size: 18),
                  label: const Text('Nouvelle'),
                  onSelected: (_) {
                    setState(() => _creatingCategory = true);
                  },
                ),
              ],
            ),
            if (_creatingCategory) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _newCategoryCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nom de la nouvelle catégorie',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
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
            const SizedBox(height: 12),
            TextField(
              controller: _locationCtrl,
              decoration: const InputDecoration(
                labelText: 'Lieu approximatif (optionnel)',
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

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.label});

  final String title;
  final String label;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        decoration: InputDecoration(
          labelText: widget.label,
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (value) {
          final name = value.trim();
          if (name.isEmpty) return;
          Navigator.of(context).pop(name);
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () {
            final name = _ctrl.text.trim();
            if (name.isEmpty) return;
            Navigator.of(context).pop(name);
          },
          child: const Text('Créer'),
        ),
      ],
    );
  }
}
