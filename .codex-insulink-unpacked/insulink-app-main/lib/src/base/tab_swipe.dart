import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Switches the shell's tabs with a horizontal flick across the page, like
/// dragging the dock's pill: a flick to the left opens the tab to the right.
///
/// Only a flick counts, not the distance: a slow sideways drift while scrolling
/// switches nothing.
///
/// Anything inside the page that drags sideways itself wins the gesture first.
/// The recognizer only claims a drag after [kPanSlop], the distance an inner
/// pan (a chart's scrubber) needs; an inner horizontal drag (a slider, a
/// dismissible row, a horizontal list) claims it after half of that. On a tie
/// the inner one wins because it sees the pointer first.
///
/// A pager inside a tab (the analysis views) keeps its own flicks, and hands
/// one on once it is flicked past its first or last page (see [_onPagerScroll]).
class TabSwipe extends StatefulWidget {
  const TabSwipe({
    super.key,
    required this.index,
    required this.count,
    required this.onSelect,
    required this.child,
  });

  final int index;
  final int count;
  final ValueChanged<int> onSelect;
  final Widget child;

  @override
  State<TabSwipe> createState() => _TabSwipeState();
}

class _TabSwipeState extends State<TabSwipe> {
  /// Logical pixels per second a flick needs before it switches the tab.
  static const double _minimumFlick = 400;

  /// How far the current drag has pulled an inner pager past its ends:
  /// negative before its first page, positive after its last.
  double _pagerOverscroll = 0;

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: _onPagerScroll,
      child: RawGestureDetector(
        behavior: HitTestBehavior.translucent,
        gestures: {
          HorizontalDragGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<
                HorizontalDragGestureRecognizer
              >(() => HorizontalDragGestureRecognizer(debugOwner: this), _wire),
        },
        child: widget.child,
      ),
    );
  }

  void _wire(HorizontalDragGestureRecognizer recognizer) {
    recognizer
      ..gestureSettings = const DeviceGestureSettings(touchSlop: kPanSlop)
      ..onEnd = (details) => _flicked(details.primaryVelocity);
  }

  /// Collects how far a horizontal pager is dragged past its ends. When the
  /// drag ends there with a flick pointing the same way, the flick moves on to
  /// the neighbouring tab, so the analysis views do not trap the user.
  bool _onPagerScroll(ScrollNotification notification) {
    final metrics = notification.metrics;
    if (metrics is! PageMetrics || metrics.axis != Axis.horizontal) {
      return false;
    }
    if (notification is ScrollStartNotification) {
      _pagerOverscroll = 0;
    } else if (notification is OverscrollNotification &&
        notification.dragDetails != null) {
      _pagerOverscroll += notification.overscroll;
    } else if (notification is ScrollEndNotification) {
      _endPagerDrag(notification.dragDetails?.primaryVelocity ?? 0);
    }
    return false;
  }

  /// A flick to the right (positive velocity) only hands on from before the
  /// first page (negative overscroll), and the other way round.
  void _endPagerDrag(double velocity) {
    if (_pagerOverscroll * velocity < 0) {
      _flicked(velocity);
    }
    _pagerOverscroll = 0;
  }

  /// Opens the neighbour the flick points to, when there is one.
  void _flicked(double? primaryVelocity) {
    final velocity = primaryVelocity ?? 0;
    if (velocity.abs() < _minimumFlick) {
      return;
    }
    final target = widget.index + (velocity < 0 ? 1 : -1);
    if (target < 0 || target >= widget.count) {
      return;
    }
    HapticFeedback.selectionClick();
    widget.onSelect(target);
  }
}
