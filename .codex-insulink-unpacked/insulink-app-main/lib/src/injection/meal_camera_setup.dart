import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:insulink/src/injection/meal_camera_page.dart';
import 'package:insulink/src/injection/meal_camera_zoom.dart';

/// The meal camera's live picture: the back camera, opened slightly zoomed out
/// ([CameraZoom.start]) so a plate fits without leaning over it, the swipe
/// zoom and the torch. Mixed into the page's state, which decides what the
/// photos lead to.
///
/// The capture runs at [ResolutionPreset.veryHigh] (1080p): at 720p the crust
/// edges of stacked toast blurred into one and the model counted too few
/// slices. The JPEG stays well under the server's 2 MB cap.
mixin MealCameraSetup on State<MealCameraPage> {
  CameraController? camera;
  CameraZoom? zoom;
  bool torch = false;

  /// Opens the camera; no camera, or the permission refused, calls [onFailure].
  Future<void> openCamera({required Future<void> Function() onFailure}) async {
    try {
      final opened = CameraController(
        await _backCamera(),
        ResolutionPreset.veryHigh,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await opened.initialize();
      final startZoom = await _startZoom(opened);
      if (!mounted) {
        return await opened.dispose();
      }
      setState(() {
        camera = opened;
        zoom = startZoom;
      });
    } catch (_) {
      await onFailure();
    }
  }

  /// Moves [opened] to [CameraZoom.start] and returns the range it can swipe in.
  Future<CameraZoom> _startZoom(CameraController opened) async {
    final startZoom = CameraZoom.start(
      min: await opened.getMinZoomLevel(),
      max: await opened.getMaxZoomLevel(),
    );
    await opened.setZoomLevel(startZoom.level);
    return startZoom;
  }

  /// A swipe up zooms in, down zooms out. The camera is not awaited: drag
  /// updates arrive faster than it answers, and the next one supersedes it.
  void swipeZoom(DragUpdateDetails details) {
    final swiped = zoom?.swiped(details.delta.dy);
    if (swiped == null) {
      return;
    }
    setState(() => zoom = swiped);
    camera?.setZoomLevel(swiped.level).ignore();
  }

  /// The back camera, else whichever there is. Throws when there is none.
  Future<CameraDescription> _backCamera() async {
    final cameras = await availableCameras();
    return cameras.firstWhere(
      (described) => described.lensDirection == CameraLensDirection.back,
      orElse: () => cameras.first,
    );
  }

  Future<void> toggleTorch() async {
    final next = !torch;
    await camera?.setFlashMode(next ? FlashMode.torch : FlashMode.off);
    setState(() => torch = next);
  }

  /// Switches the torch off without waiting: the picture it lit is gone.
  void torchOff() {
    torch = false;
    camera?.setFlashMode(FlashMode.off).ignore();
  }
}
