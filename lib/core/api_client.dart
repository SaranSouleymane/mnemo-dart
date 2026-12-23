import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/study_set.dart';

class ApiException implements Exception {
  ApiException(this.statusCode, this.code, this.message);

  final int statusCode;
  final String code;
  final String message;

  bool get isAuthError => statusCode == 401 && (code == 'JETON_INVALIDE' || code == 'JETON_MANQUANT');
  bool get isNetwork => statusCode == 0;

  @override
  String toString() => message;
}

class AuthResult {
  const AuthResult(this.token, this.expiresAt);
  final String token;
  final DateTime expiresAt;
}

class HealthInfo {
  const HealthInfo({required this.status, required this.provider, required this.model, required this.demo});

  final String status;
  final String provider;
  final String model;
  final bool demo;

  factory HealthInfo.fromJson(Map<String, Object?> json) => HealthInfo(
        status: (json['status'] ?? '').toString(),
        provider: (json['provider'] ?? '').toString(),
        model: (json['model'] ?? '').toString(),
        demo: json['demo'] == true,
      );
}

class ExtractResult {
  const ExtractResult({
    required this.text,
    required this.chars,
    required this.truncated,
    required this.filename,
    this.pages,
    this.figures = const [],
    this.figuresTruncated = false,
    this.kind = '',
    this.parts = const [],
  });

  final String text;
  final int chars;
  final bool truncated;
  final String filename;
  final int? pages;
  final List<ExtractedFigure> figures;
  final bool figuresTruncated;
  final String kind; // page, slide, part
  final List<ExtractedPart> parts;

  /// Un serveur plus ancien ne renvoie pas de parties : on retombe sur un
  /// bloc unique pour ne pas bloquer la génération.
  List<ExtractedPart> get usableParts => parts.isNotEmpty
      ? parts
      : [
          ExtractedPart(
            index: 1,
            label: kind == 'page' ? 'Document' : 'Document entier',
            text: text,
          ),
        ];
}

class ExtractedPart {
  const ExtractedPart({
    required this.index,
    required this.label,
    required this.text,
  });

  final int index;
  final String label;
  final String text;
}

class ExtractedFigure {
  const ExtractedFigure({
    required this.page,
    required this.caption,
    required this.mime,
    required this.bytes,
  });

  final int page;
  final String caption;
  final String mime;
  final Uint8List bytes;
}

class QuotaInfo {
  const QuotaInfo({
    required this.limit,
    required this.used,
    required this.remaining,
    required this.windowSeconds,
    required this.resetIn,
  });

  final int limit;
  final int used;
  final int remaining;
  final int windowSeconds;
  final int resetIn;

  static QuotaInfo? fromJson(Object? value) {
    if (value is! Map) return null;
    return QuotaInfo(
      limit: (value['limit'] as num?)?.toInt() ?? 0,
      used: (value['used'] as num?)?.toInt() ?? 0,
      remaining: (value['remaining'] as num?)?.toInt() ?? 0,
      windowSeconds: (value['window_seconds'] as num?)?.toInt() ?? 0,
      resetIn: (value['reset_in'] as num?)?.toInt() ?? 0,
    );
  }
}

class GenerateResult {
  const GenerateResult({
    required this.kind,
    required this.provider,
    required this.model,
    required this.data,
    this.quota,
    this.redactions = 0,
  });

  final StudyKind kind;
  final String provider;
  final String model;
  final Map<String, Object?> data;
  final QuotaInfo? quota;
  final int redactions;
}

class ApiClient {
  ApiClient({required this.baseUrl, this.token, http.Client? client}) : _client = client ?? http.Client();

  final String baseUrl;
  String? token;
  final http.Client _client;

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  Map<String, String> get _headers => {
        'Content-Type': 'application/json; charset=utf-8',
        if (token != null && token!.isNotEmpty) 'Authorization': 'Bearer $token',
      };

  Map<String, Object?> _decode(http.Response response) {
    if (response.bodyBytes.isEmpty) return const {};
    final text = utf8.decode(response.bodyBytes);
    final decoded = jsonDecode(text);
    if (decoded is Map) {
      return decoded.map((key, value) => MapEntry(key.toString(), value));
    }
    return {'data': decoded};
  }

  Never _throwHttp(http.Response response) {
    var code = 'ERREUR_SERVEUR';
    var message = 'Le serveur a renvoyé une erreur (${response.statusCode}).';
    try {
      final body = _decode(response);
      final detail = body['detail'];
      if (detail is Map) {
        code = (detail['code'] ?? code).toString();
        message = (detail['message'] ?? message).toString();
      } else if (detail is String) {
        message = detail;
      } else if (detail is List && detail.isNotEmpty) {
        message = detail.first.toString();
      }
    } catch (_) {
      // Réponse non JSON : on garde le message générique.
    }
    throw ApiException(response.statusCode, code, message);
  }

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException(0, 'RESEAU', 'Le serveur met trop de temps à répondre. Vérifie ta connexion.');
    } on http.ClientException {
      throw ApiException(0, 'RESEAU', 'Serveur injoignable. Vérifie l\'adresse du serveur dans les réglages.');
    } catch (_) {
      throw ApiException(0, 'RESEAU', 'Connexion impossible. Vérifie l\'adresse du serveur et ta connexion.');
    }
  }

  Future<HealthInfo> health() {
    return _guard(() async {
      final response = await _client.get(_uri('/health')).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) _throwHttp(response);
      return HealthInfo.fromJson(_decode(response));
    });
  }

  Future<AuthResult> auth(String code) {
    return _guard(() async {
      final response = await _client
          .post(_uri('/auth'), headers: _headers, body: jsonEncode({'code': code}))
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) _throwHttp(response);
      final body = _decode(response);
      final token = (body['token'] ?? '').toString();
      final expires = (body['expires_at'] as num?)?.toInt() ?? 0;
      if (token.isEmpty) {
        throw ApiException(502, 'REPONSE_INVALIDE', 'Le serveur n\'a pas renvoyé de jeton.');
      }
      return AuthResult(token, DateTime.fromMillisecondsSinceEpoch(expires * 1000));
    });
  }

  Future<ExtractResult> extract(String filename, Uint8List bytes) {
    return _guard(() async {
      final request = http.MultipartRequest('POST', _uri('/extract'));
      if (token != null && token!.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $token';
      }
      request.files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));
      final streamed = await _client.send(request).timeout(const Duration(seconds: 300));
      return _lireExtraction(await http.Response.fromStream(streamed), filename);
    });
  }

  /// Envoie le fichier depuis son chemin : un PDF de 60 Mo n'a pas besoin
  /// d'être chargé entier en mémoire sur le téléphone.
  Future<ExtractResult> extractPath(String filename, String path) {
    return _guard(() async {
      final request = http.MultipartRequest('POST', _uri('/extract'));
      if (token != null && token!.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $token';
      }
      request.files.add(await http.MultipartFile.fromPath('file', path, filename: filename));
      final streamed = await _client.send(request).timeout(const Duration(seconds: 300));
      return _lireExtraction(await http.Response.fromStream(streamed), filename);
    });
  }

  ExtractResult _lireExtraction(http.Response response, String filename) {
    if (response.statusCode != 200) _throwHttp(response);
    final body = _decode(response);
    final figures = <ExtractedFigure>[];
    final raw = body['figures'];
    if (raw is List) {
      for (final item in raw) {
        if (item is! Map) continue;
        final encoded = (item['data'] ?? '').toString();
        if (encoded.isEmpty) continue;
        try {
          figures.add(ExtractedFigure(
            page: (item['page'] as num?)?.toInt() ?? 0,
            caption: (item['caption'] ?? '').toString(),
            mime: (item['mime'] ?? 'image/jpeg').toString(),
            bytes: base64Decode(encoded),
          ));
        } catch (_) {
          // Une figure illisible ne doit pas faire échouer l'import du cours.
        }
      }
    }
    final parts = <ExtractedPart>[];
    final rawParts = body['parts'];
    if (rawParts is List) {
      for (final item in rawParts) {
        if (item is! Map) continue;
        parts.add(ExtractedPart(
          index: (item['index'] as num?)?.toInt() ?? parts.length + 1,
          label: (item['label'] ?? '').toString(),
          text: (item['text'] ?? '').toString(),
        ));
      }
    }
    return ExtractResult(
      text: (body['text'] ?? '').toString(),
      chars: (body['chars'] as num?)?.toInt() ?? 0,
      truncated: body['truncated'] == true,
      filename: (body['filename'] ?? filename).toString(),
      pages: (body['pages'] as num?)?.toInt(),
      figures: figures,
      figuresTruncated: body['figures_truncated'] == true,
      kind: (body['kind'] ?? '').toString(),
      parts: parts,
    );
  }

  Future<QuotaInfo> quota() {
    return _guard(() async {
      final response =
          await _client.get(_uri('/quota'), headers: _headers).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) _throwHttp(response);
      final info = QuotaInfo.fromJson(_decode(response));
      if (info == null) {
        throw ApiException(502, 'REPONSE_INVALIDE', 'Le serveur n\'a pas renvoyé le quota.');
      }
      return info;
    });
  }

  Future<GenerateResult> generate({
    required StudyKind kind,
    String? title,
    String? topic,
    String? sourceText,
    required String difficulty,
    required int count,
    List<String> quizTypes = const ['unique', 'multiple', 'vrai_faux'],
    List<Map<String, Object?>> figures = const [],
  }) {
    return _guard(() async {
      final payload = <String, Object?>{
        'kind': kind.name,
        'title': title,
        'topic': topic,
        'source_text': sourceText,
        'difficulty': difficulty,
        'count': count,
        if (kind == StudyKind.quiz) 'quiz_types': quizTypes,
        // Les captures du cours peuvent montrer la réponse : jamais de schéma en QCM.
        if (kind != StudyKind.quiz && figures.isNotEmpty) 'figures': figures,
      };
      final response = await _client
          .post(_uri('/generate'), headers: _headers, body: jsonEncode(payload))
          .timeout(const Duration(seconds: 150));
      if (response.statusCode != 200) _throwHttp(response);
      final body = _decode(response);
      final data = body['data'];
      if (data is! Map) {
        throw ApiException(502, 'REPONSE_INVALIDE', 'Le serveur a renvoyé un contenu inattendu.');
      }
      return GenerateResult(
        kind: kind,
        provider: (body['provider'] ?? '').toString(),
        model: (body['model'] ?? '').toString(),
        data: data.map((key, value) => MapEntry(key.toString(), value)),
        quota: QuotaInfo.fromJson(body['quota']),
        redactions: (body['redactions'] as num?)?.toInt() ?? 0,
      );
    });
  }

  void close() => _client.close();
}
