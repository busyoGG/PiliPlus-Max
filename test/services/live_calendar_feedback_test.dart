import 'package:PiliPlus/services/live_calendar_feedback.dart';
import 'package:PiliPlus/services/live_calendar_sync.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final result in LiveCalendarSyncResult.values) {
    for (final subscribed in [true, false]) {
      test('nonempty feedback for ${result.name}, subscribed=$subscribed', () {
        final message = liveCalendarResultMessage(
          result,
          subscribed: subscribed,
        );
        expect(message.trim(), isNotEmpty);
        if (result == LiveCalendarSyncResult.disabled ||
            result == LiveCalendarSyncResult.skipped ||
            result == LiveCalendarSyncResult.denied ||
            result == LiveCalendarSyncResult.failed) {
          expect(message, contains(subscribed ? '预约成功' : '已取消预约'));
          expect(message, isNot(contains('已同步到')));
          expect(message, isNot(contains('并删除对应')));
        }
      });
    }
  }
  test(
    'successful sync and removal explicitly confirm calendar operations',
    () {
      expect(
        liveCalendarResultMessage(
          LiveCalendarSyncResult.synced,
          subscribed: true,
        ),
        contains('已同步到系统日历'),
      );
      expect(
        liveCalendarResultMessage(
          LiveCalendarSyncResult.removed,
          subscribed: false,
        ),
        contains('删除对应日历日程'),
      );
    },
  );
  test('disabled and skipped cancellation are not silent', () {
    expect(
      liveCalendarResultMessage(
        LiveCalendarSyncResult.disabled,
        subscribed: true,
      ),
      contains('未开启日历同步'),
    );
    expect(
      liveCalendarResultMessage(
        LiveCalendarSyncResult.skipped,
        subscribed: false,
      ),
      contains('无需删除'),
    );
  });
}
