import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:fc_native_video_thumbnail/fc_native_video_thumbnail.dart';
import 'package:fc_native_video_thumbnail/fc_native_video_thumbnail_platform_interface.dart';

/// A short video of the meal, recorded while the shutter is held, turned into
/// still frames for the estimate. Only the frames leave the phone, never the
/// video: the model reads images, and five JPEGs upload far faster than the
/// clip. Recording stops by itself after [longest] and calls [onLimit].
class MealClip {
  MealClip(this.camera, {required this.onLimit});

  static const Duration longest = Duration(seconds: 5);

  /// The longest side of a frame, the photo's 1080p; it keeps six frames under
  /// the API's 6 MB body cap.
  static const int frameSize = 1280;

  final CameraController camera;
  final void Function() onLimit;
  final Stopwatch _clock = Stopwatch();
  Future<void>? _started;
  Timer? _limit;

  /// Starts recording; [stop] waits for it, so a quick release is safe.
  void start() {
    _started = camera.startVideoRecording().then((_) {
      _clock.start();
      _limit = Timer(longest, onLimit);
    });
  }

  /// Stops recording and returns the frames spread over the clip, empty when
  /// the recording or the extraction failed. The video file is deleted.
  Future<List<Uint8List>> stop() async {
    _limit?.cancel();
    try {
      await _started;
      final video = await camera.stopVideoRecording();
      final frames = await _frames(video.path, _clock.elapsedMilliseconds);
      File(video.path).delete().ignore();
      return frames;
    } catch (_) {
      return const [];
    }
  }

  Future<List<Uint8List>> _frames(String path, int lengthMs) async {
    final thumbnails = FcNativeVideoThumbnail();
    final frames = <Uint8List>[];
    for (final atMs in ClipFrameTimes(lengthMs).times) {
      final frame = await thumbnails.saveThumbnailToBytes(
        srcFile: path,
        width: frameSize,
        height: frameSize,
        format: 'jpeg',
        quality: 85,
        at: FcVideoThumbnailTime(atMs, FcVideoThumbnailTimeUnit.milliseconds),
      );
      if (frame != null) {
        frames.add(frame);
      }
    }
    return frames;
  }
}

/// Where in a clip of [lengthMs] the [count] frames are taken: the middle of
/// equal slices, so neither the shaky start nor the release is a frame.
class ClipFrameTimes {
  const ClipFrameTimes(this.lengthMs, {this.count = 5});

  final int lengthMs;
  final int count;

  List<int> get times => [
    for (var slice = 0; slice < count; slice++)
      (lengthMs * (slice + 0.5) / count).round(),
  ];
}
