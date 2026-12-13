// SPDX-License-Identifier: GPL-3.0-only

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'glucose.dart';

class CareHistory extends ChangeNotifier {
  CareHistory([this.storage = const FlutterSecureStorage()]);
  final FlutterSecureStorage storage;
  static const _prefix = 'care.ble.';
  static const _dayMs = 86400000;
  int? _latestSeen;
  int? _cleanupDay;
  bool _disposed = false;
  bool _busy = false;
  List<GlucoseReading>? _queued;
  String? error;

  Future<void> record(Iterable<GlucoseReading> readings) async {
    if (_disposed || readings.isEmpty) return;
    final latest = readings.last.timestamp.millisecondsSinceEpoch;
    if (_latestSeen != null && latest <= _latestSeen!) return;
    _queued = List.of(readings);
    if (_busy) return;

    _busy = true;
    try {
      while (_queued != null && !_disposed) {
        final batch = _queued!;
        _queued = null;
        final groups = <int, Map<int, int>>{};
        for (final reading in batch) {
          final stamp = reading.timestamp.millisecondsSinceEpoch ~/ 1000;
          (groups[stamp ~/ 86400] ??= {})[stamp] = reading.mgDl;
        }
        for (final entry in groups.entries) {
          final known = await _read(entry.key);
          known.addAll(entry.value);
          await storage.write(
            key: '$_prefix${entry.key}',
            value: jsonEncode([
              for (final pair in known.entries) [pair.key % 86400, pair.value],
            ]),
          );
        }
        await _clean();
        _latestSeen = batch.last.timestamp.millisecondsSinceEpoch;
        error = null;
      }
    } catch (_) {
      error = 'Impossibile aggiornare l’archivio locale del sensore.';
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> _clean() async {
    final today = DateTime.now().millisecondsSinceEpoch ~/ _dayMs;
    if (_cleanupDay == today) return;
    const cleanupKey = '${_prefix}retention';
    final last =
        _cleanupDay ?? int.tryParse(await storage.read(key: cleanupKey) ?? '');
    if (last == null || today - last > 92) {
      final keys = (await storage.readAll()).keys;
      for (final key in keys.where((key) => key.startsWith(_prefix))) {
        final day = int.tryParse(key.substring(_prefix.length));
        if (day != null && day < today - 91) await storage.delete(key: key);
      }
    } else {
      for (var day = last - 91; day < today - 91; day++) {
        await storage.delete(key: '$_prefix$day');
      }
    }
    await storage.write(key: cleanupKey, value: '$today');
    _cleanupDay = today;
  }

  Future<Map<int, int>> _read(int day) async {
    final stored = await storage.read(key: '$_prefix$day');
    if (stored == null) return {};
    return {
      for (final pair in jsonDecode(stored) as List)
        day * 86400 + (pair[0] as int): pair[1] as int,
    };
  }

  Future<List<GlucoseReading>> readWindow(DateTime start, DateTime end) async {
    final first = start.millisecondsSinceEpoch ~/ _dayMs;
    final last = end.millisecondsSinceEpoch ~/ _dayMs;
    final readings = <GlucoseReading>[];
    for (var day = first; day <= last; day++) {
      final values = await _read(day);
      for (final entry in values.entries) {
        final timestamp = DateTime.fromMillisecondsSinceEpoch(entry.key * 1000);
        if (!timestamp.isBefore(start) && timestamp.isBefore(end)) {
          readings.add(GlucoseReading(timestamp, entry.value));
        }
      }
    }
    return readings..sort((a, b) => a.timestamp.compareTo(b.timestamp));
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
