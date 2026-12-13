import 'dart:collection';

import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/nutrition/meal/meal.dart';
import 'package:insulink/src/profile/basal/basal_profile.dart';
import 'package:insulink/src/profile/basal/profile_basal_state.dart';
import 'package:insulink/src/profile/bolus/factor_schedule.dart';
import 'package:insulink/src/profile/bolus/profile_bolus_state.dart';
import 'package:insulink/src/profile/glucose/profile_glucose_state.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestion_check.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestion_client.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestion_reply.dart';
import 'package:insulink/src/profile/tuning/ai/ai_suggestion_request.dart';
import 'package:insulink/src/profile/tuning/tuning_sources.dart';

import '../support/http_mock.dart';
import '../support/secure_storage_mock.dart';

/// The AI suggestion request against the contract, and the client against a
/// fake server.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final start = DateTime(2026, 5, 4);

  TuningSources sources() {
    final archive = SplayTreeMap<int, int>();
    for (var step = 0; step < 7 * 24 * 12; step++) {
      final at = start.add(Duration(minutes: 2 + step * 5));
      archive[at.millisecondsSinceEpoch ~/ Duration.millisecondsPerMinute] =
          at.hour < 6 ? 60 : 140;
    }
    return TuningSources(
      archive: archive,
      meals: [
        Meal(
          time: start.add(const Duration(hours: 8)),
          carbs: 50,
          glucoseMgdl: 140,
          bolus: 5,
          entries: const [],
        ),
      ],
      automationExcessAt: (_) => 0,
      now: start.add(const Duration(days: 7)),
    );
  }

  Future<Map<String, Object>> body() async {
    installSecureStorageMock();
    return AiSuggestionRequest(
      sources: sources(),
      bolus: ProfileBolusState(
        correctionSchedule: FactorSchedule.flat(35),
        carbSchedule: FactorSchedule.flat(12),
        maxBolus: 10,
        insulinDurationH: 4,
      ),
      basal: ProfileBasalState([BasalProfile.initial('Standard')], 0),
      glucose: await ProfileGlucoseState.load(),
      locale: 'en',
    ).toJson();
  }

  test('the body carries every reading and meal of the window', () async {
    final raw = (await body())['raw']! as Map;
    final glucose = raw['glucose_mgdl']! as List;
    expect(glucose.whereType<int>().length, greaterThan(1000));
    expect(glucose.contains(60), isTrue);
    final meals = raw['meals']! as List;
    expect(meals.length, 1);
    expect((meals.first as Map)['carbs_g'], 50);
  });

  test(
    'the body carries settings, per-block stats and the suggestions',
    () async {
      final json = await body();
      final settings = json['settings']! as Map;
      expect(json['locale'], 'en');
      expect((settings['carb_ratio'] as List).length, 24);
      expect((settings['basal'] as List).length, 24);
      expect(settings['insulin_duration_h'], 4);
      final stats = json['stats']! as Map;
      expect(stats.keys, ['night', 'morning', 'midday', 'evening']);
      expect((stats['night'] as Map)['tbr'], 100.0);
      expect((stats['midday'] as Map)['tir'], 100.0);
      expect(((stats['morning'] as Map)['samples'] as Map)['meals'], 1);
      expect((json['deterministic']! as Map).keys, ['basal', 'factors']);
    },
  );

  test('the client reads the reply into advisory suggestions', () async {
    installSecureStorageMock()['authentication_token'] = 'token';
    final http = FakeHttp({
      '/settings/ai_suggestions': {
        'success': true,
        'summary': 'Mornings run high.',
        'suggestions': [
          {
            'setting': 'carb_ratio',
            'block': 'morning',
            'current': 12,
            'proposed': 10.5,
            'reason': 'Breakfast rises by 80 mg/dL.',
          },
        ],
      },
    });
    final outcome = await http.run(
      () => const HttpAiSuggestionClient().ask(null, {
        'locale': 'en',
      }, abortTrigger: Future<void>.delayed(const Duration(minutes: 5))),
    );
    expect(outcome.failure, isNull);
    expect(outcome.reply!.summary, 'Mornings run high.');
    final suggestion = outcome.reply!.suggestions.single;
    expect(suggestion.block, 'morning');
    expect(suggestion.current, '12');
    expect(suggestion.proposed, '10.5');
    expect(http.lastTo('/settings/ai_suggestions'), {'locale': 'en'});
  });

  Future<AiSuggestionFailure?> refusedWith(int code) async {
    installSecureStorageMock()['authentication_token'] = 'token';
    final http = FakeHttp({
      '/settings/ai_suggestions': {
        'success': false,
        'error': {'code': code},
      },
    });
    final outcome = await http.run(
      () => const HttpAiSuggestionClient().ask(null, {
        'locale': 'en',
      }, abortTrigger: Future<void>.delayed(const Duration(minutes: 5))),
    );
    expect(outcome.reply, isNull);
    return outcome.failure;
  }

  test('each api error code has its own failure', () async {
    expect(await refusedWith(1700), AiSuggestionFailure.invalid);
    expect(await refusedWith(1701), AiSuggestionFailure.unavailable);
    expect(await refusedWith(1702), AiSuggestionFailure.limit);
  });

  group('checked against the settings in use', () {
    final check = AiSuggestionCheck(
      bolus: ProfileBolusState(
        correctionSchedule: FactorSchedule.flat(40),
        carbSchedule: FactorSchedule.flat(12),
        maxBolus: 10,
        insulinDurationH: 4,
      ),
      basal: ProfileBasalState([BasalProfile.initial('Standard')], 0),
    );
    AiSuggestion carb(Object current, Object proposed) =>
        AiSuggestion.fromJson({
          'setting': 'carb_ratio',
          'block': 'morning',
          'current': current,
          'proposed': proposed,
          'reason': 'x',
        });

    test('a proposal within reach is shown as it came', () {
      final checked = check.check(carb(12, 11));
      expect(checked.current, '12');
      expect(checked.proposed, '11');
      expect(checked.noteKey, isNull);
    });

    test('a far proposal is held to 20 percent of the real value', () {
      final checked = check.check(carb(12, 6));
      expect(checked.proposed, '9.6');
      expect(checked.noteKey, contains('limited'));
    });

    test('a misread current keeps the change, applied to the real value', () {
      final checked = check.check(carb(20, 18));
      expect(checked.current, '12');
      expect(checked.proposed, '10.8');
      expect(checked.noteKey, contains('mismatch'));
    });

    test('an unknown block keeps only its reason', () {
      final checked = check.check(
        AiSuggestion.fromJson({
          'setting': 'carb_ratio',
          'block': 'brunch',
          'current': 12,
          'proposed': 11,
          'reason': 'x',
        }),
      );
      expect(checked.current, isEmpty);
      expect(checked.proposed, isNull);
    });

    test('a target suggestion keeps only its reason', () {
      final checked = check.check(
        AiSuggestion.fromJson({
          'setting': 'target',
          'current': '70 to 180',
          'proposed': '80 to 160',
          'reason': 'x',
        }),
      );
      expect(checked.current, isEmpty);
      expect(checked.proposed, isNull);
    });
  });
}
