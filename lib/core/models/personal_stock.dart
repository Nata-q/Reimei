/// Stock personnel du foyer, distinct des surplus / besoins du voisinage.
enum PersonalStockKind { water, food, medical, other }

class PersonalStockDefinition {
  const PersonalStockDefinition({
    required this.id,
    required this.kind,
    required this.name,
    required this.unit,
    required this.iconKey,
    required this.step,
    this.dailyPerPerson,
  });

  final String id;
  final PersonalStockKind kind;
  final String name;
  final String unit;
  final String iconKey;
  final double step;

  /// Consommation fixe par personne et par jour. Null si hors autonomie.
  final double? dailyPerPerson;
}

const kWaterLitersPerPersonDay = 2.0;
const kFoodRationsPerPersonDay = 1.0;

const kPersonalStockDefinitions = <PersonalStockDefinition>[
  PersonalStockDefinition(
    id: 'stock-water',
    kind: PersonalStockKind.water,
    name: 'Eau',
    unit: 'L',
    iconKey: 'water',
    step: 1,
    dailyPerPerson: kWaterLitersPerPersonDay,
  ),
  PersonalStockDefinition(
    id: 'stock-food',
    kind: PersonalStockKind.food,
    name: 'Nourriture',
    unit: 'rations',
    iconKey: 'food',
    step: 1,
    dailyPerPerson: kFoodRationsPerPersonDay,
  ),
  PersonalStockDefinition(
    id: 'stock-medical',
    kind: PersonalStockKind.medical,
    name: 'Médical / Hygiène',
    unit: 'unités',
    iconKey: 'medical',
    step: 1,
  ),
  PersonalStockDefinition(
    id: 'stock-other',
    kind: PersonalStockKind.other,
    name: 'Autre',
    unit: 'unités',
    iconKey: 'other',
    step: 1,
  ),
];

PersonalStockDefinition personalStockDefinition(String id) {
  return kPersonalStockDefinitions.firstWhere(
    (item) => item.id == id,
    orElse: () => kPersonalStockDefinitions.last,
  );
}

/// Jours couverts par une quantité, pour un foyer donné.
double? estimatedDays({
  required double quantity,
  required int people,
  required double? dailyPerPerson,
}) {
  if (dailyPerPerson == null || dailyPerPerson <= 0) return null;
  final household = people < 1 ? 1 : people;
  final dailyNeed = household * dailyPerPerson;
  if (quantity <= 0) return 0;
  return quantity / dailyNeed;
}

String formatDays(double? days) {
  if (days == null) return 'Hors calcul d’autonomie';
  if (days <= 0) return '≈ 0 jour';
  if (days < 1) return '≈ moins d’1 jour';
  final whole = days.floor();
  return whole == 1 ? '≈ 1 jour' : '≈ $whole jours';
}

class AutonomyEstimate {
  const AutonomyEstimate({
    required this.days,
    required this.limitingName,
  });

  final double days;
  final String? limitingName;
}

/// Autonomie = la plus petite durée parmi l’eau et la nourriture.
AutonomyEstimate estimateAutonomy({
  required int people,
  required Map<String, double> quantities,
}) {
  double? limitingDays;
  String? limitingName;

  for (final definition in kPersonalStockDefinitions) {
    final days = estimatedDays(
      quantity: quantities[definition.id] ?? 0,
      people: people,
      dailyPerPerson: definition.dailyPerPerson,
    );
    if (days == null) continue;
    if (limitingDays == null || days < limitingDays) {
      limitingDays = days;
      limitingName = definition.name;
    }
  }

  return AutonomyEstimate(
    days: limitingDays ?? 0,
    limitingName: limitingName,
  );
}

String formatUnit(String unit, double quantity) {
  if (unit == 'rations') return quantity == 1 ? 'ration' : 'rations';
  if (unit == 'unités') return quantity == 1 ? 'unité' : 'unités';
  return unit;
}

String formatQuantity(double quantity) {
  if (quantity == quantity.roundToDouble()) {
    return quantity.toInt().toString();
  }
  return quantity.toStringAsFixed(1);
}
