import 'geo.dart';
import '../data/models.dart';

/// Taxminiy vaqt hisob-kitobi natijasi.
class EtaResult {
  /// Avtobus hozir taxminan turgan joy (eskirgan bo'lsa, oldinga surilgan).
  final GeoPoint estimatedPosition;

  /// Bekatgacha taxminiy daqiqa. Avtobus bekatdan o'tib ketgan bo'lsa null.
  final int? minutes;

  /// Avtobus bekatdan o'tib ketgan.
  final bool passed;

  /// Oxirgi GPS nuqtadan beri o'tgan daqiqa.
  final int lastSeenMinutes;

  /// Ma'lumot eskirgan (2 daqiqadan ko'p xabar kelmagan).
  final bool stale;

  /// Avtobus yo'nalish chizig'idan juda uzoqda (masalan, boshqa ko'chada).
  final bool offRoute;

  const EtaResult({
    required this.estimatedPosition,
    required this.minutes,
    required this.passed,
    required this.lastSeenMinutes,
    required this.stale,
    required this.offRoute,
  });
}

class EtaCalculator {
  /// Tezlik noma'lum yoki avtobus to'xtab turgan bo'lsa ishlatiladigan
  /// o'rtacha tezlik (bekatlardagi to'xtashlarni hisobga olgan): 30 km/soat.
  static const double defaultSpeedMps = 30 / 3.6;
  static const double minSpeedMps = 15 / 3.6;
  static const double maxSpeedMps = 70 / 3.6;

  /// Shundan ko'p vaqt xabar kelmasa, ma'lumot eskirgan hisoblanadi.
  static const Duration staleAfter = Duration(minutes: 2);

  /// Eskirgan avtobusni shundan ortiq oldinga surmaymiz.
  static const Duration maxExtrapolation = Duration(minutes: 10);

  /// Avtobus bekatdan shuncha metr o'tsa, "o'tib ketdi" deymiz.
  static const double passedToleranceM = 150;

  /// Chiziqdan shuncha metrdan uzoq bo'lsa, "yo'nalishdan tashqarida".
  static const double offRouteM = 1500;

  final RoutePath forwardPath;
  late final RoutePath _backwardPath = forwardPath.reversed();

  EtaCalculator(this.forwardPath);

  RoutePath pathFor(TripDirection d) =>
      d == TripDirection.forward ? forwardPath : _backwardPath;

  /// Hisob uchun ishlatiladigan tezlik: GPS tezligi oqilona oraliqda bo'lsa
  /// o'shani, aks holda o'rtacha tezlikni oladi.
  static double effectiveSpeed(double reportedMps) {
    if (reportedMps.isNaN || reportedMps < minSpeedMps) return defaultSpeedMps;
    return reportedMps > maxSpeedMps ? maxSpeedMps : reportedMps;
  }

  EtaResult estimate({
    required BusPoint point,
    required TripDirection direction,
    required GeoPoint stop,
    required DateTime now,
  }) {
    final path = pathFor(direction);
    final proj = path.project(GeoPoint(point.lat, point.lng));
    final stopAlong = path.project(stop).alongM;

    var elapsed = now.millisecondsSinceEpoch - point.t;
    if (elapsed < 0) elapsed = 0; // telefon soati biroz oldinda bo'lsa
    final lastSeenMinutes = elapsed ~/ 60000;
    final stale = elapsed > staleAfter.inMilliseconds;
    final offRoute = proj.offsetM > offRouteM;

    final speed = effectiveSpeed(point.speed);

    // Eskirgan bo'lsa, oxirgi tezlik bilan yo'l bo'ylab oldinga suramiz,
    // lekin 10 daqiqadan ortiq emas va bekatdan o'tkazib yubormaymiz.
    var along = proj.alongM;
    if (stale && !offRoute) {
      final extraMs = elapsed > maxExtrapolation.inMilliseconds
          ? maxExtrapolation.inMilliseconds
          : elapsed;
      along += speed * extraMs / 1000.0;
      if (proj.alongM <= stopAlong && along > stopAlong) along = stopAlong;
      if (along > path.lengthM) along = path.lengthM;
    }
    final estimatedPosition =
        (stale && !offRoute) ? path.pointAt(along) : GeoPoint(point.lat, point.lng);

    final passed = proj.alongM > stopAlong + passedToleranceM;
    int? minutes;
    if (!passed) {
      final remaining = stopAlong - along;
      minutes = remaining <= 0 ? 0 : (remaining / speed / 60.0).ceil();
    }

    return EtaResult(
      estimatedPosition: estimatedPosition,
      minutes: minutes,
      passed: passed,
      lastSeenMinutes: lastSeenMinutes,
      stale: stale,
      offRoute: offRoute,
    );
  }
}
