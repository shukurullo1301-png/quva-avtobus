import 'dart:convert';

import '../data/models.dart';

/// Navbatni telefonda saqlash uchun interfeys (testda xotiradagi variant).
abstract class QueueStore {
  Future<List<String>> load();
  Future<void> save(List<String> items);
}

/// Serverga yuborish uchun interfeys (testda soxta variant).
abstract class PointSender {
  /// Avtobusning eng oxirgi joyini yozadi (yo'lovchi aynan shuni ko'radi).
  Future<void> sendLatest(BusPoint p);

  /// Reys tarixiga bir nechta nuqta yozadi.
  Future<void> sendHistory(List<BusPoint> points);
}

/// Internet yo'q paytda nuqtalarni saqlab turadigan navbat.
///
/// Qoidalar:
/// - har bir yangi nuqta navbatga yoziladi va darhol diskka saqlanadi;
/// - navbat [maxSize] dan oshsa, eng eski nuqtalar tashlanadi;
/// - yuborishda avval eng oxirgi nuqta, keyin tarix to'plam bilan ketadi;
/// - yuborish xato bersa, yuborilmagan nuqtalar navbatda qoladi.
class OfflineQueue {
  static const int defaultMaxSize = 2000;
  static const int batchSize = 200;

  final QueueStore store;
  final int maxSize;
  final List<BusPoint> _items = [];
  bool _loaded = false;
  bool _flushing = false;

  /// Eng oxirgi nuqta serverga yetib borgan vaqtdagi nuqta.
  BusPoint? lastSent;

  OfflineQueue(this.store, {this.maxSize = defaultMaxSize});

  int get length => _items.length;
  bool get isEmpty => _items.isEmpty;
  List<BusPoint> get items => List.unmodifiable(_items);

  Future<void> init() async {
    if (_loaded) return;
    final raw = await store.load();
    for (final s in raw) {
      try {
        _items.add(BusPoint.fromJson(jsonDecode(s) as Map));
      } catch (_) {
        // Buzilgan yozuvni tashlab ketamiz.
      }
    }
    _items.sort((a, b) => a.t.compareTo(b.t));
    _loaded = true;
  }

  Future<void> add(BusPoint p) async {
    await init();
    _items.add(p);
    if (_items.length > maxSize) {
      _items.removeRange(0, _items.length - maxSize);
    }
    await _persist();
  }

  Future<void> _persist() =>
      store.save(_items.map((p) => jsonEncode(p.toJson())).toList());

  /// Navbatni yuboradi. Nechta nuqta yuborilganini qaytaradi.
  /// Xato bo'lsa, yuborilmaganlar navbatda qoladi va xato qayta otilmaydi.
  Future<int> flush(PointSender sender) async {
    await init();
    if (_items.isEmpty || _flushing) return 0;
    _flushing = true;
    var sent = 0;
    try {
      final latest = _items.last;
      if (lastSent == null || lastSent!.t < latest.t) {
        await sender.sendLatest(latest);
        lastSent = latest;
      }
      while (_items.isNotEmpty) {
        final n = _items.length < batchSize ? _items.length : batchSize;
        final batch = _items.sublist(0, n);
        await sender.sendHistory(batch);
        _items.removeRange(0, n);
        sent += n;
        await _persist();
      }
    } catch (_) {
      await _persist();
    } finally {
      _flushing = false;
    }
    return sent;
  }

  Future<void> clear() async {
    _items.clear();
    await _persist();
  }
}

/// Xotiradagi saqlash (testlar va veb-demo uchun).
class MemoryQueueStore implements QueueStore {
  List<String> data = [];
  int saves = 0;

  @override
  Future<List<String>> load() async => List.of(data);

  @override
  Future<void> save(List<String> items) async {
    data = List.of(items);
    saves++;
  }
}
