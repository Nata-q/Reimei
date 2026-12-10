import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/resource_item.dart';

/// Ressources locales (surplus / besoin) — UI placeholder.
class ResourcesScreen extends ConsumerStatefulWidget {
  const ResourcesScreen({super.key});

  @override
  ConsumerState<ResourcesScreen> createState() => _ResourcesScreenState();
}

class _ResourcesScreenState extends ConsumerState<ResourcesScreen> {
  ResourceKind _filter = ResourceKind.surplus;

  // Données démo en mémoire — remplacer par requêtes Drift.
  static final _demo = <ResourceItem>[
    ResourceItem(
      id: 'r1',
      kind: ResourceKind.surplus,
      category: ResourceCategory.water,
      title: 'Eau potable (6 L)',
      notes: 'À récupérer près de la mairie',
      approxLocationLabel: 'Centre-ville',
      createdAt: DateTime.now().subtract(const Duration(hours: 2)),
    ),
    ResourceItem(
      id: 'r2',
      kind: ResourceKind.need,
      category: ResourceCategory.medicine,
      title: 'Antalgiques',
      approxLocationLabel: 'Quartier nord',
      createdAt: DateTime.now().subtract(const Duration(hours: 5)),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final items = _demo.where((e) => e.kind == _filter).toList();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Ressources')),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Création : brancher insert Drift + diffusion mesh stub.',
              ),
            ),
          );
        },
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
            child: items.isEmpty
                ? Center(
                    child: Text(
                      'Aucune annonce',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return Card(
                        child: ListTile(
                          title: Text(item.title),
                          subtitle: Text(
                            [
                              item.category.labelFr,
                              if (item.approxLocationLabel != null)
                                item.approxLocationLabel!,
                            ].join(' · '),
                          ),
                          trailing: Icon(
                            item.kind == ResourceKind.surplus
                                ? Icons.inventory_2_outlined
                                : Icons.priority_high,
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
