/// Statut de check-in pour le cercle de confiance (MVP).
enum CheckinStatusKind {
  /// « OK »
  ok,

  /// « Besoin d'aide »
  needHelp,

  /// « Urgence »
  emergency,
}

extension CheckinStatusKindLabel on CheckinStatusKind {
  String get labelFr => switch (this) {
        CheckinStatusKind.ok => 'OK',
        CheckinStatusKind.needHelp => "Besoin d'aide",
        CheckinStatusKind.emergency => 'Urgence',
      };

  String get shortFr => labelFr;
}

CheckinStatusKind checkinStatusFromIndex(int index) {
  if (index < 0 || index >= CheckinStatusKind.values.length) {
    return CheckinStatusKind.ok;
  }
  return CheckinStatusKind.values[index];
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
