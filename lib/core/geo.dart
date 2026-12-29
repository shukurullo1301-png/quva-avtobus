import 'dart:math' as math;

/// Oddiy koordinata (kenglik, uzunlik). Tashqi paketlarga bog'liq emas,
/// shuning uchun testlarda bemalol ishlatiladi.
class GeoPoint {
  final double lat;
  final double lng;
  const GeoPoint(this.lat, this.lng);

  @override
  String toString() => 'GeoPoint($lat, $lng)';
}

const double _earthRadiusM = 6371000.0;

double _rad(double deg) => deg * math.pi / 180.0;

/// Ikki nuqta orasidagi masofa (metr), haversine formulasi.
double distanceM(GeoPoint a, GeoPoint b) {
  final dLat = _rad(b.lat - a.lat);
  final dLng = _rad(b.lng - a.lng);
  final h = math.pow(math.sin(dLat / 2), 2) +
      math.cos(_rad(a.lat)) * math.cos(_rad(b.lat)) * math.pow(math.sin(dLng / 2), 2);
  return 2 * _earthRadiusM * math.asin(math.min(1.0, math.sqrt(h)));
}

/// Nuqtaning yo'nalish chizig'idagi proyeksiyasi.
class RouteProjection {
  /// Yo'l boshidan proyeksiyagacha masofa (metr).
  final double alongM;

  /// Nuqtadan chiziqqacha bo'lgan masofa (metr).
  final double offsetM;
  const RouteProjection(this.alongM, this.offsetM);
}

/// Yo'nalish chizig'i (polyline). Har bir nuqtagacha jamlangan masofani
/// saqlaydi, shuning uchun "yo'l bo'ylab qancha qoldi" tez hisoblanadi.
class RoutePath {
  final List<GeoPoint> points;
  final List<double> _cum;

  RoutePath(List<GeoPoint> pts)
      : points = List.unmodifiable(pts),
        _cum = _cumulative(pts) {
    if (pts.length < 2) {
      throw ArgumentError('Yo\'nalish kamida 2 nuqtadan iborat bo\'lishi kerak');
    }
  }

  static List<double> _cumulative(List<GeoPoint> pts) {
    final out = <double>[0];
    for (var i = 1; i < pts.length; i++) {
      out.add(out.last + distanceM(pts[i - 1], pts[i]));
    }
    return out;
  }

  double get lengthM => _cum.last;

  RoutePath reversed() => RoutePath(points.reversed.toList());

  /// Nuqtani chiziqqa proyeksiya qiladi. Kichik masofalarda (bir necha km)
  /// tekis yaqinlashuv yetarli aniq.
  RouteProjection project(GeoPoint p) {
    var bestAlong = 0.0;
    var bestOffset = double.infinity;
    for (var i = 0; i < points.length - 1; i++) {
      final a = points[i];
      final b = points[i + 1];
      // Lokal tekis koordinatalar (metr), a nuqta markaz.
      final kx = _earthRadiusM * math.cos(_rad(a.lat)) * math.pi / 180.0;
      const ky = _earthRadiusM * math.pi / 180.0;
      final bx = (b.lng - a.lng) * kx;
      final by = (b.lat - a.lat) * ky;
      final px = (p.lng - a.lng) * kx;
      final py = (p.lat - a.lat) * ky;
      final segLen2 = bx * bx + by * by;
      var t = segLen2 == 0 ? 0.0 : (px * bx + py * by) / segLen2;
      t = t.clamp(0.0, 1.0);
      final dx = px - t * bx;
      final dy = py - t * by;
      final off = math.sqrt(dx * dx + dy * dy);
      if (off < bestOffset) {
        bestOffset = off;
        bestAlong = _cum[i] + t * (_cum[i + 1] - _cum[i]);
      }
    }
    return RouteProjection(bestAlong, bestOffset);
  }

  /// Yo'l boshidan [alongM] metr uzoqlikdagi nuqta.
  GeoPoint pointAt(double alongM) {
    if (alongM <= 0) return points.first;
    if (alongM >= lengthM) return points.last;
    var i = 0;
    while (i < _cum.length - 2 && _cum[i + 1] < alongM) {
      i++;
    }
    final segLen = _cum[i + 1] - _cum[i];
    final t = segLen == 0 ? 0.0 : (alongM - _cum[i]) / segLen;
    final a = points[i];
    final b = points[i + 1];
    return GeoPoint(a.lat + (b.lat - a.lat) * t, a.lng + (b.lng - a.lng) * t);
  }
}
