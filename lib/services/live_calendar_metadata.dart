import 'package:PiliPlus/models_new/space/space/reservation_card_list.dart';
import 'package:PiliPlus/services/live_calendar_sync.dart';

/// Select the exact SID from the viewer-visible structured schedule.
/// Never use the creator editing endpoint or parse localized time labels.
LiveCalendarReservation? liveCalendarReservationFromCards({
  required Iterable<ReservationCardItem> cards,
  required String accountId,
  required String reserveId,
  String? url,
}) {
  for (final card in cards) {
    if (card.sid?.toString() != reserveId) continue;
    final seconds = card.livePlanStartTime;
    if (seconds == null || seconds <= 0) return null;
    return LiveCalendarReservation(
      accountId: accountId,
      reserveId: reserveId,
      title: card.name ?? '直播',
      startTime: DateTime.fromMillisecondsSinceEpoch(seconds * 1000),
      url:
          url ??
          (card.dynamicId == null
              ? 'https://live.bilibili.com'
              : 'https://t.bilibili.com/${card.dynamicId}'),
    );
  }
  return null;
}
