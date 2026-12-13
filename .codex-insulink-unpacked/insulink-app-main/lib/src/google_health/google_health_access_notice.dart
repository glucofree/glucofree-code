import 'package:flutter/material.dart';
import 'package:insulink/src/base/notice_banner.dart';
import 'package:insulink/src/google_health/google_health_importer.dart';
import 'package:insulink/src/google_health/google_health_state.dart';
import 'package:insulink/src/localization/locale_text.dart';
import 'package:insulink/src/theme/insulink_theme.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

/// What keeps Google Health from updating while it is connected, as a standing
/// notice above the values it affects: a permission withdrawn in Health
/// Connect (danger, the values have stopped), or background reads not allowed
/// (warning, the values only update with the app open). One at a time, the
/// withdrawn permission first. Its pill asks again, through the same prompt
/// as connecting. Nothing when access is complete.
class GoogleHealthAccessNotice extends StatelessWidget {
  const GoogleHealthAccessNotice({super.key, required this.health});

  final GoogleHealthState health;

  /// The withdrawn permission, Health Connect gone, or the background grant.
  String _textKey() => switch (health.connectFailure) {
    null => 'google_health.access.background',
    GoogleHealthImportResult.denied => 'google_health.access.denied',
    _ => 'google_health.unavailable',
  };

  @override
  Widget build(BuildContext context) {
    final denied = health.connectFailure != null;
    if (!denied && !health.backgroundAccessMissing) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: InkSpace.tileGap),
      child: NoticeBanner(
        icon: denied
            ? PhosphorIconsFill.warningCircle
            : PhosphorIconsFill.moonStars,
        tone: denied ? NoticeTone.danger : NoticeTone.warning,
        actionLabelKey: 'google_health.access.allow',
        onAction: health.busy ? null : () => health.connect(),
        child: LocaleText(
          _textKey(),
          style: InkText.label.copyWith(color: context.ink.text),
        ),
      ),
    );
  }
}
