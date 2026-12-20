import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:reimei/app/app.dart';
import 'package:reimei/core/providers.dart';
import 'package:reimei/core/storage/database.dart';
import 'package:reimei/core/storage/private_key_store.dart';

/// Le bandeau défile en continu : on avance l'horloge sans attendre l'arrêt.
Future<void> pumpUi(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  testWidgets('Reimei affiche l\'accueil et la navigation', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    try {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            privateKeyStoreProvider.overrideWithValue(MemoryPrivateKeyStore()),
          ],
          child: const ReimeiApp(),
        ),
      );
      await pumpUi(tester);

      expect(find.bySemanticsLabel('Reimei'), findsWidgets);
      expect(find.text('Accueil'), findsWidgets);
      expect(find.text('Messages'), findsWidgets);
      expect(find.text('Ressources'), findsWidgets);
      expect(find.text('Check-in'), findsWidgets);
      expect(find.text('Réglages'), findsWidgets);
      expect(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Mon stock'),
        ),
        findsOneWidget,
      );
      expect(find.text('Mode offline-first'), findsOneWidget);
      expect(find.text('URGENCE'), findsOneWidget);
      expect(find.text('INFO'), findsOneWidget);
      expect(
        find.textContaining('Restez informés – Mode hors réseau actif'),
        findsWidgets,
      );

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Mon stock'),
        ),
      );
      await pumpUi(tester);
      expect(find.textContaining('Autonomie estimée'), findsOneWidget);
      expect(find.text('Personnes dans le foyer'), findsOneWidget);

      await tester.tap(find.text('Accueil'));
      await pumpUi(tester);

      await tester.scrollUntilVisible(
        find.descendant(
          of: find.byType(ListView),
          matching: find.text('Mon stock'),
        ),
        200,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(ListView),
          matching: find.text('Mon stock'),
        ),
      );
      await pumpUi(tester);
      expect(find.textContaining('Autonomie estimée'), findsOneWidget);

      await tester.tap(find.byTooltip('Retour'));
      await pumpUi(tester);

      await tester.tap(find.text('Ressources').last);
      await pumpUi(tester);

      expect(find.text('0 surplus · 0 besoins'), findsOneWidget);
      await tester.tap(find.text('Réglages'));
      await pumpUi(tester);
      expect(find.byTooltip('Copier ma clé publique'), findsOneWidget);
      await tester.tap(find.text('Contacts de confiance'));
      await pumpUi(tester);
      expect(
        find.text('Ces contacts restent sur cet appareil, rien n’est envoyé.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Ajouter un contact'));
      await pumpUi(tester);
      expect(find.text('Clé publique base64'), findsOneWidget);
      await tester.tap(find.text('Annuler'));
      await pumpUi(tester);
      await tester.tap(find.text('Accueil'));
      await pumpUi(tester);
      await tester.tap(find.text('Ressources').last);
      await pumpUi(tester);
      expect(find.text('Besoins'), findsWidgets);
      expect(find.text('Aucun surplus'), findsOneWidget);
      expect(find.byTooltip('Nouvelle catégorie'), findsOneWidget);

      await tester.tap(find.byTooltip('Mon stock'));
      await pumpUi(tester);
      expect(find.textContaining('Autonomie estimée'), findsOneWidget);
      await tester.tap(find.byTooltip('Retour'));
      await pumpUi(tester);
      expect(find.text('0 surplus · 0 besoins'), findsOneWidget);
    } finally {
      // Drift programme un timer à l'annulation d'un stream : le vider dans
      // la zone FakeAsync, avant que le binding termine le test.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
      await db.close();
    }
  });
}
