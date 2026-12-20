import 'dart:async';

class MeshNoPeer implements Exception {
  const MeshNoPeer();
  @override
  String toString() => 'Aucun pair Bluetooth connecté.';
}

class MeshPermissionDenied implements Exception {
  const MeshPermissionDenied();
  @override
  String toString() => 'Permission Bluetooth refusée.';
}

/// Paquet générique échangé sur le mesh (indépendant du média).
class MeshPacket {
  const MeshPacket({
    required this.id,
    required this.type,
    required this.payload,
    required this.createdAt,
    this.ttlHops = 5,
    this.senderPublicKey,
  });

  final String id;

  /// Ex. `message`, `resource`, `checkin`, `presence`.
  final String type;

  /// Payload déjà chiffré / opaque pour la couche transport.
  final List<int> payload;

  final DateTime createdAt;

  /// Nombre de sauts restants (anti-boucle simple pour le stub).
  final int ttlHops;

  /// Uniquement à la réception BLE, jamais stockée dans l'outbox.
  final List<int>? senderPublicKey;
}

/// Abstraction transport mesh (Bluetooth LE, Wi‑Fi Direct, etc.).
///
/// Implémentation actuelle : [StubMeshTransport].
/// Remplacer par une implémentation BLE réelle sans changer les features.
abstract class MeshTransport {
  /// Démarre l'écoute / la publicité locale.
  Future<void> start();

  /// Arrête proprement le transport.
  Future<void> stop();

  /// Envoie (ou file) un paquet vers le voisinage.
  Future<void> send(MeshPacket packet);

  /// Flux des paquets reçus (y compris boucle locale en stub).
  Stream<MeshPacket> get incoming;

  /// Voisins connus (IDs opaques) — utile pour l'UI diagnostic.
  Stream<List<String>> get peers;
}
