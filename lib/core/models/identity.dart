/// Identité locale de l'appareil (pas de compte serveur).
///
/// Extension : générer une paire de clés au premier lancement, la persister
/// dans Drift / secure storage, et exposer une empreinte partageable
/// (QR / NFC / Bluetooth) pour établir la confiance hors bande.
class LocalIdentity {
  const LocalIdentity({
    required this.id,
    required this.displayName,
    required this.publicKeyFingerprint,
  });

  /// Identifiant opaque local (UUID).
  final String id;

  /// Nom affiché choisi par l'utilisateur (modifiable dans Paramètres).
  final String displayName;

  /// Empreinte courte de la clé publique (affichage / vérification).
  final String publicKeyFingerprint;
}
