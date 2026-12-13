import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:insulink/src/google_health/google_health_handoff.dart';
import 'package:insulink/src/google_health/google_health_models.dart';
import 'package:insulink/src/google_health/google_health_state.dart';
import 'package:insulink/src/request/request.dart';
import 'package:insulink/src/request/response_json.dart';

/// Mirrors the Google Health day archive (resting HR, sleep + stages, blood
/// hypnogram) to the user's backend account and pulls it back on sign-in,
/// like [SportSync]. [push] debounces a best-effort replace-all of the whole
/// archive (null context — the app always holds the complete list, so replace-all
/// keeps it correct); [pull] runs in the UI isolate on sign-in and merges the
/// account's days into local storage before the provider reloads.
///
/// An upload that does not land leaves a pending mark, and the service isolate's
/// tick sends the stored archive again ([retryPending]), so a night read while
/// offline still reaches the account without waiting for the next import.
class GoogleHealthSync {
  static Timer? _timer;
  static const _storage = FlutterSecureStorage();
  static const _pendingKey = 'google_health.upload_pending';

  void push(List<GoogleHealthDay> archive) {
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 3), () => send(archive));
  }

  /// Uploads [archive] now and records whether it landed.
  Future<bool> send(List<GoogleHealthDay> archive) async {
    await _storage.write(key: _pendingKey, value: 'true');
    final response = await Request.post(
      url: '/health/days/sync/',
      body: {
        'days': [for (final day in archive) day.toJson()],
      },
    ).send(null);
    if (!response.isApiSuccess) {
      return false;
    }
    await _storage.delete(key: _pendingKey);
    return true;
  }

  /// Sends the stored archive again when the last upload did not land.
  Future<void> retryPending() async {
    if (await _storage.read(key: _pendingKey) == null) {
      return;
    }
    await send(await const GoogleHealthHandoff().storedArchive());
  }

  /// Adopts the account's health days into local storage on sign-in. Merged, not
  /// clobbered, so the connected flag and any locally-newer days survive.
  Future<void> pull(BuildContext? context) async {
    final response = await Request.get(url: '/health/days/find/').send(context);
    final body = response.jsonObject;
    if (body == null) {
      return;
    }
    if (body['success'] != true || body['days'] is! List) {
      return;
    }
    await GoogleHealthState.mergePersisted([
      for (final day in body['days'] as List)
        GoogleHealthDay.fromJson((day as Map).cast()),
    ]);
  }
}
