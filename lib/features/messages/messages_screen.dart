import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/mesh/mesh_transport.dart';
import '../../core/providers.dart';

/// Messagerie E2E — écran placeholder + actions stub.
///
/// Prêt : navigation, structure, accroches services.
/// Stub : pas encore de conversations Drift / envoi réel chiffré.
class MessagesScreen extends ConsumerWidget {
  const MessagesScreen({super.key});

  Future<void> _demoSend(WidgetRef ref, BuildContext context) async {
    final mesh = ref.read(meshTransportProvider);
    await mesh.start();
    await mesh.send(
      MeshPacket(
        id: 'demo-${DateTime.now().millisecondsSinceEpoch}',
        type: 'message',
        payload: const [1, 2, 3],
        createdAt: DateTime.now(),
      ),
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Paquet mesh envoyé via stub (écho local).'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Référence volontaire pour documenter le point d'extension crypto.
    ref.watch(cryptoServiceProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Messages')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _demoSend(ref, context),
        icon: const Icon(Icons.send_outlined),
        label: const Text('Tester mesh stub'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 88),
        children: [
          Text(
            'Messagerie chiffrée offline-first',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            'Les messages seront chiffrés avec [CryptoService] puis '
            'persistés (ciphertext) dans Drift et propagés via [MeshTransport].',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 24),
          const _EmptyHint(
            icon: Icons.forum_outlined,
            title: 'Aucune conversation',
            detail:
                'Placeholder MVP — brancher la table Conversations / Messages.',
          ),
        ],
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(icon, size: 40, color: theme.colorScheme.primary),
            const SizedBox(height: 12),
            Text(title, style: theme.textTheme.titleSmall),
            const SizedBox(height: 6),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
