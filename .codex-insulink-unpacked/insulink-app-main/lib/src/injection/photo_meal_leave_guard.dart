import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:insulink/src/injection/pending_meal_bolus.dart';

/// Leaving the calculator without a bolus is a decision, not a forgotten dose:
/// once the route pops while [waiting] says a photographed meal waits, the
/// meal is dropped and no reminder follows. The service clears a warning
/// already up once the record is gone.
class PhotoMealLeaveGuard extends StatelessWidget {
  const PhotoMealLeaveGuard({
    super.key,
    required this.waiting,
    required this.child,
    this.store = const PendingMealBolusStore(),
  });

  final bool Function() waiting;
  final Widget child;
  final PendingMealBolusStore store;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      onPopInvokedWithResult: (didPop, _) => _forget(didPop),
      child: child,
    );
  }

  void _forget(bool didPop) {
    if (didPop && waiting()) {
      unawaited(store.clear());
    }
  }
}
