import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:reimei/app/app.dart';

void main() {
  testWidgets('Reimei affiche l\'accueil et la navigation', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: ReimeiApp()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Reimei'), findsWidgets);
    expect(find.text('Accueil'), findsWidgets);
    expect(find.text('Messages'), findsWidgets);
    expect(find.text('Ressources'), findsWidgets);
    expect(find.text('Check-in'), findsWidgets);
    expect(find.text('Réglages'), findsWidgets);
    expect(find.text('Mode offline-first'), findsOneWidget);
  });
}
