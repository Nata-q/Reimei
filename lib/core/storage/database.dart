import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

part 'database.g.dart';

/// Tables Drift — stockage local offline-first.
///
/// Principes :
/// - pas de sync serveur dans le MVP ;
/// - les colonnes sensibles (messages) stockent du ciphertext ;
/// - l'identité locale est une ligne unique (bootstrap au 1er lancement).
///
/// Extension sync : ajouter une table outbox / vector clock si besoin
/// de réconciliation entre appareils du même cercle.

/// Table Drift pour l'identité locale (nom distinct du modèle domaine
/// [LocalIdentity] dans `core/models/identity.dart`).
class StoredIdentities extends Table {
  TextColumn get id => text()();
  TextColumn get displayName => text()();
  /// Empreinte publique (hex) — la clé privée ira en secure storage plus tard.
  TextColumn get publicKeyFingerprint => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Conversations extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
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
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Resources extends Table {
  TextColumn get id => text()();
  /// 0 = surplus, 1 = besoin
  IntColumn get kind => integer()();
  IntColumn get category => integer()();
  TextColumn get title => text()();
  TextColumn get notes => text().nullable()();
  TextColumn get approxLocationLabel => text().nullable()();
  /// Quantité de l'article (surplus ou besoin).
  IntColumn get quantity => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();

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

@DriftDatabase(
  tables: [
    StoredIdentities,
    Conversations,
    Messages,
    Resources,
    Checkins,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _open());

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (migrator) => migrator.createAll(),
        onUpgrade: (migrator, from, to) async {
          if (from < 2) {
            await migrator.addColumn(resources, resources.quantity);
          }
        },
      );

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
