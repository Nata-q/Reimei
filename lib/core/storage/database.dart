import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

import '../models/personal_stock.dart';
import '../models/resource_item.dart';

part 'database.g.dart';

/// Tables Drift — stockage local offline-first.
///
/// Principes :
/// - pas de sync serveur dans le MVP ;
/// - les colonnes sensibles (messages) stockent du ciphertext ;
/// - l'identité locale est une ligne unique (bootstrap au 1er lancement).
///
/// L'outbox conserve les paquets chiffrés jusqu'à leur remise au transport.

/// Table Drift pour l'identité locale (nom distinct du modèle domaine
/// [LocalIdentity] dans `core/models/identity.dart`).
class StoredIdentities extends Table {
  TextColumn get id => text()();
  TextColumn get displayName => text()();
  /// Empreinte publique (hex continu). La clé privée n'est jamais stockée ici.
  TextColumn get publicKeyFingerprint => text()();
  /// Clé publique X25519, encodée en base64. Vide tant que la migration n'a pas recréé l'identité.
  TextColumn get publicKey => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Conversations extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  /// Null : conversation historique contenant des messages UTF-8 non chiffrés.
  TextColumn get contactId => text().nullable()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Messages extends Table {
  TextColumn get id => text()();
  TextColumn get conversationId => text().references(Conversations, #id)();
  TextColumn get senderId => text()();
  /// Ciphertext opaque (blob).
  BlobColumn get ciphertext => blob()();
  IntColumn get deliveryState =>
      integer().withDefault(const Constant(0))();
  /// 0 = normal, 1 = urgence
  IntColumn get priority => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  /// Lecture locale uniquement : jamais envoyée au contact.
  DateTimeColumn get readAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Copie du blob chiffré existant ; aucun rechiffrement lors des reprises.
class OutboxPackets extends Table {
  TextColumn get id => text()();
  TextColumn get messageId => text().references(Messages, #id)();
  TextColumn get type => text()();
  BlobColumn get payload => blob()();
  IntColumn get ttlHops => integer().withDefault(const Constant(5))();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  /// États propres à la file : 0 pending, 1 handedOff, 2 failed.
  IntColumn get state => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Catégories de ressources, fixes et personnalisées.
class StoredResourceCategories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  /// water, food, medical, energy, other, custom
  TextColumn get iconKey => text()();
  BoolColumn get isFixed => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Resources extends Table {
  TextColumn get id => text()();
  /// 0 = surplus, 1 = besoin
  IntColumn get kind => integer()();
  /// Ancien index de catégorie, conservé pour la migration.
  IntColumn get category => integer()();
  TextColumn get categoryId =>
      text().withDefault(const Constant('fixed-other'))();
  TextColumn get title => text()();
  TextColumn get notes => text().nullable()();
  TextColumn get approxLocationLabel => text().nullable()();
  /// Quantité de l'article (surplus ou besoin).
  IntColumn get quantity => integer().withDefault(const Constant(1))();
  /// 0 = active, 1 = partagée, 2 = résolue
  IntColumn get status => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Quantités du stock personnel (eau, nourriture, médical, autre).
class PersonalStockItems extends Table {
  TextColumn get id => text()();
  RealColumn get quantity => real().withDefault(const Constant(0))();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Réglages du foyer. Une seule ligne, id = 1.
class HouseholdSettings extends Table {
  IntColumn get id => integer()();
  IntColumn get peopleCount => integer().withDefault(const Constant(1))();
  RealColumn get waterLitersPerPersonDay =>
      real().withDefault(const Constant(2))();
  RealColumn get foodRationsPerPersonDay =>
      real().withDefault(const Constant(1))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Checkins extends Table {
  TextColumn get id => text()();
  TextColumn get identityId => text()();
  /// Voir [CheckinStatusKind] index.
  IntColumn get status => integer()();
  TextColumn get approxLocationLabel => text().nullable()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class StoredContacts extends Table {
  TextColumn get id => text()();
  TextColumn get displayName => text()();
  TextColumn get publicKey => text().unique()();
  TextColumn get publicKeyFingerprint => text()();
  BoolColumn get isVerified => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(
  tables: [
    StoredIdentities,
    StoredContacts,
    Conversations,
    Messages,
    OutboxPackets,
    StoredResourceCategories,
    Resources,
    PersonalStockItems,
    HouseholdSettings,
    Checkins,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _open());

  @override
  int get schemaVersion => 10;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (migrator) async {
          await migrator.createAll();
          await seedFixedCategories();
          await seedPersonalStock();
        },
        onUpgrade: (migrator, from, to) async {
          if (from < 2) {
            await migrator.addColumn(resources, resources.quantity);
          }
          if (from < 3) {
            await migrator.createTable(storedResourceCategories);
            await migrator.addColumn(resources, resources.categoryId);
            await migrator.addColumn(resources, resources.status);
            await migrator.addColumn(resources, resources.updatedAt);
            await seedFixedCategories();
            await _migrateLegacyCategories();
          }
          if (from < 4) {
            await migrator.createTable(personalStockItems);
            await migrator.createTable(householdSettings);
            await seedPersonalStock();
          }
          if (from < 5) {
            await migrator.addColumn(messages, messages.priority);
          }
          if (from < 6) {
            await migrator.addColumn(storedIdentities, storedIdentities.publicKey);
          }
          if (from < 7) {
            await migrator.createTable(storedContacts);
          }
          if (from < 8) {
            await migrator.addColumn(conversations, conversations.contactId);
          }
          if (from < 9) {
            await migrator.createTable(outboxPackets);
          }
          if (from < 10) {
            await migrator.addColumn(messages, messages.readAt);
            // L'historique déjà présent ne devient pas soudainement non lu.
            await customStatement(
              'UPDATE messages SET read_at = created_at',
            );
          }
        },
        beforeOpen: (details) async {
          await seedFixedCategories();
          await seedPersonalStock();
        },
      );

  /// Insère les 5 catégories fixes si elles manquent.
  Future<void> seedFixedCategories() async {
    final now = DateTime.now();
    for (final category in kFixedResourceCategories) {
      await into(storedResourceCategories).insert(
        StoredResourceCategoriesCompanion.insert(
          id: category.id,
          name: category.name,
          iconKey: category.iconKey,
          isFixed: const Value(true),
          sortOrder: category.sortOrder,
          createdAt: now,
        ),
        mode: InsertMode.insertOrIgnore,
      );
    }
  }

  /// Crée le stock personnel et le foyer par défaut s'ils manquent.
  Future<void> seedPersonalStock() async {
    final now = DateTime.now();
    for (final item in kPersonalStockDefinitions) {
      await into(personalStockItems).insert(
        PersonalStockItemsCompanion.insert(
          id: item.id,
          updatedAt: now,
        ),
        mode: InsertMode.insertOrIgnore,
      );
    }
    await into(householdSettings).insert(
      HouseholdSettingsCompanion.insert(id: const Value(1)),
      mode: InsertMode.insertOrIgnore,
    );
  }

  Future<void> _migrateLegacyCategories() async {
    final rows = await select(resources).get();
    for (final row in rows) {
      await (update(resources)..where((t) => t.id.equals(row.id))).write(
        ResourcesCompanion(
          categoryId: Value(fixedCategoryIdFromLegacyIndex(row.category)),
          updatedAt: Value(row.updatedAt ?? row.createdAt),
        ),
      );
    }
  }

  /// Ouvre SQLite : fichier local (Android/desktop) ou WASM (Chrome).
  ///
  /// Web : `sqlite3.wasm` + `drift_worker.dart.js` doivent être servis depuis
  /// `web/`. Compiler le worker :
  /// `dart compile js -O4 -o web/drift_worker.dart.js <drift>/web/drift_worker.dart`
  static QueryExecutor _open() {
    return driftDatabase(
      name: 'reimei',
      native: const DriftNativeOptions(
        databaseDirectory: getApplicationSupportDirectory,
      ),
      web: DriftWebOptions(
        sqlite3Wasm: Uri.parse('sqlite3.wasm'),
        driftWorker: Uri.parse('drift_worker.dart.js'),
      ),
    );
  }
}
