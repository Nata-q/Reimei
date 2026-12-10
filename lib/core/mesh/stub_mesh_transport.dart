import 'dart:async';

import 'package:flutter/foundation.dart';

import 'mesh_transport.dart';

/// Stub mesh : simule un voisinage local sans Bluetooth réel.
///
/// Comportement :
/// - [start] publie un peer fictif `stub-peer-1` ;
/// - [send] journalise et réinjecte le paquet dans [incoming] (écho local)
///   pour permettre de tester la file hors ligne côté UI/services.
///
/// Remplacement prévu : `BleMeshTransport` (Android prioritaire) qui
/// implémente la même interface [MeshTransport].
class StubMeshTransport implements MeshTransport {
  final _incoming = StreamController<MeshPacket>.broadcast();
  final _peers = StreamController<List<String>>.broadcast();
  var _running = false;

  @override
  Stream<MeshPacket> get incoming => _incoming.stream;

  @override
  Stream<List<String>> get peers => _peers.stream;

  @override
  Future<void> start() async {
    if (_running) return;
    _running = true;
    debugPrint('[StubMesh] start — aucun radio réel');
    _peers.add(const ['stub-peer-1']);
  }

  @override
  Future<void> stop() async {
    if (!_running) return;
    _running = false;
    debugPrint('[StubMesh] stop');
    _peers.add(const []);
  }

  @override
  Future<void> send(MeshPacket packet) async {
    if (!_running) {
      throw StateError('StubMeshTransport non démarré');
    }
    if (packet.ttlHops <= 0) {
      debugPrint('[StubMesh] drop (TTL=0) ${packet.id}');
      return;
    }

    debugPrint(
      '[StubMesh] send type=${packet.type} id=${packet.id} '
      'bytes=${packet.payload.length}',
    );

    // Écho local : simule une réception pour le développement offline.
    _incoming.add(
      MeshPacket(
        id: packet.id,
        type: packet.type,
        payload: packet.payload,
        createdAt: packet.createdAt,
        ttlHops: packet.ttlHops - 1,
      ),
    );
  }

  /// À appeler si le provider est disposé.
  Future<void> dispose() async {
    await stop();
    await _incoming.close();
    await _peers.close();
  }
}
