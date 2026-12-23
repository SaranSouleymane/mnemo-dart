import 'package:flutter/foundation.dart';

/// Adresse du serveur.
///
/// En développement :
/// - émulateur Android : 10.0.2.2 pointe vers le PC hôte ;
/// - navigateur / Windows : 127.0.0.1.
///
/// Sur un téléphone réel, remplace l'adresse dans l'écran de connexion par
/// l'IP locale du PC (ex. http://192.168.1.20:8000) ou par l'URL Render.
class AppConfig {
  static const String _override = String.fromEnvironment('API_URL');

  static String get defaultServerUrl {
    if (_override.isNotEmpty) return _override;
    if (kIsWeb) return 'http://127.0.0.1:8000';
    if (defaultTargetPlatform == TargetPlatform.android) return 'http://10.0.2.2:8000';
    return 'http://127.0.0.1:8000';
  }

  static String normalizeServerUrl(String value) {
    var url = value.trim();
    if (url.isEmpty) return defaultServerUrl;
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'http://$url';
    }
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }
}
