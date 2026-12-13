import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/request/upload_progress_request.dart';

/// The body must leave in pieces that add up to the whole, with the reported
/// share rising to exactly 1 on the last piece.
void main() {
  test('reports the share sent per piece up to the whole body', () async {
    final shares = <double>[];
    final body = Uint8List(80 * 1024);
    final request = UploadProgressRequest(
      Uri.parse('https://example.org/upload'),
      body,
      onProgress: shares.add,
    );
    final pieces = await request.finalize().toList();
    expect(request.contentLength, body.length);
    expect(
      pieces.fold<int>(0, (sum, piece) => sum + piece.length),
      body.length,
    );
    expect(shares, [0.4, 0.8, 1.0]);
  });
}
