import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/notifications/message_alerts.dart';
import '../core/providers.dart';
import 'router.dart';
import 'theme.dart';

/// Racine Material de Reimei (thème sombre + router).
class ReimeiApp extends ConsumerStatefulWidget {
  const ReimeiApp({super.key});

  @override
  ConsumerState<ReimeiApp> createState() => _ReimeiAppState();
}

class _ReimeiAppState extends ConsumerState<ReimeiApp>
    with WidgetsBindingObserver {
  late final MessageAlerts _alerts;
  bool _resumed = true;

  @override
  void initState() {
    super.initState();
    _alerts = ref.read(messageAlertsProvider);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _resumed = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    appRouter.routerDelegate.addListener(_syncConversation);
    _syncConversation();
  }

  void _syncConversation() {
    // routeInformationProvider ne reflète pas forcément les context.push.
    // Le delegate indique aussi le fil poussé au-dessus de l'onglet Messages.
    final state = appRouter.routerDelegate.currentConfiguration.isNotEmpty
        ? appRouter.state
        : null;
    final id = _resumed && state?.name == 'conversation'
        ? state!.pathParameters['id']
        : null;
    unawaited(_alerts.setActiveConversation(id).catchError((Object _) {}));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _syncConversation();
  }

  @override
  void dispose() {
    appRouter.routerDelegate.removeListener(_syncConversation);
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_alerts.setActiveConversation(null));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
