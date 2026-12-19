/// Annonce locale de ressource (surplus ou besoin).
enum ResourceKind { surplus, need }

/// Catégories persistées. Les index 0–5 restent stables pour les données déjà
/// enregistrées ; œufs et viande/poissons sont ajoutés ensuite.
enum ResourceCategory {
  water,
  food,
  medicine,
  battery,
  shelter,
  other,
  eggs,
  meatFish,
}

/// Catégories principales affichées. Chaque article s'y range comme sous-catégorie.
const kPrincipalResourceCategories = <ResourceCategory>[
  ResourceCategory.water,
  ResourceCategory.food,
  ResourceCategory.eggs,
  ResourceCategory.meatFish,
  ResourceCategory.other,
];

ResourceCategory resourceCategoryFromIndex(int index) {
  if (index < 0 || index >= ResourceCategory.values.length) {
    return ResourceCategory.other;
  }
  return ResourceCategory.values[index];
}

extension ResourceCategoryLabel on ResourceCategory {
  String get labelFr => switch (this) {
        ResourceCategory.water => 'Eau',
        ResourceCategory.food => 'Épicerie',
        ResourceCategory.eggs => 'Œufs',
        ResourceCategory.meatFish => 'Viande et poissons',
        ResourceCategory.medicine => 'Médicaments',
        ResourceCategory.battery => 'Batteries / énergie',
        ResourceCategory.shelter => 'Abri',
        ResourceCategory.other => 'Autre',
      };

  /// Section principale où l'article apparaît dans la liste.
  ResourceCategory get principalGroup => switch (this) {
        ResourceCategory.water ||
        ResourceCategory.food ||
        ResourceCategory.eggs ||
        ResourceCategory.meatFish =>
          this,
        ResourceCategory.medicine ||
        ResourceCategory.battery ||
        ResourceCategory.shelter ||
        ResourceCategory.other =>
          ResourceCategory.other,
      };
}

class ResourceItem {
  const ResourceItem({
    required this.id,
    required this.kind,
    required this.category,
    required this.title,
    required this.createdAt,
    this.quantity = 1,
    this.notes,
    this.approxLocationLabel,
  });

  final String id;
  final ResourceKind kind;
  final ResourceCategory category;
  final String title;
  final int quantity;
  final String? notes;

  /// Libellé approximatif (quartier, repère) — pas de GPS précis obligatoire.
  final String? approxLocationLabel;
  final DateTime createdAt;
}
