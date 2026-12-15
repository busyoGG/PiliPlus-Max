import 'dart:io';

import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/pages/live_room/controller.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temp;
  final anonymous = AnonymousAccount();
  late LoginAccount login;

  setUpAll(() async {
    temp = await Directory.systemTemp.createTemp('live-room-entry-');
    Hive.init(temp.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.video = await Hive.openBox('video');
    GStorage.localCache = await Hive.openBox('localCache');
    login = LoginAccount(DefaultCookieJar(), null, null);
  });

  tearDownAll(() async {
    await Hive.close();
    await temp.delete(recursive: true);
  });

  setUp(() {
    Get.routing.args = 7734200;
    Accounts.accountMode[AccountType.heartbeat.index] = anonymous;
    GStorage.setting.clear();
    GStorage.localCache.clear();
  });

  tearDown(Get.reset);

  LiveRoomController controller() => LiveRoomController('entry-test');

  test('incognito entry defaults to off', () {
    expect(Pref.liveIncognitoEntry, isFalse);
  });

  test('logged-in entry reports to the anchor by default', () {
    Accounts.accountMode[AccountType.heartbeat.index] = login;
    expect(controller().shouldReportRoomEntry, isTrue);
  });

  test('anonymous entry never reports', () {
    expect(controller().shouldReportRoomEntry, isFalse);
  });

  test('paused history suppresses the entry report', () {
    Accounts.accountMode[AccountType.heartbeat.index] = login;
    GStorage.localCache.put(LocalCacheKey.historyPause, true);
    expect(controller().shouldReportRoomEntry, isFalse);
  });

  test('incognito entry suppresses the entry report', () {
    Accounts.accountMode[AccountType.heartbeat.index] = login;
    GStorage.setting.put(SettingBoxKey.liveIncognitoEntry, true);
    expect(controller().shouldReportRoomEntry, isFalse);
  });

  test('turning incognito entry off restores the report', () {
    Accounts.accountMode[AccountType.heartbeat.index] = login;
    GStorage.setting.put(SettingBoxKey.liveIncognitoEntry, false);
    expect(controller().shouldReportRoomEntry, isTrue);
  });
}
