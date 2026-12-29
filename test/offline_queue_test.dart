import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:quva_avtobus/core/offline_queue.dart';
import 'package:quva_avtobus/data/models.dart';

class FakeSender implements PointSender {
  bool online = true;
  int failHistoryAfterBatches = -1; // -1: hech qachon
  final List<BusPoint> latest = [];
  final List<List<BusPoint>> history = [];

  @override
  Future<void> sendLatest(BusPoint p) async {
    if (!online) throw Exception('internet yo\'q');
    latest.add(p);
  }

  @override
  Future<void> sendHistory(List<BusPoint> points) async {
    if (!online) throw Exception('internet yo\'q');
    if (failHistoryAfterBatches >= 0 && history.length >= failHistoryAfterBatches) {
      throw Exception('aloqa uzildi');
    }
    history.add(List.of(points));
  }
}

BusPoint p(int t) => BusPoint(lat: 40.5, lng: 72.0, speed: 9, t: t);

void main() {
  test('internet yo\'q: nuqtalar navbatda qoladi va diskka yoziladi', () async {
    final store = MemoryQueueStore();
    final q = OfflineQueue(store);
    final s = FakeSender()..online = false;
    for (var i = 1; i <= 5; i++) {
      await q.add(p(i));
    }
    expect(await q.flush(s), 0);
    expect(q.length, 5);
    expect(store.data.length, 5);
  });

  test('aloqa qaytsa: avval eng oxirgi nuqta, keyin tarix tartib bilan', () async {
    final q = OfflineQueue(MemoryQueueStore());
    final s = FakeSender();
    for (var i = 1; i <= 5; i++) {
      await q.add(p(i));
    }
    expect(await q.flush(s), 5);
    expect(s.latest.single.t, 5);
    expect(s.history.single.map((e) => e.t), [1, 2, 3, 4, 5]);
    expect(q.isEmpty, isTrue);
  });

  test('ilova qayta ochilsa ham navbat saqlanib qoladi', () async {
    final store = MemoryQueueStore();
    final q1 = OfflineQueue(store);
    await q1.add(p(10));
    await q1.add(p(11));
    final q2 = OfflineQueue(store); // yangi ishga tushish
    await q2.init();
    expect(q2.items.map((e) => e.t), [10, 11]);
  });

  test('navbat chegarasidan oshsa eng eski nuqtalar tashlanadi', () async {
    final q = OfflineQueue(MemoryQueueStore(), maxSize: 3);
    for (var i = 1; i <= 5; i++) {
      await q.add(p(i));
    }
    expect(q.items.map((e) => e.t), [3, 4, 5]);
  });

  test('katta navbat 200 talik to\'plamlarga bo\'linadi', () async {
    final q = OfflineQueue(MemoryQueueStore());
    for (var i = 1; i <= 450; i++) {
      await q.add(p(i));
    }
    final s = FakeSender();
    expect(await q.flush(s), 450);
    expect(s.history.map((b) => b.length), [200, 200, 50]);
  });

  test('yarim yo\'lda uzilsa yuborilgani o\'chadi, qolgani qoladi', () async {
    final store = MemoryQueueStore();
    final q = OfflineQueue(store);
    for (var i = 1; i <= 450; i++) {
      await q.add(p(i));
    }
    final s = FakeSender()..failHistoryAfterBatches = 1;
    expect(await q.flush(s), 200);
    expect(q.length, 250);
    expect(q.items.first.t, 201);
    expect(store.data.length, 250);

    // Keyingi urinishda eng oxirgi nuqta qayta yuborilmaydi (allaqachon bor).
    final s2 = FakeSender();
    expect(await q.flush(s2), 250);
    expect(s2.latest, isEmpty);
    expect(q.isEmpty, isTrue);
  });

  test('yangi nuqta kelsa, eng oxirgisi yana yuboriladi', () async {
    final q = OfflineQueue(MemoryQueueStore());
    final s = FakeSender();
    await q.add(p(1));
    await q.flush(s);
    await q.add(p(2));
    await q.flush(s);
    expect(s.latest.map((e) => e.t), [1, 2]);
  });

  test('buzilgan yozuv tashlab ketiladi, qolgani o\'qiladi', () async {
    final store = MemoryQueueStore()
      ..data = ['{buzuq', jsonEncode(p(7).toJson())];
    final q = OfflineQueue(store);
    await q.init();
    expect(q.items.single.t, 7);
  });

  test('bitta nuqta kichik: 100 baytga yaqin', () {
    const pt = BusPoint(lat: 40.523612, lng: 72.071734, speed: 11.37, heading: 231.6, accuracy: 6.2, t: 1798473375274);
    final bytes = utf8.encode(jsonEncode(pt.toJson())).length;
    expect(bytes, lessThan(110));
  });
}
