import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';

/// Accueil : vue d'ensemble offline + raccourcis MVP.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final identityAsync = ref.watch(localIdentityProvider);
    final theme = Theme.of(context);
    final displayName = identityAsync.maybeWhen(
      data: (identity) => identity.displayName,
      orElse: () => '…',
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reimei'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          Text(
            'Bonjour, $displayName',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Fonctionne hors réseau. Aucun compte obligatoire.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          _StatusChip(
            icon: Icons.cloud_off_outlined,
            label: 'Mode offline-first',
            color: theme.colorScheme.primary,
          ),
          const SizedBox(height: 8),
          _StatusChip(
            icon: Icons.bluetooth_searching,
            label: 'Mesh Bluetooth : stub (pas de radio réelle)',
            color: theme.colorScheme.secondary,
          ),
          const SizedBox(height: 28),
          Text(
            'Raccourcis',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          _HomeTile(
            icon: Icons.chat_bubble_outline,
            title: 'Messages',
            subtitle: 'Messagerie E2E locale',
            onTap: () => context.go('/messages'),
          ),
          _HomeTile(
            icon: Icons.inventory_2_outlined,
            title: 'Ressources',
            subtitle: 'Surplus et besoins du voisinage',
            onTap: () => context.go('/resources'),
          ),
          _HomeTile(
            icon: Icons.favorite_border,
            title: 'Check-in',
            subtitle: 'Statut pour le cercle de confiance',
            onTap: () => context.go('/checkin'),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ),
      ],
    );
  }
}

class _HomeTile extends StatelessWidget {
  const _HomeTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}
