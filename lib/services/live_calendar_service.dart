import 'dart:io' show Platform;

import 'package:PiliPlus/http/member.dart';
import 'package:PiliPlus/services/live_calendar_metadata.dart';
import 'package:PiliPlus/services/live_calendar_feedback.dart';
import 'package:PiliPlus/services/live_calendar_sync.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class _CalendarBackend implements LiveCalendarBackend {
  static const channel = MethodChannel('com.max.piliplus/live_calendar');
  @override
  Future<bool> requestAccess() async =>
      await channel.invokeMethod<bool>('requestAccess') ?? false;
  @override
  Future<String> upsert(
    LiveCalendarReservation reservation,
    String? eventId,
  ) async {
    final id = await channel.invokeMethod<String>('upsert', {
      ...reservation.arguments,
      'eventId': ?eventId,
    });
    if (id == null || id.isEmpty) throw StateError('Missing calendar event id');
    return id;
  }

  @override
  Future<void> delete(String key, String? eventId) =>
      channel.invokeMethod<void>('delete', {'key': key, 'eventId': ?eventId});
}

class _CalendarStore implements LiveCalendarStore {
  String _key(String key) => 'liveCalendarEvent:$key';
  @override
  String? eventId(String key) => GStorage.setting.get(_key(key)) as String?;
  @override
  Future<void> save(String key, String id) =>
      GStorage.setting.put(_key(key), id);
  @override
  Future<void> remove(String key) => GStorage.setting.delete(_key(key));
}

abstract final class LiveCalendarService {
  static const _diagnostics = bool.fromEnvironment('LIVE_CALENDAR_DIAGNOSTICS');
  static void trace(String message) {
    if (_diagnostics) debugPrint('[LiveCalendar] $message');
  }

  static bool get supported => Platform.isAndroid || Platform.isIOS;
  static bool? get enabled =>
      GStorage.setting.get(SettingBoxKey.liveCalendarSync) as bool?;
  static final _sync = LiveCalendarSync(
    backend: _CalendarBackend(),
    store: _CalendarStore(),
    isEnabled: () => enabled,
    confirmEnable: () async {
      final context = Get.context;
      trace('opt-in context=${context != null}');
      if (context == null) return false;
      final value = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('同步直播预约到日历？'),
          content: const Text(
            '今后在本应用预约直播成功后，将添加到系统默认可写日历，并提前 10 分钟提醒。取消预约时删除本功能创建的日程。需要日历读写权限；拒绝不影响预约。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('暂不开启'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('开启同步'),
            ),
          ],
        ),
      );
      trace('opt-in value=$value');
      if (value != null) await setEnabled(value);
      return value == true;
    },
  );

  static Future<void> setEnabled(bool value) =>
      GStorage.setting.put(SettingBoxKey.liveCalendarSync, value);

  /// Called only after the official reservation request succeeds.
  /// Existing reservations elsewhere are not fetched or bulk-imported.
  static Future<void> onReservationChanged({
    required Object? reserveId,
    required String accountId,
    required bool subscribed,
    String? title,
    int? authorMid,
    int? startSeconds,
    String? url,
    bool liveHint = false,
  }) async {
    trace(
      'change subscribed=$subscribed sid=$reserveId enabled=$enabled liveHint=$liveHint start=$startSeconds accountValid=${RegExp(r'^[0-9]+$').hasMatch(accountId)}',
    );
    if (!supported || reserveId == null) {
      SmartDialog.showToast(subscribed ? '预约成功；未同步日历' : '已取消预约');
      return;
    }
    final result = await _sync.update(
      accountId: accountId,
      reserveId: reserveId.toString(),
      subscribed: subscribed,
      loadReservation: () async {
        if (liveHint && startSeconds != null && startSeconds > 0) {
          return LiveCalendarReservation(
            accountId: accountId,
            reserveId: reserveId.toString(),
            title: title ?? '直播',
            startTime: DateTime.fromMillisecondsSinceEpoch(startSeconds * 1000),
            url: url ?? 'https://live.bilibili.com',
          );
        }
        if (authorMid == null || authorMid <= 0) return null;
        // The dynamic card carries only a display label. Fetch the same
        // viewer-facing space schedule used by the member page, matched by SID.
        final response = await MemberHttp.space(mid: authorMid)
            .timeout(const Duration(seconds: 10));
        trace('viewer.metadata success=${response.isSuccess}');
        if (!response.isSuccess) {
          throw StateError('Viewer schedule unavailable');
        }
        final cards = response.data.reservationCardList ?? [];
        final reservation = liveCalendarReservationFromCards(
          cards: cards,
          accountId: accountId,
          reserveId: reserveId.toString(),
          url: url,
        );
        trace(
          'viewer.schedule count=${cards.length} matched=${reservation != null} start=${reservation?.startTime.millisecondsSinceEpoch}',
        );
        return reservation;
      },
    );
    trace('finished result=${result.name}');
    SmartDialog.showToast(
      liveCalendarResultMessage(result, subscribed: subscribed),
    );
  }
}
