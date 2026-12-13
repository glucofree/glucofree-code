// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'glucose.dart';

class ClinicalSync extends ChangeNotifier {
  ClinicalSync(
    this.origin, {
    http.Client? client,
    FlutterSecureStorage? storage,
  }) : _client = client ?? http.Client(),
       _storage = storage ?? const FlutterSecureStorage();

  static const _storageKey = 'clinicalSync.v1';
  static final _tokenPattern = RegExp(r'^[A-Za-z0-9_-]{43}$');
  final Uri origin;
  final http.Client _client;
  final FlutterSecureStorage _storage;
  final _pending = <int, int>{};
  final _observed = <int, int>{};
  Future<void> _tail = Future.value();
  List<GlucoseReading>? _lastHistory;
  Timer? _retry;
  String? _token;
  bool _enabled = false;
  bool _disposed = false;
  bool _storageDirty = false;
  bool _syncing = false;
  bool _managing = false;
  DateTime? _lastUploaded;
  DateTime? _shareExpires;
  String? _shareCode;
  String? _message;

  bool get configured => _token != null;
  bool get enabled => _enabled;
  bool get managing => _managing;
  bool get syncing => _syncing;
  int get pendingCount => _pending.length;
  DateTime? get lastUploaded => _lastUploaded;
  String? get message => _message;
  String? get shareCode => _shareCode;
  DateTime? get shareExpires => _shareExpires;
  Uri get reportUrl => origin.resolve('/clinica/');

  static Uri? configuredOrigin(String value) {
    final url = Uri.tryParse(value);
    if (url == null ||
        url.scheme != 'https' ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty ||
        url.origin != value) {
      return null;
    }
    return url;
  }

  Future<void> initialize() async {
    try {
      final saved = await _storage.read(key: _storageKey);
      if (saved != null) {
        final state = jsonDecode(saved) as Map<String, dynamic>;
        final token = state['token'];
        if (token is String &&
            _tokenPattern.hasMatch(token) &&
            state['origin'] == origin.origin) {
          _token = token;
          _enabled = state['enabled'] == true;
          final rows = state['pending'] as List<dynamic>? ?? const [];
          for (final row in rows) {
            if (row is List &&
                row.length == 2 &&
                row[0] is int &&
                row[1] is int) {
              _pending[row[0] as int] = row[1] as int;
            }
          }
        }
      }
    } catch (_) {
      _token = null;
      _enabled = false;
      _pending.clear();
      _message = 'Impossibile leggere le impostazioni cloud. La sincronizzazione è sospesa.';
    }
    if (_disposed) return;
    _retry = Timer.periodic(const Duration(minutes: 1), (_) {
      if (_enabled && _pending.isNotEmpty && !_syncing && !_managing) {
        unawaited(_schedule(_upload));
      }
    });
    if (_enabled && _pending.isNotEmpty) unawaited(_schedule(_upload));
    if (configured) unawaited(_schedule(_loadShareStatus));
  }

  void capture(List<GlucoseReading> history) {
    if (!_enabled || _disposed || identical(history, _lastHistory)) return;
    _lastHistory = history;
    unawaited(
      _schedule(() async {
        if (!_enabled) return;
        _enqueue(history);
        await _upload();
      }),
    );
  }

  Future<void> activate(String entry, List<GlucoseReading> history) =>
      _manage(() async {
        final token = _token ?? entry.trim();
        if (!_tokenPattern.hasMatch(token)) {
          _message = 'Inserisci la chiave personale di sincronizzazione.';
          return;
        }
        final account = await _call('GET', 'profile', token: token);
        final previousToken = _token;
        _token = token;
        _enabled = true;
        _shareExpires = _parseDate(account['shareExpiresAt']);
        try {
          await _save();
        } catch (_) {
          _enabled = false;
          _token = previousToken;
          rethrow;
        }
        _enqueue(history);
        await _upload();
      });

  Future<void> pause() => _manage(() async {
    _enabled = false;
    try {
      await _save();
    } catch (_) {
      _enabled = true;
      rethrow;
    }
    _lastHistory = null;
    _message = 'Caricamento automatico in pausa.';
  });

  Future<void> createShare() => _manage(() async {
    final result = await _call('POST', 'share');
    final code = result['code'];
    final expires = _parseDate(result['expiresAt']);
    if (code is! String || !_tokenPattern.hasMatch(code) || expires == null) {
      throw const FormatException('invalid share response');
    }
    _shareCode = code;
    _shareExpires = expires;
    _message = 'Codice di condivisione creato.';
  });

  Future<void> revokeShare() => _manage(() async {
    await _call('DELETE', 'share');
    _shareCode = null;
    _shareExpires = null;
    _message = 'Accesso alla vista clinica revocato.';
  });

  Future<void> _loadShareStatus() async {
    final result = await _call('GET', 'profile');
    _shareExpires = _parseDate(result['shareExpiresAt']);
    _notify();
  }

  Future<void> _manage(Future<void> Function() operation) {
    if (_managing || _disposed) return Future.value();
    _managing = true;
    _message = null;
    _notify();
    return _schedule(() async {
      try {
        await operation();
      } finally {
        _managing = false;
        _notify();
      }
    });
  }

  Future<void> _schedule(Future<void> Function() operation) {
    _tail = _tail.then((_) async {
      if (_disposed) return;
      try {
        await operation();
      } catch (error) {
        _message = switch (error) {
          _ClinicalHttpError(status: 401) =>
            'Chiave cloud non valida o revocata.',
          _ =>
            'Sincronizzazione non riuscita. Verifica la connessione e riprova.',
        };
        _notify();
      }
    });
    return _tail;
  }

  void _enqueue(List<GlucoseReading> history) {
    final cutoff = DateTime.now()
        .subtract(const Duration(days: 8))
        .millisecondsSinceEpoch;
    _observed.removeWhere((time, _) => time < cutoff);
    for (final reading in history) {
      final time = reading.timestamp.millisecondsSinceEpoch;
      if (time < cutoff ||
          reading.mgDl < 1 ||
          reading.mgDl > 1000 ||
          _observed[time] == reading.mgDl) {
        continue;
      }
      _observed[time] = reading.mgDl;
      _pending[time] = reading.mgDl;
      _storageDirty = true;
    }
    _prune();
    _notify();
  }

  void _prune() {
    final cutoff = DateTime.now()
        .subtract(const Duration(days: 7))
        .millisecondsSinceEpoch;
    final originalSize = _pending.length;
    _pending.removeWhere((time, _) => time < cutoff);
    if (_pending.length > 12000) {
      final sorted = _pending.keys.toList()..sort();
      for (final time in sorted.take(_pending.length - 12000)) {
        _pending.remove(time);
      }
    }
    if (_pending.length != originalSize) _storageDirty = true;
  }

  Future<void> _save() async {
    await _storage.write(
      key: _storageKey,
      value: jsonEncode({
        'origin': origin.origin,
        'token': _token,
        'enabled': _enabled,
        'pending': [
          for (final row in _pending.entries) [row.key, row.value],
        ],
      }),
    );
    _storageDirty = false;
  }

  Future<void> _upload() async {
    if (!_enabled) return;
    _prune();
    if (_storageDirty) await _save();
    if (_pending.isEmpty) return;
    _syncing = true;
    _notify();
    try {
      final sorted = _pending.keys.toList()..sort();
      final batch = sorted.take(250).toList();
      final result = await _call(
        'POST',
        'readings',
        data: {
          'readings': [
            for (final time in batch)
              {'measured': time, 'mgDl': _pending[time]},
          ],
        },
      );
      if (result['accepted'] != batch.length) {
        throw const FormatException('invalid upload acknowledgement');
      }
      for (final time in batch) {
        _pending.remove(time);
      }
      _storageDirty = true;
      _lastUploaded = DateTime.now();
      _message = null;
      await _save();
    } finally {
      _syncing = false;
      _notify();
    }
  }

  Future<Map<String, dynamic>> _call(
    String method,
    String path, {
    String? token,
    Map<String, dynamic>? data,
  }) async {
    final request = http.Request(method, origin.resolve('/api/clinical/$path'))
      ..followRedirects = false
      ..headers['Authorization'] = 'Bearer ${token ?? _token}';
    if (data != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(data);
    }
    const timeout = Duration(seconds: 10);
    final stream = await _client.send(request).timeout(timeout);
    final response = await http.Response.fromStream(stream).timeout(timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _ClinicalHttpError(response.statusCode);
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  DateTime? _parseDate(Object? millis) =>
      millis is int ? DateTime.fromMillisecondsSinceEpoch(millis) : null;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _retry?.cancel();
    _client.close();
    super.dispose();
  }
}

class _ClinicalHttpError implements Exception {
  const _ClinicalHttpError(this.status);
  final int status;
}
