// SPDX-License-Identifier: GPL-3.0-only

import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:cgm_ble/cgm_ble.dart';
import 'package:pointycastle/export.dart';

import 'dexcom_g7_jpake.dart';

const _g7Service = 'f8083532-849e-531c-c594-30f1f86a4ea5';
const _g7Control = 'f8083534-849e-531c-c594-30f1f86a4ea5';
const _g7Auth = 'f8083535-849e-531c-c594-30f1f86a4ea5';
const _g7Jpake = 'f8083538-849e-531c-c594-30f1f86a4ea5';

class DexcomG7Credentials {
  const DexcomG7Credentials({
    required this.displayCertificates,
    required this.displayPrivateKey,
  });

  final List<Uint8List> displayCertificates;
  final Uint8List displayPrivateKey;
}

/// Performs the first-pair G7 authentication over an already connected BLE
/// link. The caller owns scanning, sensor selection, lifecycle and glucose
/// packet decoding. Credentials are supplied by the app; they are never logged.
class DexcomG7AuthSession {
  DexcomG7AuthSession({
    required BleConnection connection,
    required this.pairingCode,
    required this.credentials,
    this.onStatus,
    this.timeout = const Duration(seconds: 12),
  }) : _connection = connection;

  final BleConnection _connection;
  final String pairingCode;
  final DexcomG7Credentials credentials;
  final void Function(String status)? onStatus;
  final Duration timeout;
  final _ByteQueue _jpakeBytes = _ByteQueue();
  final _AuthQueue _authMessages = _AuthQueue();
  final List<StreamSubscription<List<int>>> _subscriptions = [];
  final _random = Random.secure();
  late final DexcomG7Jpake _jpake = DexcomG7Jpake(pairingCode);
  BleCharacteristicRef? _auth;
  BleCharacteristicRef? _jpakeCharacteristic;
  bool _closed = false;

  Future<Uint8List> authenticate() async {
    _validateCredentials();
    final services = await _connection.discoverServices().timeout(timeout);
    final service = services.where((item) => item.uuid.toLowerCase() == _g7Service);
    final characteristics = service.expand((item) => item.characteristics);
    for (final characteristic in characteristics) {
      switch (characteristic.characteristicUuid.toLowerCase()) {
        case _g7Auth:
          _auth = characteristic;
          break;
        case _g7Jpake:
          _jpakeCharacteristic = characteristic;
          break;
      }
    }
    final auth = _auth ?? (throw StateError('Dexcom G7 authentication characteristic not found'));
    final jpake = _jpakeCharacteristic ??
        (throw StateError('Dexcom G7 J-PAKE characteristic not found'));

    _subscriptions.add(_connection.notifications(auth).listen(_authMessages.add));
    _subscriptions.add(_connection.notifications(jpake).listen(_jpakeBytes.add));
    await _connection.setNotify(jpake, true);
    await _connection.setNotify(auth, true);

    _status('Scambio crittografico con il sensore…');
    for (var round = 0; round < 3; round++) {
      await _writeAuth([0x0a, round]);
      final sensorPayload = await _jpakeBytes.take(160).timeout(timeout);
      final verified = switch (round) {
        0 => _jpake.setSensorRound1(sensorPayload),
        1 => _jpake.setSensorRound2(sensorPayload),
        _ => true,
      };
      if (!verified) {
        throw const FormatException('La prova crittografica del sensore non è valida');
      }
      final ownPayload = switch (round) {
        0 => _jpake.round1Payload(),
        1 => _jpake.round2Payload(),
        _ => _jpake.round3Payload(),
      };
      await _writeBulk(jpake, ownPayload);
      if (round == 2) _jpake.setSensorRound3(sensorPayload);
    }

    _status('Conferma della chiave…');
    final nonce = _randomBytes(8);
    final replyFuture = _authMessages.take(0x03).timeout(timeout);
    await _writeAuth([0x02, ...nonce, 0x02]);
    final reply = await replyFuture;
    if (reply.length < 17 || !_same(_jpake.aes8(nonce), reply.sublist(1, 9))) {
      throw const FormatException('Conferma della chiave Dexcom non riuscita');
    }
    final statusFuture = _authMessages.take(0x05).timeout(timeout);
    await _writeAuth([0x04, ..._jpake.aes8(reply.sublist(9, 17))]);
    final status = await statusFuture;
    if (status.length < 3 || status[1] != 1) {
      throw const FormatException('Il sensore ha rifiutato l’autenticazione');
    }
    if (status[2] == 1) {
      _status('Sensore già associato: autenticazione completata.');
      return _jpake.sessionKey;
    }

    await _exchangeCertificates(jpake);
    await _provePossession(jpake);
    _status('Richiesta associazione Bluetooth…');
    await _writeAuth([0x06, 0x19]);
    await _connection.ensureBonded().timeout(const Duration(seconds: 30));
    return _jpake.sessionKey;
  }

  Future<void> _exchangeCertificates(BleCharacteristicRef bulk) async {
    for (var index = 0; index < credentials.displayCertificates.length; index++) {
      final certificate = credentials.displayCertificates[index];
      final incomingHeader = _authMessages.take(0x0b).timeout(timeout);
      await _writeAuth([
        0x0b,
        index,
        certificate.length & 0xff,
        (certificate.length >> 8) & 0xff,
        (certificate.length >> 16) & 0xff,
        (certificate.length >> 24) & 0xff,
      ]);
      final header = await incomingHeader;
      if (header.length < 5) throw const FormatException('Intestazione certificato G7 incompleta');
      final sensorLength = header[3] | (header[4] << 8);
      if (sensorLength <= 0 || sensorLength > 16 * 1024) {
        throw const FormatException('Lunghezza certificato G7 non valida');
      }
      await _jpakeBytes.take(sensorLength).timeout(timeout);
      await _writeBulk(bulk, certificate);
    }
  }

  Future<void> _provePossession(BleCharacteristicRef bulk) async {
    final challengeFuture = _authMessages.take(0x0c).timeout(timeout);
    await _writeAuth([0x0c, ..._randomBytes(16)]);
    final challenge = await challengeFuture;
    if (challenge.length < 18) throw const FormatException('Challenge G7 incompleta');
    final signature = _signChallenge(challenge, credentials.displayPrivateKey);
    await _writeBulk(bulk, signature);
    await _writeAuth([0x0d, 0x00, 0x02]);
  }

  Future<void> _writeAuth(List<int> value) async {
    final auth = _auth!;
    await _connection.write(auth, value);
  }

  Future<void> _writeBulk(BleCharacteristicRef characteristic, List<int> value) async {
    for (var offset = 0; offset < value.length; offset += 20) {
      final end = min(offset + 20, value.length);
      await _connection.write(
        characteristic,
        value.sublist(offset, end),
        withoutResponse: true,
      );
      if (end < value.length) await Future<void>.delayed(const Duration(milliseconds: 40));
    }
  }

  Uint8List _signChallenge(List<int> challenge, Uint8List privateKey) {
    if (privateKey.length != 32) throw const FormatException('Chiave display G7 non valida');
    final domain = ECCurve_secp256r1();
    final digest = SHA256Digest().process(Uint8List.fromList(challenge.sublist(2, 18)));
    final signer = ECDSASigner()
      ..init(
        true,
        ParametersWithRandom(
          PrivateKeyParameter(ECPrivateKey(_integer(privateKey), domain)),
          _secureRandom(),
        ),
      );
    final signature = signer.generateSignature(digest) as ECSignature;
    return Uint8List.fromList([
      ..._fixed(signature.r, 32),
      ..._fixed(signature.s, 32),
    ]);
  }

  SecureRandom _secureRandom() {
    final secure = FortunaRandom();
    secure.seed(KeyParameter(_randomBytes(32)));
    return secure;
  }

  Uint8List _randomBytes(int length) => Uint8List.fromList(
    List<int>.generate(length, (_) => _random.nextInt(256)),
  );

  void _validateCredentials() {
    if (!RegExp(r'^\d{4}$').hasMatch(pairingCode)) {
      throw ArgumentError('Il codice di pairing G7 deve avere quattro cifre');
    }
    if (credentials.displayCertificates.length != 2 ||
        credentials.displayCertificates.any((certificate) => certificate.isEmpty) ||
        credentials.displayPrivateKey.length != 32) {
      throw const FormatException('Materiale di pairing Dexcom G7 incompleto');
    }
  }

  void _status(String message) => onStatus?.call(message);

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _jpakeBytes.close();
    _authMessages.close();
  }

  static BigInt _integer(List<int> bytes) => bytes.fold<BigInt>(
    BigInt.zero,
    (value, byte) => (value << 8) | BigInt.from(byte),
  );

  static Uint8List _fixed(BigInt value, int length) {
    final hex = value.toUnsigned(length * 8).toRadixString(16).padLeft(length * 2, '0');
    return Uint8List.fromList([
      for (var index = 0; index < length; index++)
        int.parse(hex.substring(index * 2, index * 2 + 2), radix: 16),
    ]);
  }

  static bool _same(List<int> first, List<int> second) {
    if (first.length != second.length) return false;
    var difference = 0;
    for (var index = 0; index < first.length; index++) {
      difference |= first[index] ^ second[index];
    }
    return difference == 0;
  }
}

class _ByteQueue {
  final List<int> _bytes = [];
  bool _closed = false;

  void add(List<int> bytes) {
    if (_closed) return;
    _bytes.addAll(bytes);
    _flush();
  }

  Future<Uint8List> take(int count) {
    if (_closed) return Future.error(StateError('G7 stream closed'));
    if (_bytes.length >= count) {
      final result = Uint8List.fromList(_bytes.sublist(0, count));
      _bytes.removeRange(0, count);
      return Future.value(result);
    }
    final completer = Completer<Uint8List>();
    _flush();
    _needed[count] = completer;
    return completer.future;
  }

  final Map<int, Completer<Uint8List>> _needed = {};

  void _flush() {
    for (final entry in _needed.entries.toList()) {
      if (_bytes.length < entry.key) continue;
      final result = Uint8List.fromList(_bytes.take(entry.key).toList());
      _bytes.removeRange(0, entry.key);
      _needed.remove(entry.key);
      if (!entry.value.isCompleted) entry.value.complete(result);
    }
  }

  void close() {
    _closed = true;
    for (final waiter in _needed.values) {
      if (!waiter.isCompleted) waiter.completeError(StateError('G7 stream closed'));
    }
    _needed.clear();
  }
}

class _AuthQueue {
  final List<List<int>> _messages = [];
  final List<({int opcode, Completer<List<int>> completer})> _waiters = [];
  bool _closed = false;

  void add(List<int> message) {
    if (_closed || message.isEmpty) return;
    final index = _waiters.indexWhere((waiter) => waiter.opcode == message.first);
    if (index >= 0) {
      final waiter = _waiters.removeAt(index);
      if (!waiter.completer.isCompleted) waiter.completer.complete(List<int>.from(message));
    } else {
      _messages.add(List<int>.from(message));
    }
  }

  Future<List<int>> take(int opcode) {
    if (_closed) return Future.error(StateError('G7 auth stream closed'));
    final index = _messages.indexWhere((message) => message.first == opcode);
    if (index >= 0) return Future.value(_messages.removeAt(index));
    final completer = Completer<List<int>>();
    _waiters.add((opcode: opcode, completer: completer));
    return completer.future;
  }

  void close() {
    _closed = true;
    for (final waiter in _waiters) {
      if (!waiter.completer.isCompleted) {
        waiter.completer.completeError(StateError('G7 auth stream closed'));
      }
    }
    _waiters.clear();
  }
}
