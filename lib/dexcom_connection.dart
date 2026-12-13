// SPDX-License-Identifier: GPL-3.0-only

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'glucose.dart';

class DexcomConnection extends ChangeNotifier implements GlucoseSource {
  DexcomConnection(this.origin, {http.Client? client, this._sessionStorage})
    : _client = client ?? http.Client();

  final Uri origin;
  final http.Client _client;
  final FlutterSecureStorage? _sessionStorage;
  String get _storageKey => 'dexcom.session.${origin.origin}';
  String get _modeKey => 'dexcom.mode.${origin.origin}';
  static final _sessionFormat = RegExp(r'^[A-Za-z0-9_-]{43}$');
  String? _proof;
  String? _session;
  bool _disposed = false;

  bool connected = false;
  bool sandbox = false;
  bool busy = false;
  bool restoringAccount = false;
  String? message;
  DateTime? lastReadingsCheck;

  bool get awaitingBrowser => _proof != null;

  @override
  String get name => sandbox ? 'Dexcom · Sandbox' : 'Dexcom · Cloud';

  @override
  bool get isSimulated => false;

  @override
  List<GlucoseReading> history = const [];

  Uri _url(String route) => origin.resolve('/api/cgm/$route');

  Future<http.Response> _request(
    String route, {
    bool post = false,
    Map<String, String>? query,
    String? proof,
    Duration timeout = const Duration(seconds: 18),
  }) async {
    final credential = proof ?? _session;
    final endpoint = _url(route);
    final request =
        http.Request(
            post ? 'POST' : 'GET',
            query == null ? endpoint : endpoint.replace(queryParameters: query),
          )
          ..followRedirects = false
          ..headers['Accept'] = 'application/json';
    if (credential != null) {
      request.headers['Authorization'] = 'Bearer $credential';
    }
    return _client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(timeout);
  }

  Map<String, dynamic> _json(http.Response response) {
    if (response.statusCode != 200) {
      throw const FormatException('Service response');
    }
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  Future<void> _run(Future<void> Function() action) async {
    if (busy || _disposed) return;
    busy = true;
    message = null;
    notifyListeners();
    try {
      await action();
    } catch (_) {
      message = 'Operazione non riuscita. Riprova tra poco.';
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> restoreAccount({bool includeReadings = false}) async {
    restoringAccount = true;
    try {
      final storage = _sessionStorage;
      if (storage != null) {
        final saved = await storage.read(key: _storageKey);
        if (saved == null || !_sessionFormat.hasMatch(saved)) return;
        _session = saved;
        final mode = await storage.read(key: _modeKey);
        if (mode == 'sandbox' || mode == 'eu') {
          sandbox = mode == 'sandbox';
          connected = true;
        }
      }
      await synchronize(includeReadings: false);
    } catch (_) {
      message =
          'Impossibile ripristinare l’accesso Dexcom su questo dispositivo.';
    } finally {
      restoringAccount = false;
      if (!_disposed) notifyListeners();
    }
    if (connected && includeReadings && message == null) {
      await _run(_fetchReadings);
    }
  }

  Future<void> _persistSession() async {
    final storage = _sessionStorage;
    if (storage == null) return;
    try {
      if (_session case final id?) {
        await storage.write(key: _storageKey, value: id);
        await storage.write(key: _modeKey, value: sandbox ? 'sandbox' : 'eu');
      } else {
        await storage.delete(key: _storageKey);
        await storage.delete(key: _modeKey);
      }
    } catch (_) {
      message =
          'Impossibile aggiornare l’accesso salvato su questo dispositivo.';
    }
  }

  Future<void> synchronize({bool includeReadings = true}) => _run(() async {
    final status = _json(
      await _request('status', timeout: const Duration(seconds: 5)),
    );
    connected = status['connected'] == true;
    sandbox = status['mode'] == 'sandbox';
    if (connected) {
      if (_session != null) await _persistSession();
      if (includeReadings) await _fetchReadings();
    } else {
      history = const [];
      lastReadingsCheck = null;
      _session = null;
      await _persistSession();
    }
  });

  Future<void> connect() {
    if (kIsWeb) {
      // Same-tab navigation preserves the browser's user gesture.
      return _run(() async {
        if (!await launchUrl(
          _url('dexcom/connect'),
          webOnlyWindowName: '_self',
        )) {
          throw StateError('Could not open login');
        }
      });
    }
    return _run(() async {
      final attempt = _json(await _request('dexcom/mobile/start', post: true));
      final url = Uri.parse(attempt['url'] as String);
      if (url.origin != origin.origin ||
          url.path != '/api/cgm/dexcom/mobile/open') {
        throw const FormatException('Invalid login URL');
      }
      _proof = null;
      if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
        throw StateError('Could not open login');
      }
      _proof = attempt['proof'] as String;
    });
  }

  Future<void> finish({bool includeReadings = true}) => _run(() async {
    final response = await _request(
      'dexcom/mobile/finish',
      post: true,
      proof: _proof,
    );
    if (response.statusCode == 202) {
      message = 'Completa l’accesso nel browser e riprova.';
      return;
    }
    _proof = null;
    if (response.statusCode == 401 || response.statusCode == 400) {
      message = 'Accesso scaduto o interrotto. Ricomincia il collegamento.';
      return;
    }
    final result = _json(response);
    final session = result['session'];
    if (session is! String || !_sessionFormat.hasMatch(session)) {
      throw const FormatException('Invalid app session');
    }
    _session = session;
    sandbox = result['mode'] == 'sandbox';
    connected = true;
    await _persistSession();
    if (includeReadings) await _fetchReadings();
  });

  void cancelAttempt() {
    if (busy) return;
    _proof = null;
    message = null;
    notifyListeners();
  }

  Future<void> disconnect() => _run(() async {
    final result = await _request('logout', post: true);
    if (result.statusCode != 204) throw StateError('Could not end session');
    history = const [];
    lastReadingsCheck = null;
    _session = null;
    connected = false;
    await _persistSession();
  });

  Future<void> signOut() async {
    if (busy || _disposed) return;
    busy = true;
    message = null;
    notifyListeners();
    try {
      final result = await _request(
        'logout',
        post: true,
        timeout: const Duration(seconds: 3),
      );
      if (result.statusCode != 204) {
        message = 'Sessione rimossa da questo dispositivo.';
      }
    } catch (_) {
      message = 'Sessione rimossa da questo dispositivo.';
    } finally {
      _proof = null;
      history = const [];
      lastReadingsCheck = null;
      _session = null;
      connected = false;
      await _persistSession();
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _fetchReadings() async {
    final response = await _request('readings');
    if (response.statusCode == 401) {
      history = const [];
      lastReadingsCheck = null;
      connected = false;
      _session = null;
      await _persistSession();
      message = 'Collegamento scaduto. Accedi di nuovo a Dexcom.';
      return;
    }
    final result = _json(response);
    sandbox = result['mode'] == 'sandbox';
    history = _parseReadings(result);
    lastReadingsCheck = DateTime.now();
  }

  Future<(List<GlucoseReading>, bool)> reportHistory() async {
    if (!connected) throw StateError('Dexcom scollegato');
    final response = await _request(
      'readings',
      query: const {'days': '90'},
      timeout: const Duration(seconds: 40),
    );
    final result = _json(response);
    if (result['days'] != 90) {
      throw const FormatException('Storico esteso non disponibile');
    }
    return (_parseReadings(result), result['mode'] == 'sandbox');
  }

  List<GlucoseReading> _parseReadings(Map<String, dynamic> result) =>
      List.unmodifiable(
        (result['readings'] as List<dynamic>).map((row) {
          final data = row as Map<String, dynamic>;
          return GlucoseReading(
            DateTime.parse(data['timestamp'] as String).toLocal(),
            data['mgDl'] as int,
            trend: data['trend'] as String?,
            model: data['model'] as String?,
          );
        }),
      );

  @override
  void dispose() {
    _disposed = true;
    _client.close();
    super.dispose();
  }
}
