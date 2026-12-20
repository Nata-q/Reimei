import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/personal_stock.dart';
import '../../core/providers.dart';
import '../resources/resource_category_icon.dart';

/// Stock personnel : quantités du foyer et autonomie estimée.
class PersonalStockScreen extends ConsumerWidget {
  const PersonalStockScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(personalStockProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncStock = ref.watch(personalStockProvider);
    final theme = Theme.of(context);
    final from = GoRouterState.of(context).uri.queryParameters['from'];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mon stock'),
        leading: IconButton(
          tooltip: 'Retour',
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (from == 'resources') {
              context.go('/resources');
            } else {
              context.go('/home');
            }
          },
        ),
      ),
      body: asyncStock.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Text(
            'Erreur de chargement : $error',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ),
        data: (stock) {
          final autonomy = estimateAutonomy(
            people: stock.peopleCount,
            quantities: stock.quantities,
          );
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                children: [
                  _AutonomyCard(estimate: autonomy),
                  const SizedBox(height: 16),
                  _HouseholdCard(
                    people: stock.peopleCount,
                    onChanged: (people) async {
                      await ref
                          .read(personalStockRepositoryProvider)
                          .setPeopleCount(people);
                      await _refresh(ref);
                    },
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Quantités',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final definition in kPersonalStockDefinitions) ...[
                    _StockRow(
                      definition: definition,
                      quantity: stock.quantities[definition.id] ?? 0,
                      people: stock.peopleCount,
                      onAdjust: (delta) async {
                        await ref
                            .read(personalStockRepositoryProvider)
                            .adjustQuantity(definition.id, delta);
                        await _refresh(ref);
                      },
                      onSet: (value) async {
                        await ref
                            .read(personalStockRepositoryProvider)
                            .setQuantity(definition.id, value);
                        await _refresh(ref);
                      },
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _AutonomyCard extends StatelessWidget {
  const _AutonomyCard({required this.estimate});

  final AutonomyEstimate estimate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final daysLabel = formatDays(estimate.days).replaceFirst('≈ ', '');
    final limiting = estimate.limitingName;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF1C2028),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Autonomie estimée : $daysLabel',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            limiting == null
                ? 'Basée sur l’eau et la nourriture.'
                : 'Limitée par ${limiting.toLowerCase()}. Eau : 2 L et nourriture : 1 ration, par personne et par jour.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: const Color(0xFFC5CAD3),
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _HouseholdCard extends StatelessWidget {
  const _HouseholdCard({required this.people, required this.onChanged});

  final int people;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      decoration: BoxDecoration(
        color: const Color(0xFF1C2028),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Personnes dans le foyer',
              style: theme.textTheme.titleSmall,
            ),
          ),
          IconButton(
            tooltip: 'Moins de personnes',
            onPressed: people <= 1 ? null : () => onChanged(people - 1),
            icon: const Icon(Icons.remove),
          ),
          Text(
            '$people',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          IconButton(
            tooltip: 'Plus de personnes',
            onPressed: () => onChanged(people + 1),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
    );
  }
}

class _StockRow extends StatelessWidget {
  const _StockRow({
    required this.definition,
    required this.quantity,
    required this.people,
    required this.onAdjust,
    required this.onSet,
  });

  final PersonalStockDefinition definition;
  final double quantity;
  final int people;
  final ValueChanged<double> onAdjust;
  final ValueChanged<double> onSet;

  Future<void> _edit(BuildContext context) async {
    final controller = TextEditingController(text: formatQuantity(quantity));
    final value = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(definition.name),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Quantité (${definition.unit})',
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () {
              final parsed = double.tryParse(
                controller.text.trim().replaceAll(',', '.'),
              );
              Navigator.of(ctx).pop(parsed);
            },
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null) return;
    onSet(value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final days = estimatedDays(
      quantity: quantity,
      people: people,
      dailyPerPerson: definition.dailyPerPerson,
    );

    return Material(
      color: const Color(0xFF1C2028),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: () => _edit(context),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          child: Row(
            children: [
              ResourceCategoryIcon(iconKey: definition.iconKey, size: 26),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      definition.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${formatQuantity(quantity)} ${formatUnit(definition.unit, quantity)} · ${formatDays(days)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: const Color(0xFFC5CAD3),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Diminuer',
                onPressed: quantity <= 0
                    ? null
                    : () => onAdjust(-definition.step),
                icon: const Icon(Icons.remove),
              ),
              IconButton(
                tooltip: 'Augmenter',
                onPressed: () => onAdjust(definition.step),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
