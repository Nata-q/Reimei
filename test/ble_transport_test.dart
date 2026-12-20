import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reimei/core/mesh/ble_codec.dart';
import 'package:reimei/core/mesh/ble_mesh_transport.dart';
import 'package:reimei/core/mesh/mesh_transport.dart';
import 'package:reimei/core/mesh/stub_mesh_transport.dart';
import 'package:reimei/core/providers.dart';

import 'ble_codec_test.dart' show bleTestId, testFrames;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('app.reimei/mesh');
  late StreamController<dynamic> events;
  late BleMeshTransport ble;
  late List<MethodCall> calls;
  final key = List<int>.generate(32, (i) => i);

  setUp(() {
    events = StreamController<dynamic>.broadcast();
    calls = [];
    ble = BleMeshTransport(
      ownPublicKey: () async => key,
      channel: channel,
      events: events.stream,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return call.method == 'requestPermissions' ? true : null;
        });
  });
  tearDown(() async {
    await ble.dispose();
    await events.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  MeshPacket packet() => MeshPacket(
    id: bleTestId,
    type: 'message',
    payload: List.filled(128, 7),
    createdAt: DateTime.now(),
  );
  Future<void> connect() async {
    events.add({
      'event': 'state',
      'state': 'connected',
      'peers': ['pair'],
    });
    await pumpEventQueue();
  }

  test('tests hôte : provider reste StubMeshTransport', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(meshTransportProvider), isA<StubMeshTransport>());
  });

  test(
    'start ne demande aucune permission ; aucun pair => MeshNoPeer',
    () async {
      await ble.start();
      expect(calls.map((c) => c.method), ['start']);
      expect(calls.single.arguments['serviceUuid'], reimeiBleServiceUuid);
      await expectLater(ble.send(packet()), throwsA(isA<MeshNoPeer>()));
      expect(calls.map((c) => c.method), ['start']);
    },
  );

  test(
    'permission refusée au start : exception typée, aucun dialogue',
    () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            if (call.method == 'start') {
              throw PlatformException(code: 'permission_denied');
            }
            return null;
          });
      await expectLater(ble.start(), throwsA(isA<MeshPermissionDenied>()));
      expect(ble.status.state, BleRadioState.permissionDenied);
      expect(calls.map((c) => c.method), ['start']);
    },
  );

  test('seul requestPermissions explicite appelle la demande native', () async {
    await ble.requestPermissions();
    expect(calls.map((c) => c.method), ['requestPermissions']);
  });

  test(
    'send attend le résultat GATT et ne modifie pas le ciphertext',
    () async {
      await ble.start();
      await connect();
      final gate = Completer<void>();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            if (call.method == 'send') await gate.future;
            return null;
          });
      var completed = false;
      final sending = ble.send(packet()).then((_) => completed = true);
      await pumpEventQueue();
      expect(completed, false);
      final sent = calls.last.arguments['bytes'] as Uint8List;
      final decoded = BleEnvelopeCodec().decode(sent)!;
      expect(decoded.id, bleTestId);
      expect(decoded.publicKey, key);
      expect(decoded.ciphertext, packet().payload);
      gate.complete();
      await sending;
      expect(completed, true);
    },
  );

  test(
    'déconnexion native : no_peer typé ; vraie erreur radio distincte',
    () async {
      await ble.start();
      await connect();
      var code = 'no_peer';
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'send') throw PlatformException(code: code);
            return null;
          });
      await expectLater(ble.send(packet()), throwsA(isA<MeshNoPeer>()));
      code = 'radio_error';
      await expectLater(ble.send(packet()), throwsA(isA<StateError>()));
    },
  );

  test(
    'incoming émis uniquement après réassemblage, jamais relayable',
    () async {
      final received = <MeshPacket>[];
      final subscription = ble.incoming.listen(received.add);
      addTearDown(subscription.cancel);
      await ble.start();
      final bytes = BleEnvelopeCodec().encode(
        BleEnvelope(
          id: bleTestId,
          publicKey: key,
          ciphertext: packet().payload,
        ),
      );
      final frames = testFrames(bytes, mtu: 64);
      for (final frame in frames.take(frames.length - 1)) {
        events.add({'event': 'fragment', 'peerId': 'a', 'bytes': frame});
      }
      await pumpEventQueue();
      expect(received, isEmpty);
      events.add({'event': 'fragment', 'peerId': 'a', 'bytes': frames.last});
      await pumpEventQueue();
      expect(received, hasLength(1));
      expect(received.single.id, bleTestId);
      expect(received.single.senderPublicKey, key);
      expect(received.single.payload, packet().payload);
      expect(received.single.ttlHops, 0);
      await connect();
      await expectLater(ble.send(received.single), throwsA(isA<StateError>()));
    },
  );
}
