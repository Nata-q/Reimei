import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/mesh/ble_mesh_transport.dart';
import '../../core/models/checkin_status.dart';
import '../../core/providers.dart';
import 'emergency_sheet.dart';
import 'info_ticker.dart';

/// Accueil : identité, état local et raccourcis de crise.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final identityAsync = ref.watch(localIdentityProvider);
    final checkinAsync = ref.watch(latestCheckinProvider);
    final tickerMessages = ref.watch(tickerMessagesProvider);
    final unread = ref.watch(unreadMessagesCountProvider).asData?.value ?? 0;
    final theme = Theme.of(context);
    final displayName = identityAsync.maybeWhen(
      data: (identity) => identity.displayName,
      loading: () => 'Préparation de l’identité…',
      orElse: () => 'Identité indisponible',
    );

    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
              children: [
                const _BrandLockup(),
                const SizedBox(height: 16),
                _EmergencyButton(onPressed: () => showEmergencySheet(context)),
                const SizedBox(height: 24),
                Text(
                  'Bonjour',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: const Color(0xFFC5CAD3),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  displayName,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.6,
                    height: 1.1,
                  ),
                ),
                if (identityAsync.hasError) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => ref.invalidate(localIdentityProvider),
                      child: const Text('Réessayer'),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Text(
                  'Tes données restent sur cet appareil. Aucun compte n’est requis.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: const Color(0xFFC5CAD3),
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 24),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    const _StatusPill(
                      icon: Icons.cloud_off_outlined,
                      label: 'Mode offline-first',
                    ),
                    _StatusPill(
                      icon: Icons.bluetooth,
                      label:
                          ref.watch(meshTransportProvider) is BleMeshTransport
                          ? 'Bluetooth · un saut'
                          : 'Mesh · stub',
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                InfoTicker(messages: tickerMessages),
                const SizedBox(height: 16),
                checkinAsync.maybeWhen(
                  data: (checkin) {
                    if (checkin == null) {
                      return const _QuietNote(
                        text: 'Aucun check-in pour le moment. Tu peux en faire un quand tu veux.',
                      );
                    }
                    final status = checkinStatusFromIndex(checkin.status);
                    return _QuietNote(
                      text: 'Dernier check-in : ${status.labelFr}',
                    );
                  },
                  orElse: () => const SizedBox.shrink(),
                ),
                const SizedBox(height: 36),
                Text(
                  'Raccourcis',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 12),
                _ShortcutCard(
                  icon: Icons.chat_bubble_outline,
                  title: 'Messages',
                  subtitle: unread > 0
                      ? '$unread non ${unread == 1 ? 'lu' : 'lus'}'
                      : 'Conversations locales, même hors réseau',
                  onTap: () => context.go('/messages'),
                ),
                const SizedBox(height: 10),
                _ShortcutCard(
                  icon: Icons.inventory_2_outlined,
                  title: 'Ressources',
                  subtitle: 'Surplus et besoins du voisinage',
                  onTap: () => context.go('/resources'),
                ),
                const SizedBox(height: 10),
                _ShortcutCard(
                  icon: Icons.kitchen_outlined,
                  title: 'Mon stock',
                  subtitle: 'Autonomie du foyer, en jours',
                  onTap: () => context.go('/stock'),
                ),
                const SizedBox(height: 10),
                _ShortcutCard(
                  icon: Icons.favorite_border,
                  title: 'Check-in',
                  subtitle: 'Dire à ton cercle si tu vas bien',
                  onTap: () => context.go('/checkin'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BrandLockup extends StatelessWidget {
  const _BrandLockup();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Image.asset(
        'assets/brand/reimei_logo.png',
        height: 48,
        filterQuality: FilterQuality.medium,
        semanticLabel: 'Reimei',
      ),
    );
  }
}

class _EmergencyButton extends StatelessWidget {
  const _EmergencyButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 64,
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFFD64545),
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        onPressed: onPressed,
        icon: const Icon(Icons.warning_amber, size: 26),
        label: const Text(
          'URGENCE',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.2,
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.55,
        ),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: theme.colorScheme.outline.withValues(alpha: 0.55),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurface,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuietNote extends StatelessWidget {
  const _QuietNote({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.bodySmall?.copyWith(
        color: const Color(0xFFC5CAD3),
        height: 1.4,
      ),
    );
  }
}

class _ShortcutCard extends StatelessWidget {
  const _ShortcutCard({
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
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(20);

    return Material(
      color: const Color(0xFF1C2028),
      elevation: 0,
      shadowColor: Colors.black.withValues(alpha: 0.35),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        hoverColor: theme.colorScheme.primary.withValues(alpha: 0.06),
        splashColor: theme.colorScheme.primary.withValues(alpha: 0.10),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 14, 16),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, size: 22, color: theme.colorScheme.primary),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: const Color(0xFFC5CAD3),
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.arrow_forward,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
