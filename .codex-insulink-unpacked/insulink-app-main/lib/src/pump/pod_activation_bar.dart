import 'package:flutter/material.dart';
import 'package:insulink/src/theme/insulink_theme.dart';

/// The one bar the activation wizard draws: a pill in the accent on the soft
/// accent track, so priming filling up and the running page counting down read
/// as the same instrument. [value] null runs it without a figure.
class PodActivationBar extends StatelessWidget {
  const PodActivationBar({super.key, required this.value});

  final double? value;

  static const double _height = 6;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(_height / 2),
      child: LinearProgressIndicator(
        value: value,
        minHeight: _height,
        color: context.ink.accent,
        backgroundColor: context.ink.accentSoft,
      ),
    );
  }
}
