/// Annonce locale de ressource (surplus ou besoin).
enum ResourceKind { surplus, need }

enum ResourceCategory {
  water,
  food,
  medicine,
  battery,
  shelter,
  other,
}

extension ResourceCategoryLabel on ResourceCategory {
  String get labelFr => switch (this) {
        ResourceCategory.water => 'Eau',
        ResourceCategory.food => 'Nourriture',
        ResourceCategory.medicine => 'Médicaments',
        ResourceCategory.battery => 'Batteries / énergie',
        ResourceCategory.shelter => 'Abri',
        ResourceCategory.other => 'Autre',
      };
}

class ResourceItem {
  const ResourceItem({
    required this.id,
    required this.kind,
    required this.category,
    required this.title,
    required this.createdAt,
    this.notes,
    this.approxLocationLabel,
  });

  final String id;
  final ResourceKind kind;
  final ResourceCategory category;
  final String title;
  final String? notes;

  /// Libellé approximatif (quartier, repère) — pas de GPS précis obligatoire.
  final String? approxLocationLabel;
  final DateTime createdAt;
}
