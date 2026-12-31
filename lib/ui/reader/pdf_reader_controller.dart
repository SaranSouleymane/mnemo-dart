import 'package:flutter/foundation.dart';

/// Fait le lien entre l'écran du cours (AppBar, sortie) et le lecteur PDF :
/// visibilité de la barre d'outils, modifications non enregistrées, sauvegarde.
class PdfReaderController extends ChangeNotifier {
  bool _outilsVisibles = true;
  bool _modifsNonEnregistrees = false;
  bool _marqueEnAttente = false;
  bool _sauvegardeEnCours = false;
  Future<bool> Function()? _enregistrer;
  Future<void> Function(bool annotationsEnregistrees)? _apresEnregistrement;

  bool get outilsVisibles => _outilsVisibles;
  bool get modifsNonEnregistrees => _modifsNonEnregistrees;

  /// Vrai quand le marquage « lu » a été basculé sans être encore enregistré.
  bool get marqueEnAttente => _marqueEnAttente;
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

  void signalerMarqueEnAttente(bool valeur) {
    if (_marqueEnAttente == valeur) return;
    _marqueEnAttente = valeur;
    notifyListeners();
  }

  void attacher(Future<bool> Function() enregistrer) {
    _enregistrer = enregistrer;
  }

  void detacher() {
    _enregistrer = null;
  }

  /// Action exécutée après une sauvegarde réussie (le marquage « lu » en
  /// attente fait partie de l'état du document enregistré).
  void attacherApresEnregistrement(
    Future<void> Function(bool annotationsEnregistrees)? action,
  ) {
    _apresEnregistrement = action;
  }

  Future<bool> enregistrer() async {
    final action = _enregistrer;
    if (_sauvegardeEnCours) return false;
    _sauvegardeEnCours = true;
    notifyListeners();
    try {
      final ok = action == null ? true : await action();
      if (ok) await _apresEnregistrement?.call(action != null);
      return ok;
    } finally {
      _sauvegardeEnCours = false;
      notifyListeners();
    }
  }
}
