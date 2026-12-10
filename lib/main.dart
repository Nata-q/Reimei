import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';

/// Point d'entrée Reimei.
///
/// Pas d'auth obligatoire : l'identité locale est créée/chargée côté core
/// (voir [LocalIdentityService]) au premier lancement.
void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // ProviderScope : racine Riverpod pour toute l'app.
  runApp(const ProviderScope(child: ReimeiApp()));
}
