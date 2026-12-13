import 'dart:async';

import 'package:flutter/material.dart';
import 'package:insulink/src/base/action_buttons.dart';
import 'package:insulink/src/localization/locales.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

/// While the model works: a bar that fills over the expected two minutes, the
/// seconds so far, and a way to call it off.
class AiProgress extends StatefulWidget {
  const AiProgress({super.key, required this.onCancel});

  /// What the bar fills toward; the server stops the model at this point.
  static const expected = Duration(minutes: 2);

  final VoidCallback onCancel;

  @override
  State<AiProgress> createState() => _AiProgressState();
}

class _AiProgressState extends State<AiProgress> {
  final Stopwatch _watch = Stopwatch()..start();
  late final Timer _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(
      const Duration(seconds: 1),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final seconds = _watch.elapsed.inSeconds;
    final share = seconds / AiProgress.expected.inSeconds;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: share.clamp(0.02, 0.95),
            minHeight: 6,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          Locales.string(
            context,
            'profile.suggestions.ai.progress',
            params: ['$seconds'],
          ),
          style: TextStyle(
            fontSize: 13,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 10),
        SecondaryActionButton(
          labelKey: 'profile.suggestions.ai.cancel',
          icon: PhosphorIconsBold.x,
          onPressed: widget.onCancel,
        ),
      ],
    );
  }
}
