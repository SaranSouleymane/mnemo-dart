import '../core/api_client.dart';

/// Sur le web, le fichier reste sur le serveur : l'extraction y est déjà faite.
const bool extractionLocaleSupported = false;

Future<ExtractResult> extraireLocalement({
  required String path,
  required String filename,
  required String origin,
}) {
  throw ApiException(
    0,
    'HORS_LIGNE',
    'Connexion requise pour préparer le cours. Ton fichier reste sur l\'appareil.',
  );
}
