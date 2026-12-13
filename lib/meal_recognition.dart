// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

class MealRecognitionError implements Exception {
  const MealRecognitionError(this.message);

  final String message;
}

Future<Map<String, dynamic>> recognizeMealPhoto({
  required Uri backend,
  required http.Client client,
  required Uint8List photo,
  required String note,
  required void Function() onAnalyzing,
}) async {
  try {
    final status = await client
        .get(backend.resolve('/api/meals/status'))
        .timeout(const Duration(seconds: 75));
    if (status.statusCode != 204) throw _responseError(status);

    onAnalyzing();
    final response = await client
        .post(
          backend.resolve('/api/meals/recognize'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({'image': base64Encode(photo), 'note': note.trim()}),
        )
        .timeout(const Duration(seconds: 50));
    if (response.statusCode != 200) throw _responseError(response);
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! Map<String, dynamic> || data['items'] is! List) {
      throw const FormatException('Invalid meal response');
    }
    return data;
  } on TimeoutException {
    throw const MealRecognitionError(
      'Il servizio sta impiegando troppo tempo. Riprova tra poco.',
    );
  } on http.ClientException {
    throw const MealRecognitionError(
      'Impossibile raggiungere il servizio. Controlla la rete e riprova.',
    );
  } on FormatException {
    throw const MealRecognitionError(
      'La risposta dell’analisi è incompleta. Riprova con una foto più nitida.',
    );
  }
}

MealRecognitionError _responseError(http.Response response) {
  String? code;
  if (response.headers['content-type']?.startsWith('application/json') ==
      true) {
    try {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is Map && data['error'] is String) {
        code = data['error'] as String;
      }
    } on FormatException {
      // Some proxies send a non-JSON response with a generic content type.
    }
  }
  final message = switch (code ?? response.statusCode) {
    'busy' =>
      'Ci sono già troppe analisi in corso. Riprova tra qualche secondo.',
    'provider_quota_reached' =>
      'Cloudflare ha raggiunto il suo limite. Riprova più tardi.',
    'meal_quota_reached' =>
      'Il limite giornaliero delle analisi è stato raggiunto.',
    'retry_later' || 429 => 'Troppe richieste ravvicinate. Riprova tra poco.',
    'invalid_photo' ||
    415 => 'Questa immagine non è leggibile. Prova con una nuova foto.',
    'photo_too_large' ||
    413 => 'La foto è troppo grande. Prova con una foto più piccola.',
    'upload_timeout' ||
    408 => 'L’invio della foto è scaduto. Controlla la rete e riprova.',
    'invalid_meal' => 'Controlla i dettagli del piatto e riprova.',
    404 ||
    'not_found' => 'L’analisi da foto non è disponibile su questo server.',
    'meal_ai_unavailable' ||
    401 ||
    403 => 'Il servizio foto non è attivo. Puoi usare il calcolo manuale.',
    'meal_ai_invalid_response' => 'L’analisi ha dato un risultato incompleto. Prova con una foto più nitida.',
    'meal_ai_timeout' ||
    504 => 'L’analisi sta impiegando troppo tempo. Riprova tra poco.',
    _ => 'Il servizio foto è temporaneamente indisponibile. Riprova tra poco.',
  };
  return MealRecognitionError(message);
}
