/// Annonce locale de ressource (surplus ou besoin).
enum ResourceKind { surplus, need }

/// État d'une ressource. Les résolues sont masquées de la liste active.
enum ResourceStatus { active, shared, resolved }

/// Catégories fixes, au plus 5. Les catégories personnalisées vivent dans Drift.
class FixedResourceCategory {
  const FixedResourceCategory({
    required this.id,
    required this.name,
    required this.iconKey,
    required this.sortOrder,
  });

  final String id;
  final String name;
  final String iconKey;
  final int sortOrder;
}

const kFixedResourceCategories = <FixedResourceCategory>[
  FixedResourceCategory(
    id: 'fixed-water',
    name: 'Eau',
    iconKey: 'water',
    sortOrder: 0,
  ),
  FixedResourceCategory(
    id: 'fixed-food',
    name: 'Nourriture',
    iconKey: 'food',
    sortOrder: 1,
  ),
  FixedResourceCategory(
    id: 'fixed-medical',
    name: 'Médical / Hygiène',
    iconKey: 'medical',
    sortOrder: 2,
  ),
  FixedResourceCategory(
    id: 'fixed-energy',
    name: 'Énergie / Outils',
    iconKey: 'energy',
    sortOrder: 3,
  ),
  FixedResourceCategory(
    id: 'fixed-other',
    name: 'Autre',
    iconKey: 'other',
    sortOrder: 4,
  ),
];

/// Ancien index de catégorie (schéma v1/v2) vers l'identifiant fixe actuel.
String fixedCategoryIdFromLegacyIndex(int index) {
  return switch (index) {
    0 => 'fixed-water',
    1 || 6 || 7 => 'fixed-food',
    2 => 'fixed-medical',
    3 => 'fixed-energy',
    _ => 'fixed-other',
  };
}

ResourceStatus resourceStatusFromIndex(int index) {
  if (index < 0 || index >= ResourceStatus.values.length) {
    return ResourceStatus.active;
  }
  return ResourceStatus.values[index];
}

class ResourceItem {
  const ResourceItem({
    required this.id,
    required this.kind,
    required this.categoryId,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    this.quantity = 1,
    this.status = ResourceStatus.active,
    this.notes,
    this.approxLocationLabel,
  });

  final String id;
  final ResourceKind kind;
  final String categoryId;
  final String title;
  final int quantity;
  final ResourceStatus status;
  final String? notes;

  /// Libellé approximatif (quartier, repère) — pas de GPS précis obligatoire.
  final String? approxLocationLabel;
  final DateTime createdAt;
  final DateTime updatedAt;
}
