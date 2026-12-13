import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Whether the user agreed, on this phone, that asking for AI suggestions sends
/// their settings and glucose statistics through their Insulink server to
/// Anthropic. Off until confirmed, and deliberately not synced: consent is
/// given where the button is pressed.
class AiConsent {
  const AiConsent([this._storage = const FlutterSecureStorage()]);

  static const storageKey = 'ai_suggestions_consent';

  final FlutterSecureStorage _storage;

  Future<bool> load() async => await _storage.read(key: storageKey) == 'true';

  Future<void> save(bool granted) =>
      _storage.write(key: storageKey, value: '$granted');
}
