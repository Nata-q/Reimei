/// Origine d'un message du bandeau d'accueil.
enum TickerSource {
  /// Texte fourni par l'application (mode hors réseau, rappels).
  local,

  /// Texte reçu plus tard via le mesh.
  mesh,

  /// Texte saisi manuellement sur l'appareil.
  manual,
}

/// Message affiché dans le bandeau défilant.
class TickerMessage {
  const TickerMessage({
    required this.id,
    required this.text,
    required this.source,
  });

  final String id;
  final String text;
  final TickerSource source;
}

/// Messages locaux affichés tant qu'aucune autre source n'en fournit.
const kDefaultTickerMessages = <TickerMessage>[
  TickerMessage(
    id: 'local-offline',
    text: 'Restez informés – Mode hors réseau actif',
    source: TickerSource.local,
  ),
  TickerMessage(
    id: 'local-water',
    text: 'Vérifiez votre stock d’eau',
    source: TickerSource.local,
  ),
  TickerMessage(
    id: 'local-checkin',
    text: 'Pensez à faire un check-in si vous le pouvez',
    source: TickerSource.local,
  ),
  TickerMessage(
    id: 'local-messages',
    text: 'Les messages restent sur cet appareil tant que le mesh est indisponible',
    source: TickerSource.local,
  ),
];
