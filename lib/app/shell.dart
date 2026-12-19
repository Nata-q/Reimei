import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

/// Coque principale : barre de navigation basse + contenu des branches.
///
/// Les routes enfants sont fournies par [StatefulNavigationShell] (go_router).
class AppShell extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: _onTap,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: [
          for (final d in _destinations)
            NavigationDestination(
              icon: Icon(d.icon),
              selectedIcon: Icon(d.selected),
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
