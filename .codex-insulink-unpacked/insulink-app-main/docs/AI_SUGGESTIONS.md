# AI suggestions

"Ask AI" at the foot of the settings suggestions page
(`lib/src/profile/tuning/ai/`). It sends the deterministic analysis to the
user's own Insulink server, which asks Anthropic's Claude model for a short
summary and advisory suggestions (the server side lives in `insulink-api`).

> Not a medical device. The answer is shown as advisory cards and nothing is
> applied without a tap. A carb ratio or correction factor card whose number
> passed `AiSuggestionCheck` carries an "Adopt" button
> (`AiSuggestionAdopter`): it scales that stretch of the day to the proposal,
> exactly like adopting a computed suggestion. Basal and target only open
> their editor on the values in use.

## Consent

Off until the user switches it on, on this phone (`AiConsent`,
`ai_suggestions_consent`, deliberately not synced). The page says above the
switch what leaves the phone and to whom. Without it the button is disabled.

## Request

`POST /v1/settings/ai_suggestions`, built by `AiSuggestionRequest`:

| Key | Holds |
|---|---|
| `locale` | the app language |
| `settings` | `basal`, `carb_ratio`, `correction_factor` (24 hourly values each), `target` (`low`, `high`), `insulin_duration_h` |
| `stats` | per block (`night` 0 to 6, `morning` 6 to 11, `midday` 11 to 17, `evening` 17 to 24): `mean_mgdl`, `tir`/`tbr`/`tar` (percent, 70 to 180), `lows` (episodes), `post_meal_rise_mgdl` (peak within 2 h), `corrections` (`count`, `mean_drop_per_unit_mgdl`), `samples` |
| `deterministic` | the basal suggestion per hour and the factor suggestions per block (`setting`, `block`, `current`, `suggested`, `samples`, `measured`) |

Statistics over the same 30 days as the suggestions (`TuningSources`). No meal
names, photos or identities.

## Reply

`{ "summary", "suggestions": [ { "setting", "block", "current", "proposed", "reason" } ] }`,
`setting` one of `basal`, `carb_ratio`, `correction_factor`, `target`, `other`.
Values may be numbers or text.

## Checking the answer

The api (insulink-api `docs/SETTINGS_AI_SUGGESTIONS.md`) holds `proposed` to 20 %
of the `current` the MODEL reported; it cannot recompute the value in use. So
`AiSuggestionCheck` does: for `basal`, `carb_ratio` and `correction_factor` it
averages the schedule over the suggestion's block (the whole day without one).
A `current` more than 5 % off that loses its number and the card shows the real
value with a note; otherwise the proposal is held to 20 % of the real value,
with a note when that cut it. `target` and `other` keep only their reason.

## Waiting and failing

The model runs up to two minutes; the client waits 150 s
(`HttpAiSuggestionClient.timeout`). A progress bar counts the seconds and the
run can be cancelled (the request's abort trigger). No reply is "timeout"; the
api's codes map to `invalid` (1700, bad or over 256 KB), `unavailable` (1701)
and `limit` (1702, five per user per 24 h), each with its own message.

## Tests

`test/profile/ai_suggestions_test.dart`: the request shape, and the client
against `FakeHttp`.
