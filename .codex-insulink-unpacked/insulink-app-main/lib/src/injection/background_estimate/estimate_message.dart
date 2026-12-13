import 'dart:convert';

import 'package:insulink/src/injection/photo_estimate.dart';
import 'package:insulink/src/injection/photo_estimate_limit.dart';

/// The messages a service isolate sends the UI about one estimate run, built
/// and read in one place so both sides agree: `{t, run_id, sent}` while
/// uploading, then once `{t, run_id, reply}` with the server's JSON as text (a
/// nested map would come out of the channel untyped), or `limit_resets_at`
/// (epoch ms, 0 when unknown) for a usage limit.
class EstimateMessage {
  const EstimateMessage(this.runId);

  static const uploadType = 'estimate_upload';
  static const doneType = 'estimate_done';

  final String runId;

  Map<String, Object?> upload(double sent) => {
    't': uploadType,
    'run_id': runId,
    'sent': sent,
  };

  Map<String, Object?> done(Map<String, dynamic>? reply) => {
    't': doneType,
    'run_id': runId,
    'reply': reply == null ? null : jsonEncode(reply),
  };

  Map<String, Object?> limited(PhotoEstimateLimit limit) => {
    't': doneType,
    'run_id': runId,
    'limit_resets_at': limit.resetsAt?.millisecondsSinceEpoch ?? 0,
  };

  /// Whether [data] is about this run and of [type].
  bool matches(Object data, String type) =>
      data is Map && data['run_id'] == runId && data['t'] == type;

  /// The share sent in an upload message.
  double sentOf(Map<Object?, Object?> data) => (data['sent'] as num).toDouble();

  /// The estimate in a done message; null for none. Throws the usage limit
  /// like [PhotoEstimate.request].
  PhotoEstimate? estimateOf(Map<Object?, Object?>? data) {
    final resetsAt = data?['limit_resets_at'];
    if (resetsAt is int) {
      throw PhotoEstimateLimit(
        resetsAt == 0 ? null : DateTime.fromMillisecondsSinceEpoch(resetsAt),
      );
    }
    final reply = data?['reply'];
    if (reply is! String) {
      return null;
    }
    return PhotoEstimate.fromJson(jsonDecode(reply) as Map<String, dynamic>);
  }
}
