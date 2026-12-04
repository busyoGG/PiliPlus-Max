import 'dart:async';
import 'dart:io';

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';

class _Controller extends VideoDetailController {
  final requests = <Completer<LoadingState<PlayUrlModel>>>[];
  final opened = <String>[];
  Completer<void>? openPending;

  @override
  Future<LoadingState<PlayUrlModel>> requestVideoUrl() {
    final pending = Completer<LoadingState<PlayUrlModel>>();
    requests.add(pending);
    return pending.future;
  }

  @override
  Future<void> playerInit({
    bool? autoplay,
    bool autoFullScreenFlag = false,
  }) async {
    opened.add(videoUrl!);
    await openPending?.future;
  }
}

PlayUrlModel _media(int cid) => PlayUrlModel.fromJson({
  'quality': 80,
  'timelength': 60000,
  'durl': [
    {'url': 'https://example.com/$cid.mp4', 'length': 60000},
  ],
});

Future<void> _flush() async {
  await Future<void>.delayed(Duration.zero);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temp;

  setUpAll(() async {
    temp = await Directory.systemTemp.createTemp('episode-source-switch-');
    Hive.init(temp.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.userInfo = await Hive.openBox('userInfo');
    GStorage.video = await Hive.openBox('video');
    GStorage.localCache = await Hive.openBox('localCache');
    await GStorage.setting.putAll({
      SettingBoxKey.enableSponsorBlock: false,
      SettingBoxKey.CDNServices: ['baseUrl'],
    });
  });

  tearDownAll(() async {
    await Hive.close();
    await temp.delete(recursive: true);
  });

  _Controller controller() => _Controller()
    ..args = <String, dynamic>{}
    ..bvid = 'BV17x411w7KC'
    ..aid = 170001
    ..cid = 1.obs
    ..heroTag = 'episode-test'
    ..isFileSource = false
    ..videoType = VideoType.ugc
    ..autoPlay = true
    ..setPageActive(true);

  void select(_Controller c, int cid) {
    c.onReset();
    c.cid.value = cid;
  }

  test(
    'switching during an old URL request loads the selected episode',
    () async {
      final c = controller();
      final old = c.queryVideoUrl();
      await _flush();
      select(c, 2);
      final next = c.queryVideoUrl();
      await _flush();
      expect(c.requests, hasLength(2));
      c.requests[1].complete(Success(_media(2)));
      await next;
      c.requests[0].complete(Success(_media(1)));
      await old;
      expect(c.videoUrl, 'https://example.com/2.mp4');
      expect(c.opened, ['https://example.com/2.mp4']);
      expect(c.isQuerying, isFalse);
    },
  );

  test('an old completion cannot clear the new episode busy state', () async {
    final c = controller();
    final old = c.queryVideoUrl();
    await _flush();
    select(c, 2);
    final next = c.queryVideoUrl();
    await _flush();
    expect(c.requests, hasLength(2));
    c.requests[0].complete(Success(_media(1)));
    await old;
    expect(c.isQuerying, isTrue);
    expect(c.opened, isEmpty);
    c.requests[1].complete(Success(_media(2)));
    await next;
    expect(c.opened, ['https://example.com/2.mp4']);
    expect(c.isQuerying, isFalse);
  });

  test('repeated requests for the same episode remain deduplicated', () async {
    final c = controller();
    final first = c.queryVideoUrl();
    await _flush();
    await c.queryVideoUrl();
    expect(c.requests, hasLength(1));
    c.requests.single.complete(Success(_media(1)));
    await first;
    expect(c.opened, ['https://example.com/1.mp4']);
  });

  test('stale errors cannot stop the latest episode', () async {
    final c = controller();
    final old = c.queryVideoUrl();
    await _flush();
    select(c, 2);
    final next = c.queryVideoUrl();
    await _flush();
    c.requests[0].completeError(StateError('obsolete request'));
    await old;
    expect(c.isQuerying, isTrue);
    c.requests[1].complete(Success(_media(2)));
    await next;
    expect(c.opened, ['https://example.com/2.mp4']);
    expect(c.autoPlay, isTrue);
  });

  test('rapid A to B to A selection only opens the newest request', () async {
    final c = controller();
    final first = c.queryVideoUrl();
    await _flush();
    select(c, 2);
    final second = c.queryVideoUrl();
    await _flush();
    select(c, 1);
    final third = c.queryVideoUrl();
    await _flush();
    expect(c.requests, hasLength(3));
    c.requests[2].complete(Success(_media(1)));
    await third;
    c.requests[1].complete(Success(_media(2)));
    c.requests[0].complete(Success(_media(99)));
    await Future.wait([first, second]);
    expect(c.videoUrl, 'https://example.com/1.mp4');
    expect(c.opened, ['https://example.com/1.mp4']);
  });

  test(
    'old HTTP response is ignored even if selection has no new query yet',
    () async {
      final c = controller();
      final old = c.queryVideoUrl();
      await _flush();
      select(c, 2);
      c.requests.single.complete(Success(_media(1)));
      await old;
      expect(c.videoUrl, isNull);
      expect(c.opened, isEmpty);
      expect(c.isQuerying, isFalse);
    },
  );

  test('leaving the video page does not open a late response', () async {
    final c = controller();
    final old = c.queryVideoUrl();
    await _flush();
    c.setPageActive(false);
    c.requests.single.complete(Success(_media(1)));
    await old;
    expect(c.opened, isEmpty);
    expect(c.isQuerying, isFalse);
  });

  test(
    'switching while the previous player open is pending starts a new load',
    () async {
      final c = controller();
      final pending = c.openPending = Completer<void>();
      final first = c.queryVideoUrl();
      await _flush();
      c.requests.single.complete(Success(_media(1)));
      await _flush();
      expect(c.opened, hasLength(1));
      select(c, 2);
      c.openPending = null;
      final next = c.queryVideoUrl();
      await _flush();
      expect(c.requests, hasLength(2));
      c.requests[1].complete(Success(_media(2)));
      await next;
      pending.complete();
      await first;
      expect(c.opened, [
        'https://example.com/1.mp4',
        'https://example.com/2.mp4',
      ]);
      expect(c.videoUrl, 'https://example.com/2.mp4');
      expect(c.isQuerying, isFalse);
    },
  );

  test('request errors release busy state so switching can retry', () async {
    final c = controller();
    final failed = c.queryVideoUrl();
    final check = expectLater(failed, throwsStateError);
    await _flush();
    c.requests.single.completeError(StateError('request failed'));
    await check;
    expect(c.isQuerying, isFalse);
    select(c, 2);
    final next = c.queryVideoUrl();
    await _flush();
    expect(c.requests, hasLength(2));
    c.requests[1].complete(Success(_media(2)));
    await next;
    expect(c.opened, ['https://example.com/2.mp4']);
  });
}
