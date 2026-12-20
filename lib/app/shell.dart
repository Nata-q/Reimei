import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers.dart';

/// Coque principale : barre de navigation basse + contenu des branches.
///
/// Les routes enfants sont fournies par [StatefulNavigationShell] (go_router).
class AppShell extends ConsumerWidget {
  const AppShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  static const _destinations = <_NavDest>[
    _NavDest(label: 'Accueil', icon: Icons.home_outlined, selected: Icons.home),
    _NavDest(
      label: 'Messages',
      icon: Icons.chat_bubble_outline,
      selected: Icons.chat_bubble,
    ),
    _NavDest(
      label: 'Ressources',
      icon: Icons.inventory_2_outlined,
      selected: Icons.inventory_2,
    ),
    _NavDest(
      label: 'Mon stock',
      icon: Icons.warehouse_outlined,
      selected: Icons.warehouse,
    ),
    _NavDest(
      label: 'Check-in',
      icon: Icons.favorite_border,
      selected: Icons.favorite,
    ),
    _NavDest(
      label: 'Réglages',
      icon: Icons.settings_outlined,
      selected: Icons.settings,
    ),
  ];

  void _onTap(int index) {
    navigationShell.goBranch(
      index,
      // Re-tap sur l'onglet courant : remonter à la racine de la branche.
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadMessagesCountProvider).asData?.value ?? 0;
    Widget icon(_NavDest destination, {bool selected = false}) {
      final child = Icon(selected ? destination.selected : destination.icon);
      if (destination.label != 'Messages' || unread == 0) return child;
      return Badge(label: Text('$unread'), child: child);
    }

    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: _onTap,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: [
          for (final d in _destinations)
            NavigationDestination(
              icon: icon(d),
              selectedIcon: icon(d, selected: true),
              label: d.label,
            ),
        ],
      ),
    );
  }
}

class _NavDest {
  const _NavDest({
    required this.label,
    required this.icon,
    required this.selected,
  });

  final String label;
  final IconData icon;
  final IconData selected;
}
