import 'dart:io';

import 'package:PiliPlus/common/widgets/home_header_overlay.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart'
    as refresh;
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/home_tab_type.dart';
import 'package:PiliPlus/models_new/pgc/pgc_timeline/result.dart';
import 'package:PiliPlus/pages/pgc/controller.dart';
import 'package:PiliPlus/pages/pgc/view.dart';
import 'package:PiliPlus/pages/rank/zone/controller.dart';
import 'package:PiliPlus/pages/rank/zone/view.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/material.dart' as flutter;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';

class _PgcController extends PgcController {
  _PgcController(HomeTabType type) : super(tabType: type);
  @override
  // Intentionally skip production initialization/network requests in layout tests.
  // ignore: must_call_super
  void onInit() {
    loadingState.value = LoadingState.loading();
    timelineState.value = const Success(<TimelineResult>[]);
  }

  @override
  Future<void> queryData([bool isRefresh = true]) async {}
}

class _ZoneController extends ZoneController {
  _ZoneController() : super(rid: 0);
  @override
  // Intentionally skip production initialization/network requests in layout tests.
  // ignore: must_call_super
  void onInit() {
    loadingState.value = LoadingState.loading();
  }

  @override
  Future<void> queryData([bool isRefresh = true]) async {}
}

void main() {
  late Directory temp;
  setUpAll(() async {
    temp = await Directory.systemTemp.createTemp('header-inset-test-');
    Hive.init(temp.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.userInfo = await Hive.openBox('userInfo');
  });
  setUp(() {
    Get.testMode = true;
    Get.put(AccountService());
  });
  tearDown(Get.reset);
  tearDownAll(() async {
    await Hive.close();
    await temp.delete(recursive: true);
  });

  Future<void> mount(WidgetTester tester, Widget page, double? inset) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          DefaultMaterialLocalizations.delegate,
          flutter.DefaultMaterialLocalizations.delegate,
        ],
        home: Scaffold(
          body: inset == null
              ? page
              : HomeHeaderOverlay(inset: inset, child: page),
        ),
      ),
    );
    await tester.pump();
  }

  for (final type in [HomeTabType.bangumi, HomeTabType.cinema]) {
    for (final inset in <double?>[null, 140]) {
      testWidgets(
        'PGC ${type.name} applies overlay once before all content: $inset',
        (tester) async {
          Get.put<PgcController>(_PgcController(type), tag: type.name);
          await mount(tester, PgcPage(tabType: type), inset);
          final scroll = tester.widget<CustomScrollView>(
            find.byType(CustomScrollView),
          );
          final first = scroll.slivers.first as SliverToBoxAdapter;
          expect((first.child as SizedBox).height, inset ?? 0);
          expect(
            tester
                .widget<refresh.RefreshIndicator>(
                  find.byType(refresh.RefreshIndicator),
                )
                .edgeOffset,
            inset ?? 0,
          );
          expect(
            tester.getTopLeft(find.text('推荐')).dy,
            greaterThanOrEqualTo(inset ?? 0),
          );
          final titlePadding = tester
              .widgetList<Padding>(
                find.ancestor(
                  of: find.text('推荐'),
                  matching: find.byType(Padding),
                ),
              )
              .first;
          expect((titlePadding.padding as EdgeInsets).top, 10);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  for (final type in [HomeTabType.bangumi, HomeTabType.cinema]) {
    testWidgets('PGC ${type.name} logged-in follow section clears header', (
      tester,
    ) async {
      Get.find<AccountService>().isLogin.value = true;
      Get.put<PgcController>(_PgcController(type), tag: type.name);
      await mount(tester, PgcPage(tabType: type), 140);
      final title = find.text(type == HomeTabType.bangumi ? '最近追番' : '最近追剧');
      expect(title, findsOneWidget);
      expect(tester.getTopLeft(title).dy, greaterThanOrEqualTo(140));
      expect(tester.takeException(), isNull);
    });
  }
  for (final inset in <double?>[null, 140]) {
    testWidgets('zone grid and refresh clear home overlay: $inset', (
      tester,
    ) async {
      Get.put<ZoneController>(_ZoneController(), tag: '0null');
      await mount(tester, const ZonePage(rid: 0), inset);
      final scroll = tester.widget<CustomScrollView>(
        find.byType(CustomScrollView),
      );
      expect(
        ((scroll.slivers.first as SliverPadding).padding as EdgeInsets).top,
        (inset ?? 0) + 7,
      );
      expect(
        tester
            .widget<refresh.RefreshIndicator>(
              find.byType(refresh.RefreshIndicator),
            )
            .edgeOffset,
        inset ?? 0,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
