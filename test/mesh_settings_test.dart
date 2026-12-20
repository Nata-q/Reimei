import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reimei/core/mesh/ble_mesh_transport.dart';
import 'package:reimei/core/mesh/outbox_worker.dart';
import 'package:reimei/core/providers.dart';
import 'package:reimei/features/settings/mesh_settings_tile.dart';

class _Worker implements OutboxWorker {
  int flushes = 0;
  @override
  Future<void> flush() async => flushes++;
  @override
  Future<void> retry(String id) async {}
}

void main() {
  testWidgets('transport simulé : activation Bluetooth réellement désactivée', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: Scaffold(body: MeshSettingsTile())),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Transport simulé sur cet appareil, sans radio.'),
      findsOneWidget,
    );
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Activer le Bluetooth'),
    );
    expect(button.onPressed, null);
  });

  for (final (state, label) in [
    (BleRadioState.stopped, 'Arrêté'),
    (BleRadioState.permissionDenied, 'Permission refusée'),
    (BleRadioState.scanning, 'Recherche en cours'),
    (BleRadioState.connected, '2 pair(s) connecté(s)'),
  ]) {
    testWidgets('Paramètres : $label, permissions uniquement après tap', (
      tester,
    ) async {
      final methods = <String>[];
      const channel = MethodChannel('app.reimei/mesh');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            methods.add(call.method);
            return call.method == 'requestPermissions' ? true : null;
          });
      final ble = BleMeshTransport(
        ownPublicKey: () async => List.filled(32, 0),
      );
      final worker = _Worker();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            meshTransportProvider.overrideWithValue(ble),
            outboxWorkerProvider.overrideWithValue(worker),
            unknownMeshKeysProvider.overrideWith((ref) => 3),
            bleRadioStatusProvider.overrideWith(
              (ref) => Stream.value(BleRadioStatus(state, peerCount: 2)),
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: MeshSettingsTile())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(label), findsOneWidget);
      expect(
        find.text('Clés inconnues ignorées : 3 (cette session)'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Les deux téléphones doivent déjà avoir la clé publique de l’autre. Un saut seulement.',
        ),
        findsOneWidget,
      );
      expect(methods, isEmpty);
      await tester.tap(find.text('Activer le Bluetooth'));
      await tester.pumpAndSettle();
      expect(methods, ['requestPermissions']);
      expect(worker.flushes, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      await ble.dispose();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });
  }
}
