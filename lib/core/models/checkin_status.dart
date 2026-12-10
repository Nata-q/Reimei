/// Statut de check-in pour le cercle de confiance.
enum CheckinStatusKind {
  /// « Je vais bien »
  ok,

  /// « En mouvement »
  moving,

  /// « Besoin d'aide »
  needHelp,
}

extension CheckinStatusKindLabel on CheckinStatusKind {
  String get labelFr => switch (this) {
        CheckinStatusKind.ok => 'Je vais bien',
        CheckinStatusKind.moving => 'En mouvement',
        CheckinStatusKind.needHelp => "Besoin d'aide",
      };

  String get shortFr => switch (this) {
        CheckinStatusKind.ok => 'OK',
        CheckinStatusKind.moving => 'En route',
        CheckinStatusKind.needHelp => 'Aide',
      };
}

class CheckinEntry {
  const CheckinEntry({
    required this.id,
    required this.identityId,
    required this.status,
    required this.updatedAt,
    this.approxLocationLabel,
    this.note,
  });

  final String id;
  final String identityId;
  final CheckinStatusKind status;
  final DateTime updatedAt;
  final String? approxLocationLabel;
  final String? note;
}
