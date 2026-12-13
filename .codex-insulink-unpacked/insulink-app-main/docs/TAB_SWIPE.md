# Tab swipe

A horizontal flick across the page body switches the shell's main tabs
(`lib/src/base/tab_swipe.dart`, wrapped around the body in `base/page.dart`). A
flick to the left opens the tab to the right. Only the release speed counts
(400 px/s), so a slow sideways drift while scrolling switches nothing. The swipe
goes through `appTab` like a dock tap, so the dock follows.

## Inner gestures win

The tab swipe is a `HorizontalDragGestureRecognizer` with its touch slop raised
to `kPanSlop` (36 px). Every inner gesture that moves sideways claims the pointer
before that:

- inner horizontal drags (sliders, `Dismissible`, horizontal lists, pagers)
  after `kTouchSlop` (18 px);
- inner pans (an `fl_chart` scrubber, a `GestureDetector.onPan*`) after
  `kPanSlop`, and on a tie the inner recognizer wins because it sees the pointer
  first.

With the default slop the tab swipe would beat every inner pan, because a pan
needs twice the distance a horizontal drag does.

## Pagers hand a flick on at their ends

An inner horizontal pager (`PageView`, `TabBarView`) keeps its own flicks. Once
it is dragged past its first or last page, it reports an `OverscrollNotification`;
the tab swipe collects those and, when the drag ends with a flick in the same
direction, opens the neighbouring tab. Only `PageMetrics` count, so a horizontal
list at its end does not hand anything on.

## What sits inside the tabs

- **Overview:** dismissible notices and pod warnings (swipe dismisses them). The
  24 h chart is a non-interactive preview; the scrubbable chart is a pushed page.
- **Sport:** routines and summary tiles reorder by long press, which wins once
  held. The interactive charts live on pushed detail pages.
- **Nutrition:** no inner horizontal gesture; the charts are on detail pages.
- **Analysis:** the analysis views are a `TabBarView` (swipes between views, hands
  on past the first and last view) under a horizontally scrolling pill row
  (keeps its scroll, never hands on).

The tabs are not kept alive: the shell builds only the selected page, and each
tab's `initState` doubles as "on enter" (`SportBodyContent`,
`NutritionBodyContent`). A swipe changes nothing about that.
