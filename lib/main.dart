import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'services/fenetre.dart' if (dart.library.io) 'services/fenetre_io.dart';
import 'services/migration_donnees.dart'
    if (dart.library.io) 'services/migration_donnees_io.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await migrerDonneesWindows();
  } catch (_) {
    // La migration est un confort : un échec ne doit jamais bloquer le lancement.
  }
  try {
    await preparerFenetre();
  } catch (_) {
    // Sans fenêtre pilotée, l'application démarre avec son cadre natif.
  }
  runApp(
    ChangeNotifierProvider(
      create: (_) => AppState()..bootstrap(),
      child: const MnemoApp(),
    ),
  );
}
