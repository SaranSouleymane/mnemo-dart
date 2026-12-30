import 'package:flutter/foundation.dart';

/// Fait le lien entre l'écran du cours (AppBar, sortie) et le lecteur PDF :
/// visibilité de la barre d'outils, modifications non enregistrées, sauvegarde.
class PdfReaderController extends ChangeNotifier {
  bool _outilsVisibles = true;
  bool _modifsNonEnregistrees = false;
  bool _sauvegardeEnCours = false;
  Future<bool> Function()? _enregistrer;

  bool get outilsVisibles => _outilsVisibles;
  bool get modifsNonEnregistrees => _modifsNonEnregistrees;
  bool get sauvegardeEnCours => _sauvegardeEnCours;

  void basculerOutils() {
    _outilsVisibles = !_outilsVisibles;
    notifyListeners();
  }

  void signalerModifs(bool valeur) {
    if (_modifsNonEnregistrees == valeur) return;
    _modifsNonEnregistrees = valeur;
    notifyListeners();
  }

  void attacher(Future<bool> Function() enregistrer) {
    _enregistrer = enregistrer;
  }

  void detacher() {
    _enregistrer = null;
  }

  Future<bool> enregistrer() async {
    final action = _enregistrer;
    if (action == null) return true;
    if (_sauvegardeEnCours) return false;
    _sauvegardeEnCours = true;
    notifyListeners();
    try {
      return await action();
    } finally {
      _sauvegardeEnCours = false;
      notifyListeners();
    }
  }
}
