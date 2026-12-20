import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:reimei/app/app.dart';
import 'package:reimei/core/providers.dart';
import 'package:reimei/core/storage/database.dart';

void main() {
  testWidgets('Reimei affiche l\'accueil et la navigation', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
        ],
        child: const ReimeiApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Reimei'), findsWidgets);
    expect(find.text('Accueil'), findsWidgets);
    expect(find.text('Messages'), findsWidgets);
    expect(find.text('Ressources'), findsWidgets);
    expect(find.text('Check-in'), findsWidgets);
    expect(find.text('Réglages'), findsWidgets);
    expect(find.text('Mode offline-first'), findsOneWidget);
    expect(find.text('URGENCE'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Mon stock'), 200);
    expect(find.text('Mon stock'), findsOneWidget);

    await tester.tap(find.text('Mon stock'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Autonomie estimée'), findsOneWidget);
    expect(find.text('Personnes dans le foyer'), findsOneWidget);

    await tester.tap(find.byTooltip('Retour'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ressources').last);
    await tester.pumpAndSettle();

    expect(find.text('0 surplus · 0 besoins'), findsOneWidget);
    expect(find.text('Besoins'), findsWidgets);
    expect(find.text('Aucun surplus'), findsOneWidget);
    expect(find.byTooltip('Nouvelle catégorie'), findsOneWidget);
  });
}
