import 'dart:math' as math;
import 'dart:typed_data';

import 'package:http/http.dart';

/// A POST whose body goes to the connection in [_chunkBytes] pieces, as the
/// connection asks for them, telling [onProgress] the share already handed
/// over. The client stops asking while the socket is full, so the share follows
/// what really left the phone rather than what was queued. An [Abortable], so
/// [abortTrigger] drops it like any other request.
class UploadProgressRequest extends BaseRequest with Abortable {
  UploadProgressRequest(
    Uri url,
    this._body, {
    required this.onProgress,
    this.abortTrigger,
  }) : super('POST', url) {
    contentLength = _body.length;
  }

  static const _chunkBytes = 32 * 1024;

  final Uint8List _body;

  /// The share of the body sent, from 0 to 1.
  final void Function(double sent) onProgress;

  @override
  final Future<void>? abortTrigger;

  @override
  ByteStream finalize() {
    super.finalize();
    return ByteStream(_chunks());
  }

  /// Each piece is reported once the connection asks for the next one, that is
  /// once it took this one.
  Stream<List<int>> _chunks() async* {
    for (var offset = 0; offset < _body.length; offset += _chunkBytes) {
      final end = math.min(offset + _chunkBytes, _body.length);
      yield Uint8List.sublistView(_body, offset, end);
      onProgress(end / _body.length);
    }
  }
}
