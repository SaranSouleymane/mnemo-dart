import 'package:flutter/material.dart';

import '../core/api_client.dart';
import '../state/app_state.dart';

/// Centralise les erreurs réseau et de session pour éviter de répéter
/// la même logique dans chaque écran.
Future<void> handleAppError(BuildContext context, AppState app, Object error) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (error is ApiException) {
    if (error.isAuthError) {
      // On referme les écrans empilés : sinon ils resteraient affichés
      // au-dessus de l'écran de connexion.
      Navigator.maybeOf(context, rootNavigator: true)?.popUntil((route) => route.isFirst);
      await app.lock();
      return;
    }
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(error.message)));
    return;
  }
  if (error is FormatException) {
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(error.message)));
    return;
  }
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text('Une erreur inattendue est survenue.')));
}
