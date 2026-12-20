import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers.dart';
import 'router.dart';
import 'theme.dart';

/// Racine Material de Reimei (thème sombre + router).
class ReimeiApp extends ConsumerWidget {
  const ReimeiApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(outboxStartupProvider);
    // Locale forcée FR pour le MVP (pas d'i18n multi-langue pour l'instant).
    return MaterialApp.router(
      title: 'Reimei',
      debugShowCheckedModeBanner: false,
      theme: ReimeiTheme.dark,
      themeMode: ThemeMode.dark,
      locale: const Locale('fr', 'FR'),
      routerConfig: appRouter,
    );
  }
}
