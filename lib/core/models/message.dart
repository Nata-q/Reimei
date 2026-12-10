/// Message chiffré côté modèle domaine (hors schéma Drift).
///
/// Le payload sensible doit être chiffré avant persistance / envoi mesh.
enum MessageDeliveryState {
  /// Enregistré localement, pas encore propagé.
  pending,

  /// Remis au transport mesh (stub ou réel).
  queued,

  /// Accusé de réception hop / destinataire (à définir avec le protocole).
  delivered,

  /// Échec temporaire (réessayer hors ligne).
  failed,
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.createdAt,
    required this.ciphertext,
    this.plaintextPreview,
    this.delivery = MessageDeliveryState.pending,
  });

  final String id;
  final String conversationId;
  final String senderId;
  final DateTime createdAt;

  /// Contenu chiffré (bytes / base64 selon couche transport).
  final List<int> ciphertext;

  /// Aperçu déchiffré en mémoire uniquement (jamais écrit en clair en DB MVP).
  final String? plaintextPreview;

  final MessageDeliveryState delivery;
}
