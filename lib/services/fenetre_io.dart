import 'dart:io';

import 'package:flutter/material.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

/// Fenêtre Windows pilotée par l'application : la barre de titre Fluent est
/// dessinée dans l'interface et les boutons système sont gérés ici.
bool get fenetrePersonnalisee => Platform.isWindows;

class _RelaisFenetre with WindowListener {
  @override
  void onWindowEvent(String eventName) {
    for (final rappel in List.of(_ecouteurs)) {
      rappel();
    }
  }
}

final List<void Function()> _ecouteurs = [];
_RelaisFenetre? _relais;
bool _preparee = false;

Future<void> preparerFenetre() async {
  if (!Platform.isWindows || _preparee) return;
  _preparee = true;
  await windowManager.ensureInitialized();
  _relais = _RelaisFenetre();
  windowManager.addListener(_relais!);
  var taille = const Size(1280, 800);
  var minimum = const Size(1000, 640);
  try {
    // La fenêtre ne doit jamais dépasser la zone utile de l'écran (petits
    // portables, mise à l'échelle 150 %) : sinon le haut et la barre de titre
    // se retrouvent hors de l'écran ou sous la barre des tâches.
    final affichage = await screenRetriever.getPrimaryDisplay();
    final dispo = affichage.visibleSize ?? affichage.size;
    if (dispo.width > 0 && dispo.height > 0) {
      taille = Size(
        taille.width < dispo.width - 48 ? taille.width : dispo.width - 48,
        taille.height < dispo.height - 48 ? taille.height : dispo.height - 48,
      );
      minimum = Size(
        minimum.width < taille.width ? minimum.width : taille.width,
        minimum.height < taille.height ? minimum.height : taille.height,
      );
    }
  } catch (_) {
    // Taille demandée par défaut si l'écran n'est pas lisible.
  }
  final options = WindowOptions(
    title: 'Memora Prime',
    size: taille,
    minimumSize: minimum,
    center: true,
    titleBarStyle: TitleBarStyle.hidden,
  );
  await windowManager.waitUntilReadyToShow(options, () async {
    await windowManager.show();
    await windowManager.focus();
  });
}

Future<void> reduireFenetre() async {
  if (!fenetrePersonnalisee) return;
  await windowManager.minimize();
}

Future<void> basculerMaximiseFenetre() async {
  if (!fenetrePersonnalisee) return;
  if (await windowManager.isMaximized()) {
    await windowManager.unmaximize();
  } else {
    await windowManager.maximize();
  }
}

Future<void> fermerFenetre() async {
  if (!fenetrePersonnalisee) return;
  await windowManager.close();
}

Future<bool> fenetreMaximisee() async {
  if (!fenetrePersonnalisee) return false;
  return windowManager.isMaximized();
}

Future<void> deplacerFenetre() async {
  if (!fenetrePersonnalisee) return;
  await windowManager.startDragging();
}

void ecouterFenetre(void Function() rappel) {
  _ecouteurs.add(rappel);
}

void oublierEcouteFenetre(void Function() rappel) {
  _ecouteurs.remove(rappel);
}
