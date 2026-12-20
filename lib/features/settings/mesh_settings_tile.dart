import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/mesh/ble_mesh_transport.dart';
import '../../core/mesh/mesh_transport.dart';
import '../../core/providers.dart';

class MeshSettingsTile extends ConsumerStatefulWidget {
  const MeshSettingsTile({super.key});
  @override
  ConsumerState<MeshSettingsTile> createState() => _MeshSettingsTileState();
}

class _MeshSettingsTileState extends ConsumerState<MeshSettingsTile> {
  bool _busy = false;

  Future<void> _activate(BleMeshTransport mesh) async {
    if (_busy) return;
    final state =
        ref.read(bleRadioStatusProvider).asData?.value.state ??
        mesh.status.state;
    if (state == BleRadioState.scanning) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Recherche déjà lancée. Aucun autre téléphone trouvé pour l’instant.',
          ),
        ),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await mesh.requestPermissions();
      if (!mounted) return;
      await ref.read(outboxWorkerProvider).flush();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is MeshPermissionDenied
                ? 'Permission Bluetooth refusée.'
                : 'Bluetooth indisponible. Vérifie les réglages Android.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mesh = ref.watch(meshTransportProvider);
    final status =
        ref.watch(bleRadioStatusProvider).asData?.value ??
        const BleRadioStatus(BleRadioState.stopped);
    final unknown = ref.watch(unknownMeshKeysProvider);
    final label = switch (status.state) {
      BleRadioState.stopped => 'Arrêté',
      BleRadioState.permissionDenied => 'Permission refusée',
      BleRadioState.scanning => 'Recherche en cours',
      BleRadioState.connected => '${status.peerCount} pair(s) connecté(s)',
      BleRadioState.error => 'Bluetooth indisponible',
    };
    return ListTile(
      leading: const Icon(Icons.bluetooth),
      title: const Text('Transport mesh'),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label),
          if (status.message != null) Text(status.message!),
          if (mesh is! BleMeshTransport)
            const Text('Transport simulé sur cet appareil, sans radio.'),
          const Text(
            'Les deux téléphones doivent déjà avoir la clé publique de l’autre. Un saut seulement.',
          ),
          Text('Clés inconnues ignorées : $unknown (cette session)'),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _busy || mesh is! BleMeshTransport
                ? null
                : () => _activate(mesh),
            child: Text(_busy ? 'Activation…' : 'Activer le Bluetooth'),
          ),
        ],
      ),
    );
  }
}
