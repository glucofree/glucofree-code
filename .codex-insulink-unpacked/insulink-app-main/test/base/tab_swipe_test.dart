import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insulink/src/base/tab_swipe.dart';

/// A fast flick opens the neighbouring tab; a slow drift or a flick past the
/// first or last tab changes nothing. Inner horizontal gestures keep theirs,
/// and an inner pager hands a flick on only past its first or last page.
void main() {
  Future<List<int>> flick(
    WidgetTester tester,
    int index,
    Offset by,
    double speed, {
    Widget page = const SizedBox.expand(),
  }) async {
    final selected = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: TabSwipe(
            index: index,
            count: 3,
            onSelect: selected.add,
            child: page,
          ),
        ),
      ),
    );
    await tester.flingFrom(const Offset(400, 300), by, speed);
    await tester.pumpAndSettle();
    return selected;
  }

  Widget pager(PageController controller) => PageView(
    controller: controller,
    children: const [Text('first'), Text('second')],
  );

  testWidgets('a flick to the left opens the tab to the right', (tester) async {
    expect(await flick(tester, 1, const Offset(-200, 0), 1000), [2]);
  });

  testWidgets('a flick to the right opens the tab to the left', (tester) async {
    expect(await flick(tester, 1, const Offset(200, 0), 1000), [0]);
  });

  testWidgets('a slow drift switches nothing', (tester) async {
    expect(await flick(tester, 1, const Offset(-200, 0), 100), isEmpty);
  });

  testWidgets('there is no tab past either end', (tester) async {
    expect(await flick(tester, 0, const Offset(200, 0), 1000), isEmpty);
    expect(await flick(tester, 2, const Offset(-200, 0), 1000), isEmpty);
  });

  testWidgets('an inner pan keeps the gesture', (tester) async {
    var panned = 0.0;
    final page = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanUpdate: (details) => panned += details.delta.dx,
      child: const SizedBox.expand(),
    );
    expect(
      await flick(tester, 1, const Offset(-200, 0), 1000, page: page),
      isEmpty,
    );
    expect(panned, lessThan(0));
  });

  testWidgets('an inner slider keeps the gesture', (tester) async {
    var value = 0.5;
    final page = StatefulBuilder(
      builder: (context, setState) => Center(
        child: Slider(
          value: value,
          onChanged: (changed) => setState(() => value = changed),
        ),
      ),
    );
    expect(
      await flick(tester, 1, const Offset(-200, 0), 1000, page: page),
      isEmpty,
    );
    expect(value, lessThan(0.5));
  });

  testWidgets('an inner pager turns its own pages', (tester) async {
    final controller = PageController();
    addTearDown(controller.dispose);
    final page = pager(controller);
    expect(
      await flick(tester, 1, const Offset(-200, 0), 1000, page: page),
      isEmpty,
    );
    expect(controller.page, 1);
  });

  testWidgets('an inner pager hands a flick on past its last page', (
    tester,
  ) async {
    final controller = PageController(initialPage: 1);
    addTearDown(controller.dispose);
    final page = pager(controller);
    expect(await flick(tester, 1, const Offset(-200, 0), 1000, page: page), [
      2,
    ]);
  });

  testWidgets('an inner pager hands a flick on before its first page', (
    tester,
  ) async {
    final controller = PageController();
    addTearDown(controller.dispose);
    final page = pager(controller);
    expect(await flick(tester, 1, const Offset(200, 0), 1000, page: page), [0]);
  });
}
