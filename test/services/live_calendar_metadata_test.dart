import 'package:PiliPlus/models_new/space/space/reservation_card_list.dart';
import 'package:PiliPlus/services/live_calendar_metadata.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final seconds = DateTime.utc(2027, 1, 1).millisecondsSinceEpoch ~/ 1000;
  ReservationCardItem card(int sid, int? start) => ReservationCardItem(
    sid: sid,
    name: '直播',
    total: 1,
    isFollow: true,
    livePlanStartTime: start,
    dynamicId: '99',
  );
  test('viewer schedule matches exact SID among multiple reservations', () {
    final result = liveCalendarReservationFromCards(
      cards: [card(5, seconds + 3600), card(2, seconds)],
      accountId: '1',
      reserveId: '2',
    );
    expect(result?.key, '1:2');
    expect(result?.startTime.millisecondsSinceEpoch, seconds * 1000);
    expect(result?.url, 'https://t.bilibili.com/99');
  });
  test('missing SID cannot use another reservation time', () {
    expect(
      liveCalendarReservationFromCards(
        cards: [card(5, seconds)],
        accountId: '1',
        reserveId: '2',
      ),
      isNull,
    );
  });
  test('video or missing live schedule is not exported as live', () {
    for (final start in <int?>[null, 0, -1]) {
      expect(
        liveCalendarReservationFromCards(
          cards: [card(2, start)],
          accountId: '1',
          reserveId: '2',
        ),
        isNull,
      );
    }
  });
  test('dynamic URL is retained when supplied', () {
    expect(
      liveCalendarReservationFromCards(
        cards: [card(2, seconds)],
        accountId: '1',
        reserveId: '2',
        url: 'https://t.bilibili.com/42',
      )?.url,
      'https://t.bilibili.com/42',
    );
  });
}
