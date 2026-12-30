import 'dart:async';

import 'package:flutter/widgets.dart';

import '../state/app_state.dart';

/// Chronomètre d'étude rattaché à un cours : verse régulièrement le temps
/// passé à [AppState.ajouterTempsEtude]. Il se met en pause quand l'app passe
/// en arrière-plan pour ne pas compter un écran verrouillé.
class MinuteurEtude with WidgetsBindingObserver {
  MinuteurEtude(this.app, this.sourceId, {this.onSeuil});

  final AppState app;
  final String sourceId;
  final VoidCallback? onSeuil;

  final Stopwatch _chrono = Stopwatch();
  Timer? _minuteur;
  double _verse = 0;
  bool _actif = false;
  bool _seuilNotifie = false;

  void demarrer() {
    if (_actif || sourceId.isEmpty) return;
    _actif = true;
    WidgetsBinding.instance.addObserver(this);
    _chrono.start();
    _minuteur = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(_verser()),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_actif) return;
    if (state == AppLifecycleState.resumed) {
      if (!_chrono.isRunning) _chrono.start();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      if (_chrono.isRunning) {
        _chrono.stop();
        unawaited(_verser());
      }
    }
  }

  Future<void> arreter() async {
    if (!_actif) return;
    _actif = false;
    WidgetsBinding.instance.removeObserver(this);
    _minuteur?.cancel();
    _minuteur = null;
    _chrono.stop();
    await _verser(final_: true);
  }

  Future<void> _verser({bool final_ = false}) async {
    final total = _chrono.elapsedMilliseconds / 60000.0;
    final delta = total - _verse;
    if (delta < (final_ ? 0.02 : 0.25)) return;
    _verse = total;
    final propose = await app.ajouterTempsEtude(sourceId, delta);
    if (propose && !_seuilNotifie) {
      _seuilNotifie = true;
      onSeuil?.call();
    }
  }
}
