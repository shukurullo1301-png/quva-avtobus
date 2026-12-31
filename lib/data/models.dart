/// Haydovchi telefonidan keladigan bitta GPS nuqta.
/// Kalitlar qisqa: bitta nuqta 100 baytga yaqin bo'lishi uchun.
class BusPoint {
  final double lat;
  final double lng;

  /// Tezlik, m/s. Noma'lum bo'lsa 0.
  final double speed;

  /// Harakat yo'nalishi, gradus (0 = shimol).
  final double heading;

  /// GPS aniqligi, metr.
  final double accuracy;

  /// GPS vaqti, millisekund (epoch). Internet bo'lmagan paytdagi nuqta ham
  /// o'z vaqti bilan keladi, shuning uchun "oxirgi ko'ringan" aniq chiqadi.
  final int t;

  const BusPoint({
    required this.lat,
    required this.lng,
    this.speed = 0,
    this.heading = 0,
    this.accuracy = 0,
    required this.t,
  });

  Map<String, Object> toJson() => {
        'la': _r(lat, 6),
        'lo': _r(lng, 6),
        's': _r(speed, 1),
        'h': _r(heading, 0),
        'a': _r(accuracy, 0),
        't': t,
      };

  static BusPoint fromJson(Map<dynamic, dynamic> m) => BusPoint(
        lat: (m['la'] as num).toDouble(),
        lng: (m['lo'] as num).toDouble(),
        speed: (m['s'] as num? ?? 0).toDouble(),
        heading: (m['h'] as num? ?? 0).toDouble(),
        accuracy: (m['a'] as num? ?? 0).toDouble(),
        t: (m['t'] as num).toInt(),
      );

  static double _r(double v, int digits) {
    if (v.isNaN || v.isInfinite) return 0;
    final f = [1, 10, 100, 1000, 10000, 100000, 1000000][digits];
    return (v * f).round() / f;
  }
}

/// Yo'nalish: 1 = Quva → Farg'ona, -1 = Farg'ona → Quva.
enum TripDirection {
  forward(1, 'Quva → Farg\'ona'),
  backward(-1, 'Farg\'ona → Quva');

  final int code;
  final String label;
  const TripDirection(this.code, this.label);

  static TripDirection fromCode(Object? c) =>
      (c is num && c.toInt() == -1) ? TripDirection.backward : TripDirection.forward;
}

/// Yo'lovchi ko'radigan avtobus holati. Haydovchining ismi yoki telefoni
/// bu yerda yo'q va hech qachon saqlanmaydi.
class BusState {
  final String id;
  final String number;
  final TripDirection direction;
  final bool active;
  final BusPoint? point;

  /// Haydovchi tanlagan yo'nalish nomi (null: eski ilova, birinchi yo'nalish).
  final String? routeId;

  const BusState({
    required this.id,
    required this.number,
    required this.direction,
    required this.active,
    this.point,
    this.routeId,
  });

  static BusState fromJson(String id, Map<dynamic, dynamic> m) => BusState(
        id: id,
        number: (m['number'] as String?)?.trim().isNotEmpty == true
            ? m['number'] as String
            : 'Avtobus',
        direction: TripDirection.fromCode(m['dir']),
        active: m['active'] == true,
        point: m['p'] is Map ? BusPoint.fromJson(m['p'] as Map) : null,
        routeId: m['route'] is String ? m['route'] as String : null,
      );
}
