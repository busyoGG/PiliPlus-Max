import 'dart:async' show Timer, StreamSubscription, unawaited;
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io' show Platform;
import 'dart:io' show File, FileMode, Directory;

import 'package:path_provider/path_provider.dart';
import 'package:PiliPlus/models_new/live/live_pk_battle/pk_battle_info.dart';
import 'package:PiliPlus/services/live_timeshift_start.dart';
import 'package:PiliPlus/services/live_timeshift_server.dart';
import 'package:PiliPlus/services/live_timeshift_sources.dart';

import 'dart:math' as math;

import 'package:PiliPlus/common/widgets/dialog/report.dart';
import 'package:PiliPlus/common/widgets/flutter/text_field/controller.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/live.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/super_chat_type.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models_new/live/live_danmaku/danmaku_msg.dart';
import 'package:PiliPlus/models_new/live/live_danmaku/live_emote.dart';
import 'package:PiliPlus/models_new/live/live_dm_info/data.dart';
import 'package:PiliPlus/models_new/live/live_info_by_user/medal.dart';
import 'package:PiliPlus/models_new/live/live_medal_wall/uinfo_medal.dart';
import 'package:PiliPlus/models_new/live/live_room_info_h5/data.dart';
import 'package:PiliPlus/models_new/live/live_room_play_info/codec.dart';
import 'package:PiliPlus/models_new/live/live_room_play_info/stream.dart';
import 'package:PiliPlus/models_new/live/live_superchat/item.dart';
import 'package:PiliPlus/models_new/live/live_trace/data.dart';
import 'package:PiliPlus/pages/common/publish/publish_route.dart';
import 'package:PiliPlus/pages/danmaku/danmaku_model.dart';
import 'package:PiliPlus/pages/fans_medal/controller.dart';
import 'package:PiliPlus/pages/live_room/send_danmaku/view.dart';
import 'package:PiliPlus/pages/video/widgets/header_control.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/plugin/pl_player/utils/danmaku_options.dart';
import 'package:PiliPlus/services/logger.dart' show logger;
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/tcp/live.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/android/bindings.g.dart';
import 'package:PiliPlus/utils/connectivity_utils.dart';
import 'package:PiliPlus/utils/danmaku_utils.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/extension/get_ext.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/extension/rx_ext.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:PiliPlus/utils/video_utils.dart';
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:collection/collection.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:flutter/foundation.dart' show kDebugMode, kReleaseMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

part 'package:PiliPlus/pages/live_room/controller_mixin/block.dart';
part 'package:PiliPlus/pages/live_room/controller_mixin/data.dart';
part 'package:PiliPlus/pages/live_room/controller_mixin/dm.dart';
part 'package:PiliPlus/pages/live_room/controller_mixin/dm_stream.dart';
part 'package:PiliPlus/pages/live_room/controller_mixin/dm_trim.dart';
part 'package:PiliPlus/pages/live_room/controller_mixin/like.dart';
part 'package:PiliPlus/pages/live_room/controller_mixin/medal.dart';
part 'package:PiliPlus/pages/live_room/controller_mixin/sc.dart';
part 'package:PiliPlus/pages/live_room/controller_mixin/size.dart';
part 'package:PiliPlus/pages/live_room/controller_mixin/time.dart';
part 'package:PiliPlus/pages/live_room/controller_mixin/trace.dart';

const int _kMaxChatCount = 500;
const int _kTrimCount = _kMaxChatCount + 50;
const int _kSafeTrimIndex = 200;

class LiveRoomController extends GetxController
    with
        _LiveDataMixin,
        _LiveSCMixin,
        _LiveTimeMixin,
        _LiveTraceMixin,
        _LiveMedalMixin,
        _LiveBlockMixin,
        _LiveDMMixin,
        _LiveDMTrimMixin,
        _LiveDMStreamMixin,
        _LiveSizeMixin,
        _LiveLikeMixin {
  LiveRoomController(this.heroTag);
  final String heroTag;

  @override
  int roomId = Get.arguments;
  @override
  final plPlayerController = PlPlayerController.getInstance(isLive: true);

  final RxBool isEsportsRoom = false.obs;
  final pkBattles = Rx<List<PkBattleInfo>>(<PkBattleInfo>[]);

  /// 兼容旧调用：第一个连线对象。
  PkBattleInfo? get pkBattle =>
      pkBattles.value.isEmpty ? null : pkBattles.value.first;

  Timer? _pkClearTimer;

  /// 官方接口轮询：不依赖弹幕推送也能拿到 PK / 多人连麦名单。
  Timer? _pkPollTimer;

  void startService({bool startDM = true}) {
    _startPkPoll();
    _startLiveTimeTimer();
    _startLiveTraceTimer();
    if (startDM) startLiveMsgStream();
  }

  void stopService({bool stopDM = true}) {
    _pkPollTimer?.cancel();
    _pkPollTimer = null;
    _stopLiveTimeTimer();
    _stopLiveTraceTimer();
    if (stopDM) stopLiveMsgStream();
  }

  @override
  void onInit() {
    super.onInit();
    _restorePkCache();
    _startPkPoll();
    Future.wait(
      [queryLiveUrl(autoFullScreenFlag: true), queryLiveInfoH5()],
    ).whenComplete(_initLiveTraceIfNeeded);
    reportRoomEntry();
  }

  /// 进入直播间是否上报「进入直播间」：未登录、暂停历史上报或开启
  /// 「隐身进入直播间」时不上报，主播端收不到进入提示。
  bool get shouldReportRoomEntry =>
      Accounts.heartbeat.isLogin &&
      !Pref.historyPause &&
      !Pref.liveIncognitoEntry;

  void reportRoomEntry() {
    if (shouldReportRoomEntry) {
      VideoHttp.roomEntryAction(roomId: roomId);
    }
  }

  Future<void>? playerInit({
    bool autoplay = true,
    bool autoFullScreenFlag = false,
  }) {
    if (videoUrl == null) {
      return null;
    }
    plPlayerController.resolveTimeShiftSource = _resolveTimeShiftSource;
    _watchTimeShiftPlayback();
    return plPlayerController.setDataSource(
      NetworkSource(videoSource: videoUrl!, audioSource: null),
      isLive: true,
      autoplay: autoplay,
      isVertical: isPortrait.value,
      autoFullScreenFlag: autoFullScreenFlag,
    );
  }

  Future<void> queryLiveUrl({bool autoFullScreenFlag = false}) async {
    currentQn.value ??= .fromCode(
      await ConnectivityUtils.isWiFi
          ? Pref.liveQuality
          : Pref.liveQualityCellular,
    );
    final res = await LiveHttp.liveRoomInfo(
      roomId: roomId,
      qn: currentQn.value!.code,
      onlyAudio: plPlayerController.onlyPlayAudio.value,
    );
    if (res case Success(:final response)) {
      if (response.liveStatus != 1) {
        _showDialog('当前直播间未开播');
        return;
      }
      final playurl = response.playurlInfo?.playurl;
      if (playurl == null) {
        _showDialog('无法获取播放地址');
        return;
      }

      // uid
      ruid = response.uid;

      // roomId
      if (response.roomId case final roomId?) {
        this.roomId = roomId;
      }

      // live time
      liveTime.value = response.liveTime;
      _startLiveTimeTimer();

      isPortrait.value = response.isPortrait ?? false;
      stream = playurl.stream;
      _initStreamIndex();
      await Future.wait([
        ?initLiveUrl(
          streamIndex: streamIndex,
          formatIndex: formatIndex,
          codecIndex: codecIndex,
          liveUrlIndex: liveUrlIndex,
        ),
        if (!isLoaded.value && isMainLogin) _fetchBlockRules(),
      ]);
      isLoaded.value = true;
    } else {
      _showDialog(res.toString());
    }
  }

  late List<Stream> stream;
  int streamIndex = 0;
  int formatIndex = 0;
  int codecIndex = 0;
  int liveUrlIndex = 0;

  void _initStreamIndex() {
    final pref = Pref.liveStream;
    if (pref != null) {
      try {
        final String protocolName = pref[0];
        final String formatName = pref[1];
        final String codecName = pref[2];
        for (var (i, s) in stream.indexed) {
          if (s.protocolName == protocolName) {
            streamIndex = i;
            for (var (j, f) in s.format.indexed) {
              if (f.formatName == formatName) {
                formatIndex = j;
                for (var (k, c) in f.codec.indexed) {
                  if (c.codecName == codecName) {
                    codecIndex = k;
                    return;
                  }
                }
              }
            }
          }
        }
      } catch (_) {}
    }
  }

  /// 时移只在 fmp4(HLS) 上可用。
  ///
  /// 当前格式不是 fmp4 时，优先在同一条流里找；找不到就跨流找（例如
  /// http_stream/flv 与 http_hls/[ts, fmp4] 是两条不同的流）。
  ({int streamIndex, int formatIndex, int codecIndex}) _resolveTimeShiftSource({
    required int streamIndex,
    required int formatIndex,
    required int codecIndex,
  }) {
    ({int streamIndex, int formatIndex, int codecIndex}) current() => (
      streamIndex: streamIndex,
      formatIndex: formatIndex,
      codecIndex: codecIndex,
    );
    if (!Pref.liveTimeShift) {
      return current();
    }
    final currentFormat = stream
        .getOrNull(streamIndex)
        ?.format
        .getOrNull(formatIndex);
    final isFmp4 = currentFormat?.formatName == 'fmp4';
    if (isFmp4) {
      return current();
    }
    // 先在同一条流里找 fmp4
    final sameStream = stream
        .getOrNull(streamIndex)
        ?.format
        .indexWhere((f) => f.formatName == 'fmp4');
    if (sameStream != null && sameStream >= 0) {
      debugPrint('[LiveTimeshift] format $formatIndex -> $sameStream (fmp4)');
      return (
        streamIndex: streamIndex,
        formatIndex: sameStream,
        codecIndex: 0,
      );
    }
    // 再跨流找 fmp4
    for (var i = 0; i < stream.length; i++) {
      final formats = stream[i].format;
      final index = formats.indexWhere((f) => f.formatName == 'fmp4');
      if (index < 0) continue;
      debugPrint(
        '[LiveTimeshift] stream $streamIndex/$formatIndex -> '
        '$i/$index (fmp4)',
      );
      return (streamIndex: i, formatIndex: index, codecIndex: 0);
    }
    debugPrint('[LiveTimeshift] skipped: no fmp4 format available');
    return current();
  }

  Future<void>? initLiveUrl({
    int streamIndex = 0,
    int formatIndex = 0,
    int codecIndex = 0,
    int liveUrlIndex = 0,
  }) {
    final originStream = streamIndex;
    final originFormat = formatIndex;
    final originCodec = codecIndex;
    final source = _resolveTimeShiftSource(
      streamIndex: originStream,
      formatIndex: originFormat,
      codecIndex: originCodec,
    );
    this.liveUrlIndex = liveUrlIndex;

    CodecItem codecAt(int si, int fi, int ci) =>
        stream.getOrFirst(si).format.getOrFirst(fi).codec.getOrFirst(ci);

    void applyItem(int si, int fi, int ci, CodecItem item) {
      this.streamIndex = si;
      this.formatIndex = fi;
      this.codecIndex = ci;
      // 以服务端返回的码率为准
      currentQn.value = item.currentQn;
      acceptQnList = item.acceptQn;
    }

    Future<void>? playPlainLive() {
      final item = codecAt(originStream, originFormat, originCodec);
      applyItem(originStream, originFormat, originCodec, item);
      videoUrl = VideoUtils.getLiveCdnUrl(item, index: liveUrlIndex);
      plPlayerController
        ..timeShiftEnabled.value = false
        ..timeShiftDuration = null
        ..timeShiftPositionBase = Duration.zero
        ..timeShiftSeek = null;
      debugPrint(
        '[LiveRoom] play plain qn=$currentQn ${videoUrl!.split('?').first}',
      );
      return playerInit()?.whenComplete(_startSizeSub);
    }

    final CodecItem item = codecAt(
      source.streamIndex,
      source.formatIndex,
      source.codecIndex,
    );
    final liveUrl = VideoUtils.getLiveCdnUrl(item, index: liveUrlIndex);
    videoUrl = liveUrl;
    final timeShift = _prepareTimeShift(liveUrl, item);
    if (timeShift == null) {
      return playPlainLive();
    }
    return timeShift.then((playlistUrl) {
      if (playlistUrl == null) {
        return playPlainLive();
      }
      final server = _timeShiftServer;
      if (server == null) {
        return playPlainLive();
      }
      applyItem(
        source.streamIndex,
        source.formatIndex,
        source.codecIndex,
        item,
      );
      _logPlaybackState();
      videoUrl = playlistUrl;
      _applyTimeShiftTimeline(server);
      _enableTimeShift(server);
      debugPrint('[LiveTimeshift] play local playlist $playlistUrl');
      return playerInit()?.whenComplete(() {
        _startSizeSub();
        _watchTimeShiftPlayback();
      });
    });
  }

  /// 服务端已经能给出至少一个播放列表长度的回看范围就打开进度条，
  /// 这样第一次进直播间也能立刻看到进度条，探测结果回来后再变长。
  void _enableTimeShift(LiveTimeshiftServer server) {
    if (plPlayerController.timeShiftEnabled.value) return;
    final total = server.seekWindowSeconds;
    if (total < 2) return;
    plPlayerController
      ..timeShiftEnabled.value = true
      ..timeShiftSeek = _onTimeShiftSeek;
    debugPrint('[LiveTimeshift] 进度条开启，可回看 $total秒');
  }

  /// 把播放器时间线映射到「窗口时间」，进度条长度取可回看深度。
  ///
  /// refreshBase 为 false 时只更新长度：本地缓存变长不代表直播在走，
  /// 重新计算基准会让进度条位置跑得比真实时间快一倍。
  void _applyTimeShiftTimeline(
    LiveTimeshiftServer server, {
    bool refreshBase = true,
  }) {
    final player = plPlayerController;
    final total = server.seekWindowSeconds;
    if (total <= 0) return;
    final timeline = timeShiftTimeline(
      windowSeconds: total,
      baseOffset: server.baseOffset,
      playlistSpan: server.playlistSpan,
    );
    player.timeShiftDuration = timeline.duration;
    player.duration.value = total;
    if (refreshBase) {
      player.timeShiftPositionBase = timeline.positionBase;
    }
  }

  /// 拖动进度条：改写窗口偏移并重启本地播放列表（连续拖动只重启一次）。
  Future<void> _onTimeShiftSeek(Duration target) async {
    _timeShiftSeekTimer?.cancel();
    _pkPollTimer?.cancel();
    _pkPollTimer = null;
    _timeShiftSeekTimer = Timer(const Duration(milliseconds: 250), () {
      unawaited(_restartAtTimeShift(target));
    });
  }

  Future<void> _restartAtTimeShift(Duration target) async {
    final server = _timeShiftServer;
    final player = plPlayerController;
    if (server == null || isClosed) return;
    final total = server.seekWindowSeconds;
    if (total <= 0) return;
    // 本地缓存回看时窗口只有缓存那么长，回退太多会拖到没有分片的位置
    final maxBack = total - server.playlistSpan - 1;
    final back = (total - target.inSeconds).clamp(1, maxBack < 1 ? 1 : maxBack);
    server.baseOffset = back;
    _applyTimeShiftTimeline(server);
    player.position.value = target.inSeconds;
    debugPrint(
      '[LiveTimeshift] seek to ${target.inSeconds}s, back ${back}s',
    );
    await playerInit();
  }

  Timer? _timeShiftSeekTimer;

  Worker? _timeShiftDurationWorker;

  Worker? _timeShiftStartWorker;

  final Stopwatch _timeShiftClock = Stopwatch();

  int _timeShiftStartAttempts = 0;

  Duration _timeShiftLastAttempt = const Duration(seconds: -5);

  Timer? _stateLogger;

  /// 打开时移房间后打印几行播放状态，便于核对进度条是否生效。
  void _logPlaybackState() {
    _stateLogger?.cancel();
    var left = 5;
    _stateLogger = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (left-- <= 0 || isClosed) {
        timer.cancel();
        return;
      }
      final p = plPlayerController;
      debugPrint(
        '[LivePlayer] pos=${p.position.value} dur=${p.duration.value} '
        'buffered=${p.buffered.value} seekEnabled=${p.seekEnabled} '
        'isLive=${p.isLive}',
      );
    });
  }

  /// 时移窗口内 mpv 回报的时长应等于窗口长度；个别设备会回报未重定基准的
  /// 时间戳（几十万秒），这里按窗口长度兜底修正，否则进度条无法拖动。
  void _watchTimeShiftPlayback() {
    _timeShiftDurationWorker?.dispose();
    _timeShiftDurationWorker = ever<int>(plPlayerController.duration, (value) {
      final window = _timeShiftServer?.seekWindowSeconds ?? 0;
      if (window <= 0 || value <= window + 120) {
        return;
      }
      debugPrint('[LiveTimeshift] duration $value 超出窗口，按窗口修正');
      plPlayerController.durationInMilliseconds = window * 1000;
      plPlayerController.duration.value = window;
    });
    _timeShiftStartWorker?.dispose();
    _timeShiftStartWorker = ever<int>(plPlayerController.position, (value) {
      final window = _timeShiftServer?.seekWindowSeconds ?? 0;
      if (value <= 0 || window < 60) {
        return;
      }
      if (value >= 30) {
        _timeShiftStartWorker?.dispose();
        _timeShiftStartWorker = null;
        _timeShiftClock.stop();
        return;
      }
      // 安卓 mpv 起播时音频 underrun 会把播放位置重启到窗口最早的分片，
      // 因此起播后短时间内主动跳到直播边缘；位置已经在边缘或用户
      // 自己拖动过之后就不再干预。
      final target = timeShiftAdoptTarget(
        positionSeconds: value,
        windowSeconds: window,
        attempts: _timeShiftStartAttempts,
        elapsed: _timeShiftClock.elapsed,
        sinceLastAttempt: _timeShiftLastAttempt,
      );
      if (target == null) {
        return;
      }
      _timeShiftStartAttempts++;
      _timeShiftLastAttempt = _timeShiftClock.elapsed;
      debugPrint('[LiveTimeshift] 起播位置 ${value}s 在窗口开头，拉到 $target');
      plPlayerController.seekTo(target, isSeek: false);
    });
  }

  LiveTimeshiftServer? _timeShiftServer;

  /// 只收集同一编码、画质和流路径的 HLS 节点，避免分片与 init 混用。
  List<String> _collectFmp4Urls(List<Stream> streams, CodecItem selected) =>
      liveTimeshiftSources(
        streams,
        selected: selected,
        hostOverride: VideoUtils.liveCdnUrl,
      );

  /// 准备时移服务器；返回时移播放列表地址，null 表示走普通直播。
  Future<String?>? _prepareTimeShift(String liveUrl, CodecItem selected) {
    if (!Pref.liveTimeShift) {
      debugPrint('[LiveTimeshift] skipped: preference off');
      return null;
    }
    if (!liveUrl.contains('index.m3u8')) {
      debugPrint(
        '[LiveTimeshift] skipped: not an HLS url: ${liveUrl.split('?').first}',
      );
      return null;
    }
    final urls = <String>{
      liveUrl,
      ..._collectFmp4Urls(stream, selected),
    }.toList();
    final previous = _timeShiftServer;
    _timeShiftServer = null;
    unawaited(previous?.dispose());
    final server = LiveTimeshiftServer(roomId: roomId, urls: urls);
    _timeShiftServer = server;
    server
      ..onWindowChanged = (int total) {
        // 后台探测回来时页面可能已经切走，别再碰已释放的状态
        if (isClosed || !identical(_timeShiftServer, server)) return;
        _enableTimeShift(server);
        // 只有还停在直播边缘时才跟随深度变化，避免打断用户回看
        if (server.baseOffset != 0) return;
        _applyTimeShiftTimeline(server);
      }
      // 普通直播间服务端没有回看窗口，靠边播边缓存的那几分钟支撑进度条
      ..onLocalWindowChanged = (int total) {
        if (isClosed || !identical(_timeShiftServer, server)) return;
        _enableTimeShift(server);
        if (server.baseOffset != 0) return;
        if (!plPlayerController.timeShiftEnabled.value) return;
        _applyTimeShiftTimeline(server, refreshBase: false);
      };
    _timeShiftStartAttempts = 0;
    _timeShiftLastAttempt = const Duration(seconds: -5);
    _timeShiftClock
      ..reset()
      ..start();
    debugPrint(
      '[LiveTimeshift] starting with ${urls.length} candidate urls, '
      'first: ${liveUrl.split('?').first}',
    );
    return server
        .start()
        .then((ok) {
          if (!ok) {
            debugPrint('[LiveTimeshift] start failed, fallback to plain live');
            if (identical(_timeShiftServer, server)) {
              _timeShiftServer = null;
            }
            return null;
          }
          // 起播后再补候选源，避免和首帧抢带宽。
          unawaited(
            Future<void>.delayed(
              const Duration(milliseconds: 1500),
              () => _augmentTimeShiftSources(server, selected),
            ),
          );
          return server.playlistUrl;
        })
        .timeout(
          const Duration(seconds: 10),
          onTimeout: () {
            debugPrint('[LiveTimeshift] start timeout, fallback to plain live');
            if (identical(_timeShiftServer, server)) {
              _timeShiftServer = null;
            }
            unawaited(server.dispose());
            return null;
          },
        );
  }

  /// 补充同一条流的 CDN 节点，不混入其它路径的序号空间。
  Future<void> _augmentTimeShiftSources(
    LiveTimeshiftServer server,
    CodecItem selected,
  ) async {
    if (server.probeDone && server.serverWindowSeconds <= 0) {
      // 服务端没有深历史时多抓 playinfo 只会白耗流量
      debugPrint('[LiveTimeshift] 无可回看历史，跳过补充候选源');
      return;
    }
    for (var i = 0; i < 6; i++) {
      if (!identical(_timeShiftServer, server)) return;
      final res = await LiveHttp.liveRoomInfo(
        roomId: roomId,
        qn: currentQn.value?.code,
      );
      if (res case Success(:final response)) {
        final playurl = response.playurlInfo?.playurl;
        if (playurl == null) continue;
        final urls = _collectFmp4Urls(playurl.stream, selected);
        if (urls.isNotEmpty) server.addSources(urls);
      } else {
        return;
      }
    }
  }

  Future<void> queryLiveInfoH5() async {
    final res = await LiveHttp.liveRoomInfoH5(roomId: roomId);
    if (res case Success(:final response)) {
      roomInfoH5.value = response;
      isEsportsRoom.value = response.roomInfo?.isEsportsArea ?? false;
      title.value = response.roomInfo?.title ?? '';
      watchedShow.value = response.watchedShow?.textLarge;
      videoPlayerServiceHandler?.onVideoDetailChange(response, roomId, heroTag);
    } else {
      res.toast();
    }
  }

  void _showDialog(String title) {
    showDialog(
      context: Get.context!,
      builder: (_) => AlertDialog(
        title: Text(title),
        actions: [
          TextButton(
            onPressed: Get.back,
            child: Text(
              '关闭',
              style: TextStyle(color: ThemeUtils.theme.colorScheme.outline),
            ),
          ),
          TextButton(
            onPressed: () {
              if (plPlayerController.isDesktopPip) {
                plPlayerController.exitDesktopPip();
              }
              Get
                ..back()
                ..back();
            },
            child: const Text('退出'),
          ),
        ],
      ),
    );
  }

  @override
  void onClose() {
    _stateLogger?.cancel();
    _stateLogger = null;
    _timeShiftDurationWorker?.dispose();
    _timeShiftDurationWorker = null;
    _timeShiftStartWorker?.dispose();
    _timeShiftStartWorker = null;
    _timeShiftSeekTimer?.cancel();
    final timeShiftServer = _timeShiftServer;
    _timeShiftServer = null;
    unawaited(timeShiftServer?.dispose());
    plPlayerController
      ..timeShiftEnabled.value = false
      ..timeShiftDuration = null
      ..timeShiftPositionBase = Duration.zero
      ..timeShiftSeek = null;
    plPlayerController.resolveTimeShiftSource = null;
    stopService();
    super.onClose();
  }

  Future<void>? changeQn(LiveQuality qn) {
    if (currentQn.value == qn) {
      return null;
    }
    currentQn.value = qn;
    return queryLiveUrl();
  }

  static final Map<int, List<PkBattleInfo>> _pkCache =
      <int, List<PkBattleInfo>>{};

  void _restorePkCache() {
    final List<PkBattleInfo>? cached = _pkCache[roomId];
    if (cached != null && cached.isNotEmpty) {
      pkBattles.value = cached;
    }
  }

  Future<void> _dumpPkDebug(String name, Map<String, dynamic> json) async {
    if (!_traceCmd) return;
    try {
      final Directory? dir = await getExternalStorageDirectory();
      if (dir == null) return;
      final File file = File(dir.path + '/pk_debug.txt');
      file.writeAsStringSync(
        name + ' ' + jsonEncode(json) + '\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {}
  }

  /// 诊断用：注入一条真实采集的 PK_INFO，验证玫瑰/面板/进房链路。
  void debugInjectPkInfo() {
    _updatePkInfo(<dynamic, dynamic>{
      'cmd': 'PK_INFO',
      'data': <String, dynamic>{
        'members': <dynamic>[
          <String, dynamic>{
            'uid': 3747583222615478,
            'uname': 'DebugSelf',
            'room_id': roomId,
          },
          <String, dynamic>{
            'uid': 3744996943465813,
            'uname': 'DebugRival',
            'room_id': 1747541484,
            'face': 'https://i1.hdslb.com/bfs/face/619ef3e592e2b3f0a2b2b8b1e0a1c4b.jpg',
          },
        ],
      },
    });
  }

  void _startPkPoll() {
    _pkPollTimer?.cancel();
    unawaited(_pollPkInfo());
    _pkPollTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => unawaited(_pollPkInfo()),
    );
  }

  Future<void> _pollPkInfo() async {
    if (isClosed) return;
    final Map<String, dynamic>? data = await LiveHttp.livePkInfo(
      roomId,
      uid: roomInfoH5.value?.roomInfo?.uid,
    );
    if (isClosed) return;
    final Object? members = data?['members'];
    if (const bool.fromEnvironment('PILI_LIVE_CMD')) {
      debugPrint(
        "PKPOLL: " +
            (data == null
                ? "null"
                : (members is List ? members.length.toString() : "-1")),
      );
    }
    if (data == null || members is! List || members.isEmpty) {
      return;
    }
    _updatePkInfo(<dynamic, dynamic>{
      'cmd': 'PK_INFO',
      'data': data,
    }, quiet: true);
  }

  void _updatePkInfo(Map<dynamic, dynamic> obj, {bool quiet = false}) {
    final Map<String, dynamic> json = obj.map(
      (key, value) => MapEntry(key.toString(), value),
    );
    if (!quiet) {
      unawaited(_dumpPkDebug('PK_INFO', json));
    }
    final int? selfUid = roomInfoH5.value?.roomInfo?.uid;
    final List<PkBattleInfo> items = PkBattleInfo.fromPkInfoList(
      json,
      selfUid: selfUid,
      selfRoomId: roomId,
    );
    if (!quiet) {
      unawaited(
        _dumpPkDebug('PARSED', <String, dynamic>{
          'selfUid': selfUid,
          'selfRoomId': roomId,
          'picked': <String>[
            for (final PkBattleInfo item in items)
              '${item.uname}/${item.roomId}',
          ],
        }),
      );
    }
    if (items.isEmpty) {
      return;
    }
    _pkClearTimer?.cancel();
    _pkClearTimer = null;
    // PK_INFO 是对端状态快照，直接替换。
    pkBattles.value = items;
    if (const bool.fromEnvironment('PILI_LIVE_CMD')) {
      debugPrint("PKSET: " + items.length.toString());
    }
    _pkCache[roomId] = items;
  }

  void _updatePkBattle(Map<dynamic, dynamic> obj) {
    final Map<String, dynamic> json = obj.map(
      (key, value) => MapEntry(key.toString(), value),
    );
    final PkBattleInfo next = PkBattleInfo.fromJson(json);
    _pkClearTimer?.cancel();
    _pkClearTimer = null;
    // 本房间自己的信息不作为「对方主播」展示。
    if (next.roomId == roomId) {
      return;
    }
    // PROCESS 消息只有票数，保留上一份房间与主播信息。
    if (next.roomId == null && pkBattle == null) {
      return;
    }
    final List<PkBattleInfo> merged = <PkBattleInfo>[next.merge(pkBattle)!];
    pkBattles.value = merged;
    _pkCache[roomId] = merged;
  }

  void _schedulePkClear() {
    _pkClearTimer?.cancel();
    _pkClearTimer = Timer(const Duration(seconds: 60), () {
      if (!isClosed) {
        pkBattles.value = const <PkBattleInfo>[];
        _pkCache.remove(roomId);
      }
    });
  }

  @pragma('vm:notify-debugger-on-exception')
  static const bool _traceCmd = bool.fromEnvironment('PILI_LIVE_CMD');

  final Set<String> _seenCmds = <String>{};

  @override
  void _handlePkEvent(dynamic obj) {
    if (_traceCmd) {
      final String cmd = obj['cmd'].toString();
      print('LIVECMD: $cmd');
      if (_seenCmds.add(cmd)) {
        final String raw = jsonEncode(obj);
        unawaited(
          _dumpPkDebug('CMD', <String, dynamic>{
            'cmd': cmd,
            'raw': raw.length > 2500 ? raw.substring(0, 2500) : raw,
          }),
        );
      }
      if (cmd.contains('PK') || cmd.contains('LINK') || cmd.contains('MULTI')) {
        unawaited(
          _dumpPkDebug('RAW', <String, dynamic>{
            'cmd': cmd,
            'raw': jsonEncode(obj),
          }),
        );
      }
      if (cmd.contains('PK') || cmd.contains('MULTI') || cmd.contains('LINK')) {
        // logcat 单行有长度上限，分片打印避免截断。
        final String raw = jsonEncode(obj);
        for (int i = 0; i < raw.length; i += 700) {
          final String part = raw.substring(
            i,
            math.min(i + 700, raw.length),
          );
          print('LIVEPK: $part');
        }
      }
    }
    final cmd = obj['cmd'];
    if (cmd == 'PK_INFO') {
      _updatePkInfo(obj);
    } else if (cmd is String && cmd.startsWith('PK_BATTLE')) {
      _updatePkBattle(obj);
      if (cmd.contains('END') || cmd.contains('SETTLE')) _schedulePkClear();
    }
  }

  void toastNotLogin() {
    SmartDialog.showToast('账号未登录');
  }

  void onSendDanmaku([bool fromEmote = false]) {
    if (kReleaseMode && !isMainLogin) {
      toastNotLogin();
      return;
    }
    getUserMedal();
    Get.key.currentState!.push(
      PublishRoute(
        barrierColor: Colors.transparent,
        pageBuilder: (context, animation, secondaryAnimation) {
          return Theme(
            data: ThemeUtils.darkTheme,
            child: LiveSendDmPanel(
              liveRoomController: this,
              items: savedDanmaku,
              autofocus: !fromEmote,
              panelType: fromEmote ? .emoji : .none,
              onSave: (msg) {
                if (msg.isEmpty) {
                  savedDanmaku?.clear();
                  savedDanmaku = null;
                } else {
                  savedDanmaku = msg.toList();
                }
              },
            ),
          );
        },
        transitionDuration: fromEmote
            ? const Duration(milliseconds: 400)
            : PlatformUtils.isDesktop
            ? const Duration(milliseconds: 350)
            : const Duration(milliseconds: 400),
      ),
    );
  }

  void onAtUser(DanmakuMsg item) {
    savedDanmaku = [
      RichTextItem.fromStart(
        '@${item.name} ',
        rawText: item.extra.mid.toString(),
        type: .at,
        id: item.extra.id.toString(),
      ),
    ];
    onSendDanmaku();
  }

  void reportSC(SuperChatItem item) {
    if (!isMainLogin) {
      toastNotLogin();
      return;
    }
    autoWrapReportDialog(
      Get.context!,
      ReportOptions.liveDanmakuReport,
      withContent: ReportOptions.liveDanmakuReportCheck,
      contentRequired: ReportOptions.liveDanmakuReportCheck,
      (reasonType, reasonDesc, banUid) {
        return LiveHttp.superChatReport(
          id: item.id,
          roomId: roomId,
          uid: item.uid,
          msg: item.message,
          reason: ReportOptions.liveDanmakuReport['']![reasonType]!,
          ts: item.ts,
          token: item.token,
        );
      },
    );
  }

  void toggleDanmaku() {
    final newVal = !plPlayerController.enableShowLiveDanmaku.rawValue;
    plPlayerController.enableShowLiveDanmaku.value = newVal;
    if (!plPlayerController.tempPlayerConf) {
      GStorage.setting.put(
        SettingBoxKey.enableShowLiveDanmaku,
        newVal,
      );
    }
  }
}
