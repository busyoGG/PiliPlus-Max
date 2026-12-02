/// Testable calendar synchronization policy. No network, UI or platform access.
class LiveCalendarReservation {
  const LiveCalendarReservation({
    required this.accountId,
    required this.reserveId,
    required this.title,
    required this.startTime,
    this.url = 'https://live.bilibili.com',
  });

  final String accountId;
  final String reserveId;
  final String title;
  final DateTime startTime;
  final String url;
  String get key => '$accountId:$reserveId';
  DateTime get endTime => startTime.add(const Duration(hours: 1));
  Map<String, Object> get arguments => {
    'key': key,
    'title': '直播预约：$title',
    'start': startTime.millisecondsSinceEpoch,
    'end': endTime.millisecondsSinceEpoch,
    'url': url,
    'description': '哔哩哔哩直播预约\n$url\n结束时间暂按开播后 1 小时估计，以实际直播为准。',
  };
}

abstract interface class LiveCalendarBackend {
  Future<bool> requestAccess();
  Future<String> upsert(LiveCalendarReservation reservation, String? eventId);
  Future<void> delete(String key, String? eventId);
}

abstract interface class LiveCalendarStore {
  String? eventId(String key);
  Future<void> save(String key, String id);
  Future<void> remove(String key);
}

enum LiveCalendarSyncResult {
  synced,
  removed,
  disabled,
  skipped,
  denied,
  failed,
}

class LiveCalendarSync {
  LiveCalendarSync({
    required this.backend,
    required this.store,
    required this.isEnabled,
    required this.confirmEnable,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now;

  final LiveCalendarBackend backend;
  final LiveCalendarStore store;
  final bool? Function() isEnabled;
  final Future<bool> Function() confirmEnable;
  final DateTime Function() now;
  Future<void> _pending = Future.value();

  /// Serialize toggles, including permission dialogs, to avoid duplicate events
  /// and a slow subscribe finishing after a newer cancellation.
  Future<LiveCalendarSyncResult> update({
    required String accountId,
    required String reserveId,
    required bool subscribed,
    required Future<LiveCalendarReservation?> Function() loadReservation,
  }) {
    final task = _pending.then(
      (_) => _update(
        accountId: accountId,
        reserveId: reserveId,
        subscribed: subscribed,
        loadReservation: loadReservation,
      ),
    );
    _pending = task.then<void>((_) {});
    return task;
  }

  Future<LiveCalendarSyncResult> _update({
    required String accountId,
    required String reserveId,
    required bool subscribed,
    required Future<LiveCalendarReservation?> Function() loadReservation,
  }) async {
    try {
      if (!RegExp(r'^[0-9]+$').hasMatch(accountId) ||
          !RegExp(r'^[0-9]+$').hasMatch(reserveId)) {
        return LiveCalendarSyncResult.skipped;
      }
      final key = '$accountId:$reserveId';
      final id = store.eventId(key);
      if (!subscribed) {
        // Disabling new synchronizations must not orphan our tracked events.
        if (id == null) return LiveCalendarSyncResult.skipped;
        if (!await backend.requestAccess()) {
          return LiveCalendarSyncResult.denied;
        }
        await backend.delete(key, id);
        await store.remove(key);
        return LiveCalendarSyncResult.removed;
      }
      if (isEnabled() == false) return LiveCalendarSyncResult.disabled;
      final reservation = await loadReservation();
      if (reservation == null ||
          reservation.key != key ||
          !reservation.startTime.isAfter(now())) {
        return LiveCalendarSyncResult.skipped;
      }
      if (isEnabled() == false ||
          (isEnabled() == null && !await confirmEnable())) {
        return LiveCalendarSyncResult.disabled;
      }
      if (!await backend.requestAccess()) return LiveCalendarSyncResult.denied;
      final eventId = await backend.upsert(reservation, id);
      await store.save(key, eventId);
      return LiveCalendarSyncResult.synced;
    } catch (_) {
      // Calendar failure never changes the successful Bilibili reservation.
      return LiveCalendarSyncResult.failed;
    }
  }
}
