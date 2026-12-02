import 'package:PiliPlus/services/live_calendar_sync.dart';

/// Every successful reservation/cancellation receives explicit feedback,
/// including no-op calendar branches. Never imply an event was written/deleted
/// when the calendar operation was skipped or failed.
String liveCalendarResultMessage(
  LiveCalendarSyncResult result, {
  required bool subscribed,
}) => switch (result) {
  LiveCalendarSyncResult.synced => '预约成功，已同步到系统日历，提前 10 分钟提醒',
  LiveCalendarSyncResult.removed => '已取消预约，并删除对应日历日程',
  LiveCalendarSyncResult.disabled =>
    subscribed ? '预约成功；未开启日历同步，可在设置 → 其它设置中开启' : '已取消预约；未开启日历同步',
  LiveCalendarSyncResult.skipped =>
    subscribed ? '预约成功；未获取到有效的未来开播时间，未写入日历' : '已取消预约；没有本应用记录的对应日历日程，无需删除',
  LiveCalendarSyncResult.denied =>
    subscribed
        ? '预约成功；未获日历权限，未同步日历，可在系统设置授权后重新预约'
        : '已取消预约；未获日历权限，请在系统日历手动删除对应日程',
  LiveCalendarSyncResult.failed =>
    subscribed ? '预约成功；日历同步失败，请检查网络、日历权限及可写日历' : '已取消预约；日历删除失败，请在系统日历手动删除对应日程',
};
