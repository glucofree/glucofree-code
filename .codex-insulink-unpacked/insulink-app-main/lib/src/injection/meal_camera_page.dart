import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:insulink/src/base/ink_dialog.dart';
import 'package:insulink/src/injection/meal_analysing_label.dart';
import 'package:insulink/src/injection/meal_analysing_overlay.dart';
import 'package:insulink/src/injection/meal_analysis_progress.dart';
import 'package:insulink/src/injection/meal_camera_parts.dart';
import 'package:insulink/src/injection/meal_camera_setup.dart';
import 'package:insulink/src/injection/meal_clip.dart';
import 'package:insulink/src/injection/photo_estimate.dart';
import 'package:insulink/src/injection/photo_estimate_limit.dart';
import 'package:insulink/src/injection/photo_estimate_run.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

/// Opens the meal camera and returns the estimate of the photos taken there,
/// or null when the user backed out.
Future<PhotoEstimate?> photographMeal(BuildContext context) {
  return Navigator.of(context).push<PhotoEstimate>(
    MaterialPageRoute(builder: (_) => const MealCameraPage()),
  );
}

/// Full-screen camera for the bolus calculator, in the barcode scanner's look:
/// the live picture, close and torch at the top, a round shutter at the foot
/// ([MealCameraSetup] opens it, zoom and light included).
///
/// A tap on the shutter takes one photo. Holding it records a short video
/// ([MealClip]) whose frames go to the server instead, so the model sees the
/// plate from several angles. The photo or the frames then stay on screen under [MealAnalysingOverlay] while the server
/// estimates them, with the upload and the expected time in the foot
/// ([MealAnalysisProgress]). A failed estimate, or one that saw no food, says
/// so and hands back the live picture. The estimate itself runs in a service
/// isolate where one can take it ([PhotoEstimateRun]), which also records the
/// meal for the missing-bolus warning. "New photo" calls the estimate off,
/// and so does leaving the page ([PhotoEstimateRun]), so the server stops.
///
/// With [next] it is the first step of the bolus flow: a "manual" button sits
/// under the shutter, and the estimate, or null for the manual choice or a
/// camera that would not open, replaces the camera with the page [next] builds.
class MealCameraPage extends StatefulWidget {
  const MealCameraPage({super.key, this.next});

  /// The page a photo or the manual choice leads to. Null pops the estimate
  /// back to whoever pushed the camera instead.
  final Widget Function(PhotoEstimate? estimate)? next;

  @override
  State<MealCameraPage> createState() => _MealCameraPageState();
}

class _MealCameraPageState extends State<MealCameraPage> with MealCameraSetup {
  final List<Uint8List> _photos = [];
  MealAnalysisProgress? _progress;
  PhotoEstimateRun? _run;
  bool _shooting = false;

  /// The video while the shutter is held, until its frames are out.
  MealClip? _clip;

  @override
  void initState() {
    super.initState();
    openCamera(
      onFailure: () => _fail('injection.photo.no_camera', leave: true),
    );
  }

  @override
  void dispose() {
    _run?.cancel();
    _progress?.dispose();
    camera?.dispose();
    super.dispose();
  }

  /// Takes the photo and asks the server about it.
  Future<void> _shutter() async {
    final photo = await _takePhoto();
    if (photo == null) {
      return;
    }
    _photos.add(photo);
    await _analyse();
  }

  /// Starts the video when the shutter is held.
  void _startClip() {
    final current = camera;
    if (current == null || _shooting || _clip != null) {
      return;
    }
    HapticFeedback.mediumImpact().ignore();
    setState(() => _clip = MealClip(current, onLimit: _endClip)..start());
  }

  /// Ends the video on release or at [MealClip.longest] and analyses its
  /// frames; none says the estimate failed.
  Future<void> _endClip() async {
    final clip = _clip;
    if (clip == null || _shooting) {
      return;
    }
    _shooting = true;
    HapticFeedback.mediumImpact().ignore();
    final frames = await clip.stop();
    _shooting = false;
    if (!mounted) {
      return;
    }
    setState(() => _clip = null);
    if (frames.isEmpty) {
      await _fail('injection.photo.failed');
      return;
    }
    _photos.addAll(frames);
    await _analyse();
  }

  /// One shot with a short tick in the hand; null while one is already being
  /// taken or the page left.
  Future<Uint8List?> _takePhoto() async {
    final current = camera;
    if (current == null || _shooting) {
      return null;
    }
    _shooting = true;
    try {
      final photo = await (await current.takePicture()).readAsBytes();
      HapticFeedback.mediumImpact().ignore();
      return mounted ? photo : null;
    } finally {
      _shooting = false;
    }
  }

  /// Freezes the photos on screen, switches the torch off and asks the server.
  Future<void> _analyse() async {
    final progress = MealAnalysisProgress()..start(context);
    final run = PhotoEstimateRun();
    setState(() {
      _progress = progress;
      _run = run;
    });
    torchOff();
    try {
      final estimate = await run.result(
        context,
        List.of(_photos),
        onUploadProgress: progress.onUploaded,
      );
      await _answer(run, estimate);
    } on PhotoEstimateLimit catch (limit) {
      if (mounted && !run.cancelled) {
        await _fail(
          'injection.photo.limit',
          message: limit.resetText(context),
          leave: widget.next != null,
        );
      }
    }
  }

  /// Hands a found meal on, or says why there is none.
  Future<void> _answer(PhotoEstimateRun run, PhotoEstimate? estimate) async {
    if (!mounted || run.cancelled) {
      return;
    }
    if (estimate == null || !estimate.hasFood) {
      _fail(
        estimate == null ? 'injection.photo.failed' : 'injection.photo.no_food',
        leave: estimate == null && widget.next != null,
      );
      return;
    }
    _finish(estimate);
  }

  /// Calls the running estimate off and goes back to the live picture.
  void _retake() {
    _run?.cancel();
    _progress?.dispose();
    setState(() {
      _photos.clear();
      _progress = null;
      _run = null;
    });
  }

  /// Hands [estimate] on: to the [MealCameraPage.next] page in place of the
  /// camera, else back to the caller.
  void _finish(PhotoEstimate? estimate) {
    final next = widget.next;
    if (next == null) {
      Navigator.of(context).pop(estimate);
      return;
    }
    Navigator.of(
      context,
    ).pushReplacement(MaterialPageRoute(builder: (_) => next(estimate)));
  }

  /// Says what went wrong, with an optional resolved [message] under it, then
  /// either leaves or goes back to the live picture once the dialog is closed.
  /// A failed or limited estimate in the bolus flow leaves to manual entry, as
  /// another photo would most likely fail the same way.
  Future<void> _fail(
    String messageKey, {
    bool leave = false,
    String? message,
  }) async {
    if (!mounted) {
      return;
    }
    await InkDialog(
      icon: PhosphorIconsBold.warningCircle,
      tone: InkDialogTone.danger,
      titleKey: messageKey,
      content: message == null
          ? null
          : Text(message, textAlign: TextAlign.center),
    ).show(context);
    if (!mounted) {
      return;
    }
    if (leave) {
      return _finish(null);
    }
    _retake();
  }

  @override
  Widget build(BuildContext context) {
    final progress = _progress;
    final analysing = progress != null;
    return MealCameraFrame(
      zoomLabel: analysing ? null : zoom?.label,
      torch: torch,
      onTorch: camera == null || analysing ? null : toggleTorch,
      onShutter: camera == null || analysing ? null : _shutter,
      onHoldStart: camera == null || analysing ? null : _startClip,
      onHoldEnd: _endClip,
      recording: _clip != null,
      onManual: widget.next == null || _photos.isNotEmpty
          ? null
          : () => _finish(null),
      onRetake: analysing ? _retake : null,
      status: analysing ? MealAnalysingLabel(progress: progress) : null,
      picture: analysing
          ? MealAnalysingOverlay(photos: _photos, progress: progress)
          : _live(),
    );
  }

  Widget _live() {
    final current = camera;
    if (current == null) {
      return const SizedBox.shrink();
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: swipeZoom,
      child: MealCameraPreview(camera: current),
    );
  }
}
