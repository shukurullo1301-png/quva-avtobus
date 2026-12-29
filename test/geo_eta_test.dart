import 'package:flutter_test/flutter_test.dart';
import 'package:quva_avtobus/core/eta.dart';
import 'package:quva_avtobus/core/geo.dart';
import 'package:quva_avtobus/data/models.dart';

void main() {
  // Sharqdan g'arbga to'g'ri chiziq, taxminan 10 km (shu kenglikda
  // 0.01 gradus uzunlik ≈ 846 m).
  const start = GeoPoint(40.45, 72.00);
  const end = GeoPoint(40.45, 71.882);
  final path = RoutePath([start, const GeoPoint(40.45, 71.94), end]);
  final calc = EtaCalculator(path);
  final now = DateTime.utc(2026, 12, 28, 10, 0);

  BusPoint at(double lng, {double speed = 10, Duration ago = Duration.zero}) => BusPoint(
        lat: 40.45,
        lng: lng,
        speed: speed,
        t: now.subtract(ago).millisecondsSinceEpoch,
      );

  group('geo', () {
    test('masofa taxminan to\'g\'ri', () {
      final d = distanceM(start, end);
      expect(d, closeTo(10000, 100));
      expect(path.lengthM, closeTo(d, 1));
    });

    test('proyeksiya yo\'l bo\'ylab masofani beradi', () {
      final p = path.project(const GeoPoint(40.451, 71.97));
      expect(p.alongM, closeTo(distanceM(start, const GeoPoint(40.45, 71.97)), 20));
      expect(p.offsetM, closeTo(111, 5));
    });

    test('pointAt chiziq ustidagi nuqtani beradi', () {
      final mid = path.pointAt(path.lengthM / 2);
      expect(mid.lat, closeTo(40.45, 1e-6));
      expect(mid.lng, closeTo(71.941, 0.001));
      expect(path.pointAt(-5).lng, start.lng);
      expect(path.pointAt(1e9).lng, end.lng);
    });
  });

  group('ETA', () {
    test('yangi nuqta: qolgan masofa / tezlik', () {
      // Avtobus boshida, bekat oxirida: 10 km, 10 m/s => 1000 s => 17 daqiqa.
      final r = calc.estimate(
          point: at(72.00), direction: TripDirection.forward, stop: end, now: now);
      expect(r.passed, isFalse);
      expect(r.stale, isFalse);
      expect(r.minutes, inInclusiveRange(16, 17));
      expect(r.lastSeenMinutes, 0);
    });

    test('to\'xtab turgan avtobus uchun o\'rtacha tezlik ishlatiladi', () {
      final r = calc.estimate(
          point: at(72.00, speed: 0), direction: TripDirection.forward, stop: end, now: now);
      // 10 km / 30 km/soat = 20 daqiqa.
      expect(r.minutes, inInclusiveRange(19, 20));
    });

    test('juda katta GPS tezligi chegaralanadi', () {
      expect(EtaCalculator.effectiveSpeed(100), EtaCalculator.maxSpeedMps);
      expect(EtaCalculator.effectiveSpeed(double.nan), EtaCalculator.defaultSpeedMps);
    });

    test('bekatdan o\'tib ketgan avtobus', () {
      final r = calc.estimate(
          point: at(71.90), direction: TripDirection.forward, stop: const GeoPoint(40.45, 71.95), now: now);
      expect(r.passed, isTrue);
      expect(r.minutes, isNull);
    });

    test('teskari yo\'nalish: Farg\'onadan Quvaga', () {
      // Avtobus g'arb chetida, sharqqa ketyapti; bekat sharq chetida.
      final r = calc.estimate(
          point: at(71.882), direction: TripDirection.backward, stop: start, now: now);
      expect(r.passed, isFalse);
      expect(r.minutes, inInclusiveRange(16, 17));
      // Xuddi shu holat oldinga yo'nalishda: avtobus allaqachon o'tib ketgan.
      final f = calc.estimate(
          point: at(71.882), direction: TripDirection.forward, stop: start, now: now);
      expect(f.passed, isTrue);
    });

    test('eskirgan nuqta oldinga suriladi va oxirgi ko\'ringan vaqt chiqadi', () {
      final r = calc.estimate(
          point: at(72.00, ago: const Duration(minutes: 5)),
          direction: TripDirection.forward,
          stop: end,
          now: now);
      expect(r.stale, isTrue);
      expect(r.lastSeenMinutes, 5);
      // 5 daqiqa * 10 m/s = 3 km oldinga, qolgani 7 km => 12 daqiqa.
      expect(r.minutes, inInclusiveRange(11, 12));
      expect(distanceM(start, r.estimatedPosition), closeTo(3000, 60));
    });

    test('surish 10 daqiqadan oshmaydi va bekatdan o\'tkazmaydi', () {
      final r = calc.estimate(
          point: at(72.00, ago: const Duration(minutes: 40)),
          direction: TripDirection.forward,
          stop: end,
          now: now);
      expect(r.lastSeenMinutes, 40);
      // 10 daqiqa * 10 m/s = 6 km.
      expect(distanceM(start, r.estimatedPosition), closeTo(6000, 100));

      final near = calc.estimate(
          point: at(71.90, ago: const Duration(minutes: 10)),
          direction: TripDirection.forward,
          stop: end,
          now: now);
      expect(near.minutes, 0);
      expect(near.passed, isFalse);
    });

    test('yangi nuqta joyidan surilmaydi', () {
      final r = calc.estimate(
          point: at(71.95, ago: const Duration(seconds: 30)),
          direction: TripDirection.forward,
          stop: end,
          now: now);
      expect(r.estimatedPosition.lng, 71.95);
    });

    test('yo\'nalishdan uzoqdagi avtobus belgilanadi', () {
      final r = calc.estimate(
          point: const BusPoint(lat: 40.50, lng: 71.95, speed: 10, t: 0),
          direction: TripDirection.forward,
          stop: end,
          now: DateTime.fromMillisecondsSinceEpoch(0));
      expect(r.offRoute, isTrue);
    });

    test('telefon soati oldinda bo\'lsa ham manfiy vaqt chiqmaydi', () {
      final r = calc.estimate(
          point: at(72.00, ago: const Duration(minutes: -3)),
          direction: TripDirection.forward,
          stop: end,
          now: now);
      expect(r.lastSeenMinutes, 0);
      expect(r.stale, isFalse);
    });
  });
}
