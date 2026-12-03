import 'dart:io';

import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart' as app;
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory temp;
  late double originalThreshold;
  setUpAll(() async {
    temp = await Directory.systemTemp.createTemp('pull-refresh-test-');
    Hive.init(temp.path);
    GStorage.setting = await Hive.openBox('setting');
    originalThreshold = app.kDragContainerExtentPercentage;
  });
  tearDownAll(() async {
    app.kDragContainerExtentPercentage = originalThreshold;
    await Hive.close();
    await temp.delete(recursive: true);
  });

  Future<void> buildList(
    WidgetTester tester,
    VoidCallback refresh, {
    bool guard = false,
    int count = 50,
    ScrollController? controller,
    Axis axis = Axis.vertical,
  }) async {
    app.kDragContainerExtentPercentage = .25;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: app.RefreshIndicator(
            requireInitialDownwardDrag: guard,
            onRefresh: () async {
              refresh();
            },
            child: ListView.builder(
              controller: controller,
              scrollDirection: axis,
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: count,
              itemExtent: 80,
              itemBuilder: (_, i) => Text('item $i'),
            ),
          ),
        ),
      ),
    );
  }

  for (final guard in [false, true]) {
    for (final count in [1, 50]) {
      testWidgets('leading-edge pull refreshes: guard=$guard count=$count', (
        tester,
      ) async {
        var calls = 0;
        await buildList(tester, () => calls++, guard: guard, count: count);
        await tester.drag(find.byType(ListView), const Offset(0, 350));
        await tester.pumpAndSettle();
        expect(calls, 1);
      });
    }
  }
  testWidgets('guard rejects an upward-first gesture reversed into a pull', (
    tester,
  ) async {
    var calls = 0;
    await buildList(tester, () => calls++, guard: true, count: 1);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(ListView)),
    );
    await gesture.moveBy(const Offset(0, -80));
    await tester.pump();
    await gesture.moveBy(const Offset(0, 380));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(calls, 0);
    // A fresh downward gesture is still allowed after rejecting the previous one.
    await tester.drag(find.byType(ListView), const Offset(0, 350));
    await tester.pumpAndSettle();
    expect(calls, 1);
  });
  testWidgets('programmatic jump to top never refreshes', (tester) async {
    var calls = 0;
    final controller = ScrollController(initialScrollOffset: 200);
    await buildList(tester, () => calls++, controller: controller);
    controller.jumpTo(0);
    await tester.pumpAndSettle();
    expect(calls, 0);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
  testWidgets('short pull is canceled rather than refreshed', (tester) async {
    var calls = 0;
    await buildList(tester, () => calls++);
    await tester.drag(find.byType(ListView), const Offset(0, 40));
    await tester.pumpAndSettle();
    expect(calls, 0);
  });
  testWidgets('horizontal list never triggers vertical refresh', (
    tester,
  ) async {
    var calls = 0;
    await buildList(tester, () => calls++, axis: Axis.horizontal);
    await tester.drag(find.byType(ListView), const Offset(350, 0));
    await tester.pumpAndSettle();
    expect(calls, 0);
  });
}
