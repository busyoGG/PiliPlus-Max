import 'dart:async';

import 'package:PiliPlus/services/live_calendar_sync.dart';
import 'package:flutter_test/flutter_test.dart';

class _Backend implements LiveCalendarBackend {
  bool granted = true;
  bool fail = false;
  int permissions = 0;
  final events = <String, LiveCalendarReservation>{};
  final deleted = <String>[];
  Completer<void>? hold;
  @override
  Future<bool> requestAccess() async {
    permissions++;
    return granted;
  }

  @override
  Future<String> upsert(LiveCalendarReservation item, String? eventId) async {
    await hold?.future;
    if (fail) throw StateError('No writable calendar');
    final id = eventId ?? 'event-${events.length + 1}';
    events[id] = item;
    return id;
  }

  @override
  Future<void> delete(String key, String? eventId) async {
    if (fail) throw StateError('Deletion failed');
    if (events[eventId]?.key == key) events.remove(eventId);
    deleted.add(key);
  }
}

class _Store implements LiveCalendarStore {
  final ids = <String, String>{};
  @override
  String? eventId(String key) => ids[key];
  @override
  Future<void> save(String key, String id) async {
    ids[key] = id;
  }

  @override
  Future<void> remove(String key) async {
    ids.remove(key);
  }
}

void main() {
  final now = DateTime.utc(2026, 12, 3, 12);
  late _Backend backend;
  late _Store store;
  late LiveCalendarSync sync;
  bool? enabled;
  int prompts = 0;
  LiveCalendarReservation reservation({
    String account = '1',
    String id = '2',
    DateTime? start,
  }) => LiveCalendarReservation(
    accountId: account,
    reserveId: id,
    title: '开播',
    startTime: start ?? now.add(const Duration(hours: 2)),
    url: 'https://t.bilibili.com/42',
  );
  Future<LiveCalendarSyncResult> update({
    bool subscribed = true,
    String account = '1',
    String id = '2',
    LiveCalendarReservation? item,
  }) => sync.update(
    accountId: account,
    reserveId: id,
    subscribed: subscribed,
    loadReservation: () async => item ?? reservation(account: account, id: id),
  );
  setUp(() {
    backend = _Backend();
    store = _Store();
    enabled = true;
    prompts = 0;
    sync = LiveCalendarSync(
      backend: backend,
      store: store,
      isEnabled: () => enabled,
      confirmEnable: () async {
        prompts++;
        enabled = true;
        return true;
      },
      now: () => now,
    );
  });
  test('first valid live reservation asks opt-in and remembers it', () async {
    enabled = null;
    expect(await update(), LiveCalendarSyncResult.synced);
    expect(await update(id: '3'), LiveCalendarSyncResult.synced);
    expect(prompts, 1);
    expect(backend.events.length, 2);
  });
  test('disabled sync does not load metadata or request permission', () async {
    enabled = false;
    expect(
      await sync.update(
        accountId: '1',
        reserveId: '2',
        subscribed: true,
        loadReservation: () => throw StateError('Must not fetch'),
      ),
      LiveCalendarSyncResult.disabled,
    );
    expect(backend.permissions, 0);
  });
  test(
    'duplicate subscription updates one event and future start time',
    () async {
      await update();
      final id = store.ids['1:2'];
      final later = reservation(start: now.add(const Duration(hours: 4)));
      await update(item: later);
      expect(store.ids['1:2'], id);
      expect(backend.events, {id: later});
    },
  );
  test('cancellation deletes tracked event even if sync disabled', () async {
    await update();
    await update(id: '3');
    enabled = false;
    expect(await update(subscribed: false), LiveCalendarSyncResult.removed);
    expect(store.ids.containsKey('1:2'), false);
    expect(backend.events.values.single.reserveId, '3');
    expect(await update(subscribed: false), LiveCalendarSyncResult.skipped);
    expect(backend.deleted, ['1:2']);
  });
  test('other account with same reservation id is a different event', () async {
    await update();
    await update(account: '99');
    expect(store.ids.keys, containsAll(['1:2', '99:2']));
    await update(subscribed: false, account: '99');
    expect(backend.events.values.single.accountId, '1');
  });
  test('permission denial is non-fatal and creates nothing', () async {
    backend.granted = false;
    expect(await update(), LiveCalendarSyncResult.denied);
    expect(store.ids, isEmpty);
    expect(backend.events, isEmpty);
  });
  test('denied cancellation retains mapping for a later retry', () async {
    await update();
    backend.granted = false;
    expect(await update(subscribed: false), LiveCalendarSyncResult.denied);
    expect(store.ids, isNotEmpty);
    backend.granted = true;
    expect(await update(subscribed: false), LiveCalendarSyncResult.removed);
  });
  test('calendar errors do not poison later operations', () async {
    backend.fail = true;
    expect(await update(), LiveCalendarSyncResult.failed);
    backend.fail = false;
    expect(await update(), LiveCalendarSyncResult.synced);
  });
  test(
    'missing live schedule skips video reservations without permissions',
    () async {
      expect(
        await sync.update(
          accountId: '1',
          reserveId: '2',
          subscribed: true,
          loadReservation: () async => null,
        ),
        LiveCalendarSyncResult.skipped,
      );
      expect(backend.permissions, 0);
    },
  );
  test('past start and mismatched key cannot create events', () async {
    expect(
      await update(item: reservation(start: now)),
      LiveCalendarSyncResult.skipped,
    );
    expect(
      await update(item: reservation(account: '5')),
      LiveCalendarSyncResult.skipped,
    );
    expect(backend.permissions, 0);
  });
  test('quick cancellation waits for the in-flight calendar insert', () async {
    backend.hold = Completer<void>();
    final create = update();
    await Future<void>.delayed(Duration.zero);
    final cancel = update(subscribed: false);
    expect(backend.deleted, isEmpty);
    backend.hold!.complete();
    expect(await create, LiveCalendarSyncResult.synced);
    expect(await cancel, LiveCalendarSyncResult.removed);
    expect(backend.events, isEmpty);
    expect(store.ids, isEmpty);
  });
  test('declining first-time opt-in never requests calendar access', () async {
    enabled = null;
    sync = LiveCalendarSync(
      backend: backend,
      store: store,
      isEnabled: () => enabled,
      confirmEnable: () async => false,
      now: () => now,
    );
    expect(await update(), LiveCalendarSyncResult.disabled);
    expect(backend.permissions, 0);
  });
  test('invalid IDs do not reach the native calendar', () async {
    expect(await update(account: 'bad:key'), LiveCalendarSyncResult.skipped);
    expect(backend.permissions, 0);
  });
  test('metadata failure never escapes to the reservation button', () async {
    expect(
      await sync.update(
        accountId: '1',
        reserveId: '2',
        subscribed: true,
        loadReservation: () => throw StateError('Network failure'),
      ),
      LiveCalendarSyncResult.failed,
    );
    expect(backend.permissions, 0);
  });
  test('failed deletion retains event mapping', () async {
    await update();
    backend.fail = true;
    expect(await update(subscribed: false), LiveCalendarSyncResult.failed);
    expect(store.ids, isNotEmpty);
  });
  test('timestamps retain instant; estimated duration is one hour', () {
    final item = reservation(
      start: DateTime.parse('2026-12-04T20:00:00+08:00'),
    );
    expect(
      item.arguments['start'],
      DateTime.utc(2026, 12, 4, 12).millisecondsSinceEpoch,
    );
    expect(item.endTime.difference(item.startTime), const Duration(hours: 1));
    expect(item.arguments['description'], contains('以实际直播为准'));
  });
}
