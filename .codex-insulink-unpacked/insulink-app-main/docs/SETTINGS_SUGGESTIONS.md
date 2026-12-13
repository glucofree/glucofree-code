# Settings suggestions page and the weekly check

Where the two suggestions (`docs/TUNING.md` for the basal profile,
`docs/FACTOR_TUNING.md` for the bolus settings) can be checked any time, and the
weekly note that tells a person there is something to look at.
`lib/src/profile/tuning/`.

> Not a medical device. Every suggestion is advisory and is adopted only by a
> tap of its own; nothing here changes a setting.

## The page

Profile, "Settings suggestions" (`SettingsSuggestionsSection`) holds only the
AI review. The computed factor and basal suggestions, each behind its own
"calculate" button, live on the Bolus and Basal pages, where the settings they
change are.

## Per stretch of the day

The correction factor and the carb ratio are time-of-day schedules
(`docs/FACTOR_SCHEDULE.md`), so `FactorCheck` solves them per `DayBlock`:
night 00 to 06, morning 06 to 11, midday 11 to 17, evening 17 to 24. Fixed, not
taken from the user's schedule, because a flat schedule has no stretches and the
useful question is the classic one, breakfast against dinner. Each stretch uses
only the windows whose dose fell in it, against the schedule's average over its
hours, and adopting a row scales those hours (the drawn shape stays).

A factor that no stretch has enough windows for falls back to one whole-day row.
The insulin duration is one setting and is always solved over every window. The
basal suggestion was per hour already.

## The weekly check

There is ONE weekly notification: the weekly review's (`docs/WEEKLY_REVIEW.md`,
`WeeklySummaryNotice`). When it is posted it also runs both analyses in the
service isolate (`SettingsCheck`, from the same stores the providers sit on,
through `TuningSources`) and appends one sentence when either would offer a
change, so it never announces a proposal the page then does not find. Its tap
opens the weekly review, which ends in a link to this page
(`SettingsSuggestionsLink`).

One switch (`weekly_summary_notification`) and one weekday
(`weekly_summary_weekday`, Monday by default) cover both; both are in the
notification settings and synced with the account.

## AI suggestions

The whole page, behind a one-time consent: `docs/AI_SUGGESTIONS.md`.

## Tests

`test/profile/factor_check_test.dart` (breakfast and dinner told apart),
`test/profile/settings_check_reminder_test.dart` (once a week, not on the first
tick).
