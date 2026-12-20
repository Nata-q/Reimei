import 'dart:async';

import 'package:flutter/services.dart';

import 'ble_codec.dart';
import 'mesh_transport.dart';

enum BleRadioState { stopped, permissionDenied, scanning, connected, error }

class BleRadioStatus {
  const BleRadioStatus(this.state, {this.peerCount = 0, this.message});
  final BleRadioState state;
  final int peerCount;
  final String? message;
}

/// Android natif seulement. Le framing ne modifie jamais le blob de l'outbox.
class BleMeshTransport implements MeshTransport {
  BleMeshTransport({
    required this.ownPublicKey,
    this.channel = const MethodChannel('app.reimei/mesh'),
    Stream<dynamic>? events,
  }) : _events =
           events ??
           const EventChannel('app.reimei/mesh/events')
               .receiveBroadcastStream();

  final Future<List<int>> Function() ownPublicKey;
  final MethodChannel channel;
  final Stream<dynamic> _events;
  final _codec = BleEnvelopeCodec();
  final _assembler = BleFrameAssembler();
  final _incoming = StreamController<MeshPacket>.broadcast();
  final _peers = StreamController<List<String>>.broadcast();
  final _statuses = StreamController<BleRadioStatus>.broadcast();
  StreamSubscription<dynamic>? _subscription;
  List<String> _connected = const [];
  List<int>? _publicKey;
  Future<void>? _starting;
  bool _started = false;
  BleRadioStatus _status = const BleRadioStatus(BleRadioState.stopped);

  BleRadioStatus get status => _status;
  Stream<BleRadioStatus> get statuses => _statuses.stream;
  @override
  Stream<MeshPacket> get incoming => _incoming.stream;
  @override
  Stream<List<String>> get peers => _peers.stream;

  void _update(BleRadioStatus status) {
    _status = status;
    _statuses.add(status);
  }

  void _event(dynamic event) {
    if (event is! Map) return;
    if (event['event'] == 'state') {
      final peers = event['peers'];
      _connected = peers is List
          ? peers.whereType<String>().toSet().toList()
          : [];
      final state = switch (event['state']) {
        'permissionDenied' => BleRadioState.permissionDenied,
        'scanning' => BleRadioState.scanning,
        'connected' => BleRadioState.connected,
        'error' => BleRadioState.error,
        _ => BleRadioState.stopped,
      };
      if (state == BleRadioState.stopped ||
          state == BleRadioState.permissionDenied ||
          state == BleRadioState.error) {
        _started = false;
        _assembler.clear();
      }
      _peers.add(List.unmodifiable(_connected));
      _update(
        BleRadioStatus(
          state,
          peerCount: _connected.length,
          message: event['message'] is String
              ? event['message'] as String
              : null,
        ),
      );
    } else if (event['event'] == 'fragment') {
      final bytes = event['bytes'];
      final peerId = event['peerId'];
      if (bytes is! Uint8List || peerId is! String) return;
      final complete = _assembler.add(peerId, bytes);
      if (complete == null) return;
      final envelope = _codec.decode(complete);
      if (envelope == null) return;
      _incoming.add(
        MeshPacket(
          id: envelope.id,
          type: 'message',
          payload: envelope.ciphertext,
          senderPublicKey: envelope.publicKey,
          createdAt: DateTime.now(),
          ttlHops: 0, // Reçu : ne jamais remettre dans l'outbox.
        ),
      );
    }
  }

  Never _platformError(PlatformException error) {
    if (error.code == 'no_peer') throw const MeshNoPeer();
    if (error.code == 'permission_denied') {
      _started = false;
      _update(const BleRadioStatus(BleRadioState.permissionDenied));
      throw const MeshPermissionDenied();
    }
    _started = false;
    if (_status.state != BleRadioState.error) {
      _update(
        const BleRadioStatus(
          BleRadioState.error,
          message: 'Vérifie la radio et les réglages Android.',
        ),
      );
    }
    // Ne pas exposer de détails arbitraires de l'exception native.
    throw StateError(
      'Bluetooth indisponible. Vérifie la radio et les permissions.',
    );
  }

  @override
  Future<void> start() =>
      _starting ??= _start().whenComplete(() => _starting = null);

  Future<void> _start() async {
    _subscription ??= _events.listen(
      _event,
      onError: (Object _) {
        _started = false;
        _update(
          const BleRadioStatus(
            BleRadioState.error,
            message: 'Bluetooth indisponible.',
          ),
        );
      },
    );
    try {
      _publicKey ??= await ownPublicKey();
      await channel.invokeMethod<void>('start', {
        'serviceUuid': reimeiBleServiceUuid,
        'characteristicUuid': reimeiBleCharacteristicUuid,
      });
      _started = true;
    } on PlatformException catch (error) {
      _platformError(error);
    }
  }

  /// Appelé uniquement par le bouton de Paramètres, jamais par start().
  Future<void> requestPermissions() async {
    try {
      final granted = await channel.invokeMethod<bool>('requestPermissions');
      if (granted != true) {
        _update(const BleRadioStatus(BleRadioState.permissionDenied));
        throw const MeshPermissionDenied();
      }
    } on PlatformException catch (error) {
      _platformError(error);
    }
  }

  @override
  Future<void> send(MeshPacket packet) async {
    if (!_started) throw StateError('Bluetooth arrêté.');
    if (_connected.isEmpty) throw const MeshNoPeer();
    if (packet.type != 'message' || packet.senderPublicKey != null) {
      throw StateError('Seuls les messages locaux peuvent être transmis.');
    }
    final envelope = _codec.encode(
      BleEnvelope(
        id: packet.id,
        publicKey: _publicKey!,
        ciphertext: packet.payload,
      ),
    );
    try {
      await channel.invokeMethod<void>('send', {'bytes': envelope});
    } on PlatformException catch (error) {
      _platformError(error);
    }
  }

  @override
  Future<void> stop() async {
    try {
      await channel.invokeMethod<void>('stop');
    } finally {
      _started = false;
      _connected = [];
      _assembler.clear();
      _peers.add(const []);
      _update(const BleRadioStatus(BleRadioState.stopped));
    }
  }

  Future<void> dispose() async {
    try {
      await stop();
    } catch (_) {
      // Détachement moteur : ne pas masquer la fermeture des streams Dart.
    }
    await _subscription?.cancel();
    await _incoming.close();
    await _peers.close();
    await _statuses.close();
  }
}
