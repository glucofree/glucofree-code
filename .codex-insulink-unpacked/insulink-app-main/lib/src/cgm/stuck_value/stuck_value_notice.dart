import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:provider/provider.dart';

import '../../base/notice_banner.dart';
import '../../localization/locale_text.dart';
import '../../localization/locales.dart';
import '../../profile/glucose/profile_glucose_state.dart';
import '../../theme/insulink_theme.dart';
import 'stuck_value_detector.dart';

/// The overview and sensor page warning that the sensor keeps repeating one value
/// (`docs/STUCK_SENSOR.md`). Standing, not dismissible: it states what is true
/// now and leaves with the next reading that differs.
class StuckValueNotice extends StatelessWidget {
  const StuckValueNotice({super.key, required this.run});

  final StuckValueRun run;

  @override
  Widget build(BuildContext context) {
    return NoticeBanner(
      icon: PhosphorIconsBold.warning,
      tone: NoticeTone.danger,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: [
          LocaleText(
            'sensor.stuck_value.title',
            style: InkText.label.copyWith(
              fontWeight: FontWeight.w700,
              color: context.ink.text,
            ),
          ),
          Text(
            _body(context),
            style: InkText.caption.copyWith(color: context.ink.muted),
          ),
        ],
      ),
    );
  }

  /// "Exactly 123 mg/dL for 45 min…" in the user's unit.
  String _body(BuildContext context) {
    final glucose = context.watch<ProfileGlucoseState>();
    return Locales.string(
      context,
      'sensor.stuck_value.body',
      params: [glucose.formatWithUnit(run.mgdl), run.spanLabel],
    );
  }
}
