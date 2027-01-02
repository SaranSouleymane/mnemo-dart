/// Repli pour les plateformes sans fenêtre native à piloter (web).
bool get fenetrePersonnalisee => false;

Future<void> preparerFenetre() async {}
Future<void> reduireFenetre() async {}
Future<void> basculerMaximiseFenetre() async {}
Future<void> fermerFenetre() async {}
Future<bool> fenetreMaximisee() async => false;
Future<void> deplacerFenetre() async {}
void ecouterFenetre(void Function() rappel) {}
void oublierEcouteFenetre(void Function() rappel) {}
