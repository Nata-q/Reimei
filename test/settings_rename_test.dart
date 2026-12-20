import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reimei/app/theme.dart';
import 'package:reimei/core/models/identity.dart';
import 'package:reimei/core/providers.dart';
import 'package:reimei/core/storage/database.dart';
import 'package:reimei/core/storage/identity_repository.dart';
import 'package:reimei/core/storage/private_key_store.dart';
import 'package:reimei/features/settings/settings_screen.dart';

class _FailingRenameRepository extends IdentityRepository {
  _FailingRenameRepository(super.db, super.keys);

  @override
  Future<LocalIdentity> rename(String displayName) async {
    throw StateError('Erreur de stockage simulée');
  }
}

void main() {
  late AppDatabase db;
  late MemoryPrivateKeyStore keys;
  late IdentityRepository repository;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    keys = MemoryPrivateKeyStore();
    repository = IdentityRepository(db, keys);
    await repository.loadOrCreate();
  });
  tearDown(() => db.close());

  Future<void> openSettings(
    WidgetTester tester, {
    IdentityRepository? identity,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          privateKeyStoreProvider.overrideWithValue(keys),
          identityRepositoryProvider.overrideWithValue(identity ?? repository),
        ],
        child: MaterialApp(
          theme: ReimeiTheme.dark,
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Identité locale'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'renommer : contrôleur vivant pendant la fermeture puis détruit',
    (tester) async {
      await openSettings(tester);
      final controller = tester
          .widget<TextField>(find.byType(TextField))
          .controller!;
      await tester.enterText(find.byType(TextField), '  Aline  ');
      await tester.tap(find.text('Enregistrer'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      void listener() {}
      expect(() => controller.addListener(listener), returnsNormally);
      controller.removeListener(listener);
      expect(tester.takeException(), null);
      await tester.pumpAndSettle();
      expect(find.text('Nom mis à jour.'), findsOneWidget);
      expect(find.textContaining('Aline\n'), findsOneWidget);
      expect((await repository.loadOrCreate()).displayName, 'Aline');
      expect(() => controller.addListener(listener), throwsFlutterError);
      expect(tester.takeException(), null);
    },
  );

  for (final name in ['', '   ']) {
    testWidgets(
      'nom ${name.isEmpty ? "vide" : "blanc"} refusé sans erreur non gérée',
      (tester) async {
        await openSettings(tester);
        await tester.enterText(find.byType(TextField), name);
        await tester.tap(find.text('Enregistrer'));
        await tester.pumpAndSettle();
        expect(find.text('Le nom ne peut pas être vide.'), findsOneWidget);
        expect((await repository.loadOrCreate()).displayName, 'Moi');
        expect(tester.takeException(), null);
        await tester.tap(find.text('Identité locale'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'Moi',
        );
        await tester.tap(find.text('Annuler'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), null);
      },
    );
  }

  testWidgets('erreur de stockage rename affichée sans faire tomber l’écran', (
    tester,
  ) async {
    await openSettings(tester, identity: _FailingRenameRepository(db, keys));
    await tester.enterText(find.byType(TextField), 'Aline');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(
      find.text('Impossible de modifier le nom. Réessaie.'),
      findsOneWidget,
    );
    expect((await repository.loadOrCreate()).displayName, 'Moi');
    expect(tester.takeException(), null);
    await tester.tap(find.text('Identité locale'));
    await tester.pumpAndSettle();
    expect(find.text('Nom affiché'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), null);
  });

  for (final dismissal in ['Annuler', 'retour', 'extérieur']) {
    testWidgets('fermeture par $dismissal sans contrôleur détruit trop tôt', (
      tester,
    ) async {
      await openSettings(tester);
      await tester.enterText(find.byType(TextField), 'Nom non enregistré');
      if (dismissal == 'Annuler') {
        await tester.tap(find.text('Annuler'));
      } else if (dismissal == 'retour') {
        await tester.binding.handlePopRoute();
      } else {
        await tester.tapAt(const Offset(5, 5));
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      expect(tester.takeException(), null);
      await tester.pumpAndSettle();
      expect(find.text('Nom affiché'), findsNothing);
      expect((await repository.loadOrCreate()).displayName, 'Moi');
      expect(tester.takeException(), null);
    });
  }
}
