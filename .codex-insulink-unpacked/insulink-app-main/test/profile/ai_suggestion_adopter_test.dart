import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/profile/basal/basal_profile.dart';
import 'package:insulink/src/profile/basal/profile_basal_state.dart';
import 'package:insulink/src/profile/bolus/factor_schedule.dart';
import 'package:insulink/src/profile/bolus/profile_bolus_state.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestion_adopter.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestion_check.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestion_reply.dart';

import '../support/secure_storage_mock.dart';

/// Adopting an AI suggestion scales only its stretch of the day.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  CheckedAiSuggestion checked(String setting, String? proposed) => (
    suggestion: AiSuggestion(
      setting: setting,
      block: 'morning',
      current: '12',
      proposed: proposed ?? '',
      reason: '',
    ),
    current: '12',
    proposed: proposed,
    noteKey: null,
  );

  ProfileBolusState bolus() => ProfileBolusState(
    correctionSchedule: FactorSchedule.flat(40),
    carbSchedule: FactorSchedule.flat(12),
    maxBolus: 10,
    insulinDurationH: 4,
  );

  ProfileBasalState basal() =>
      ProfileBasalState([BasalProfile.initial('Standard')], 0);

  test('basal scales its stretch on the pod grid', () async {
    installSecureStorageMock();
    final state = basal();
    await AiSuggestionAdopter(
      bolus: bolus(),
      basal: state,
    ).adopt(checked('basal', '13.2'));
    expect(state.active.rates[8], closeTo(1.1, 0.001));
    expect(state.active.rates[20], 1.0);
  });

  test('a whole profile takes every stretch at once', () async {
    installSecureStorageMock();
    final state = bolus();
    final adopter = AiSuggestionAdopter(bolus: state, basal: basal());
    final evening = (
      suggestion: AiSuggestion(
        setting: 'carb_ratio',
        block: 'evening',
        current: '12',
        proposed: '11',
        reason: '',
      ),
      current: '12',
      proposed: '11',
      noteKey: null,
    );
    final all = [checked('carb_ratio', '10'), evening];
    final preview = adopter.hourlyAfter('carb_ratio', all);
    expect(preview[8], 10);
    expect(preview[20], 11);
    expect(preview[13], 12);
    await adopter.adoptAll(all);
    expect(state.carbSchedule.values[20], 11);
    expect(state.carbSchedule.values[8], 10);
  });

  test('a carb ratio moves only the morning hours', () async {
    installSecureStorageMock();
    final state = bolus();
    await AiSuggestionAdopter(
      bolus: state,
      basal: basal(),
    ).adopt(checked('carb_ratio', '10'));
    expect(state.carbSchedule.values[8], 10);
    expect(state.carbSchedule.values[20], 12);
  });

  test('target and a held back number are not adoptable', () {
    final adopter = AiSuggestionAdopter(bolus: bolus(), basal: basal());
    expect(adopter.canAdopt(checked('target', '1')), isFalse);
    expect(adopter.canAdopt(checked('carb_ratio', null)), isFalse);
    expect(adopter.canAdopt(checked('correction_factor', '36')), isTrue);
  });
}
