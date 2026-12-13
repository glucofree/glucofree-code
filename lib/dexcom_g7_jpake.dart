// SPDX-License-Identifier: GPL-3.0-only

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// Dexcom G7's EC-J-PAKE wire implementation, adapted from Juggluco's
/// `ecJPake.cpp` (GPL-3.0). It implements the three 160-byte round messages,
/// Schnorr proofs and AES key confirmation used by the direct BLE handshake.
///
/// Certificate exchange, the Dexcom display-key proof-of-possession, GATT
/// orchestration and glucose decoding are deliberately handled by the driver.
class DexcomG7Jpake {
  DexcomG7Jpake(String pairingCode)
    : _domain = ECCurve_secp256r1(),
      _pass = _scalarFromBytes(Uint8List.fromList(utf8.encode(pairingCode)));

  static const List<int> _partyClient = [0x63, 0x6c, 0x69, 0x65, 0x6e, 0x74];
  static const List<int> _partySensor = [0x37, 0x56, 0x27, 0x67, 0x56, 0x27];
  static final BigInt _round3Exponent = BigInt.parse(
    'fbc971b837e9491e45a4179ed33865c508a1e0a1d350f5af0f96370695fdc393',
    radix: 16,
  );

  final ECDomainParameters _domain;
  final BigInt _pass;
  final Random _random = Random.secure();
  late final BigInt _x1 = _randomScalar();
  late final BigInt _x2 = _randomScalar();
  ECPoint? _sensorG3;
  ECPoint? _sensorG4;
  Uint8List? _key;

  Uint8List round1Payload() => _cert(
    _domain.G,
    _multiply(_domain.G, _x1),
    _x1,
    _randomScalar(),
    _partyClient,
  );

  Uint8List round2Payload() => _cert(
    _domain.G,
    _multiply(_domain.G, _x2),
    _x2,
    _randomScalar(),
    _partyClient,
  );

  bool setSensorRound1(List<int> payload) {
    final cert = _parseCert(payload);
    final valid = _verify(cert, _domain.G, _partySensor);
    _sensorG3 = cert.$1;
    return valid;
  }

  bool setSensorRound2(List<int> payload) {
    final cert = _parseCert(payload);
    final valid = _verify(cert, _domain.G, _partySensor);
    _sensorG4 = cert.$1;
    return valid;
  }

  Uint8List round3Payload() {
    final g3 = _sensorG3 ?? (throw StateError('G7 round 1 not received'));
    final g4 = _sensorG4 ?? (throw StateError('G7 round 2 not received'));
    final x2s = (_x2 * _pass) % _domain.n;
    final base = _add(_add(_multiply(_domain.G, _x1), g3), g4);
    return _cert(
      base,
      _multiply(base, x2s),
      x2s,
      _round3Exponent,
      _partyClient,
    );
  }

  Uint8List setSensorRound3(List<int> payload) {
    final cert = _parseCert(payload);
    final g4 = _sensorG4 ?? (throw StateError('G7 round 2 not received'));
    final g3 = _sensorG3 ?? (throw StateError('G7 round 1 not received'));
    final sensorBase = _add(
      _add(g3, _multiply(_domain.G, _x1)),
      _multiply(_domain.G, _x2),
    );
    if (!_verify(cert, sensorBase, _partySensor)) {
      throw const FormatException('Dexcom G7 round-3 proof is invalid');
    }
    final x2s = (_x2 * _pass) % _domain.n;
    final point = _multiply(_subtract(cert.$1, _multiply(g4, x2s)), _x2);
    if (point.isInfinity) {
      throw const FormatException('Invalid G7 shared point');
    }
    final digest = _sha256(_xBytes(point));
    _key = Uint8List.fromList(digest.sublist(0, 16));
    return Uint8List.fromList(_key!);
  }

  Uint8List aes8(List<int> data) {
    final key = _key ?? (throw StateError('G7 key is not established'));
    if (data.length < 8) throw ArgumentError('G7 AES input must be 8 bytes');
    final block = Uint8List(16)
      ..setRange(0, 8, data)
      ..setRange(8, 16, data);
    final aes = AESEngine()..init(true, KeyParameter(key));
    final encrypted = Uint8List(16);
    aes.processBlock(block, 0, encrypted, 0);
    return Uint8List.fromList(encrypted.sublist(0, 8));
  }

  Uint8List get sessionKey => Uint8List.fromList(
    _key ?? (throw StateError('G7 key is not established')),
  );

  Uint8List _cert(
    ECPoint base,
    ECPoint publicKey,
    BigInt secret,
    BigInt nonce,
    List<int> party,
  ) {
    final commitment = _multiply(base, nonce);
    final challenge = _challenge(base, commitment, publicKey, party);
    final proof = (nonce - challenge * secret) % _domain.n;
    return Uint8List.fromList([
      ..._xy(publicKey),
      ..._xy(commitment),
      ..._fixed(proof, 32),
    ]);
  }

  (ECPoint, ECPoint, BigInt) _parseCert(List<int> bytes) {
    if (bytes.length != 160) {
      throw FormatException('G7 round must be 160 bytes, got ${bytes.length}');
    }
    final first = _domain.curve.decodePoint([4, ...bytes.sublist(0, 64)]);
    final second = _domain.curve.decodePoint([4, ...bytes.sublist(64, 128)]);
    if (first == null ||
        second == null ||
        first.isInfinity ||
        second.isInfinity) {
      throw const FormatException('Invalid G7 EC point');
    }
    final proof = _integer(bytes.sublist(128, 160));
    if (proof >= _domain.n) {
      throw const FormatException('Invalid G7 proof scalar');
    }
    return (first, second, proof);
  }

  bool _verify((ECPoint, ECPoint, BigInt) cert, ECPoint base, List<int> party) {
    final challenge = _challenge(base, cert.$2, cert.$1, party);
    return _add(_multiply(base, cert.$3), _multiply(cert.$1, challenge)) ==
        cert.$2;
  }

  BigInt _challenge(
    ECPoint first,
    ECPoint commitment,
    ECPoint publicKey,
    List<int> party,
  ) {
    final bytes = <int>[];
    for (final point in [first, commitment, publicKey]) {
      final encoded = point.getEncoded(false);
      bytes.addAll(_u32(encoded.length));
      bytes.addAll(encoded);
    }
    bytes.addAll(_u32(party.length));
    bytes.addAll(party);
    return _integer(_sha256(bytes)) % _domain.n;
  }

  BigInt _randomScalar() {
    while (true) {
      final bytes = Uint8List.fromList(
        List<int>.generate(32, (_) => _random.nextInt(256)),
      );
      final value = _integer(bytes);
      if (value > BigInt.zero && value < _domain.n) return value;
    }
  }

  static BigInt _scalarFromBytes(Uint8List bytes) {
    if (bytes.isEmpty || bytes.length > 32) {
      throw ArgumentError('G7 pairing code must contain 1–32 bytes');
    }
    return _integer(bytes);
  }

  static Uint8List _xy(ECPoint point) =>
      Uint8List.fromList(point.getEncoded(false).sublist(1));

  static Uint8List _xBytes(ECPoint point) =>
      Uint8List.fromList(point.getEncoded(false).sublist(1, 33));

  static BigInt _integer(List<int> bytes) => bytes.fold<BigInt>(
    BigInt.zero,
    (value, byte) => (value << 8) | BigInt.from(byte),
  );

  static Uint8List _fixed(BigInt value, int length) {
    final bytes = value
        .toUnsigned(length * 8)
        .toRadixString(16)
        .padLeft(length * 2, '0');
    return Uint8List.fromList([
      for (var index = 0; index < length; index++)
        int.parse(bytes.substring(index * 2, index * 2 + 2), radix: 16),
    ]);
  }

  static List<int> _u32(int value) => [
    (value >> 24) & 0xff,
    (value >> 16) & 0xff,
    (value >> 8) & 0xff,
    value & 0xff,
  ];

  static Uint8List _sha256(List<int> bytes) =>
      SHA256Digest().process(Uint8List.fromList(bytes));

  static ECPoint _multiply(ECPoint point, BigInt scalar) =>
      point * scalar ?? (throw StateError('Invalid G7 EC multiplication'));

  static ECPoint _add(ECPoint first, ECPoint second) =>
      first + second ?? (throw StateError('Invalid G7 EC addition'));

  static ECPoint _subtract(ECPoint first, ECPoint second) =>
      first - second ?? (throw StateError('Invalid G7 EC subtraction'));
}
