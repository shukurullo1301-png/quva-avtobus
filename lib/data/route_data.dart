import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../core/geo.dart';

class BusStop {
  final String name;
  final GeoPoint point;
  const BusStop(this.name, this.point);
}

/// Yo'nalish ma'lumoti: assets/route.json faylidan o'qiladi.
class RouteData {
  final String name;
  final List<BusStop> stops;
  final RoutePath path;

  RouteData(this.name, this.stops, this.path);

  static RouteData parse(String jsonText) {
    final m = jsonDecode(jsonText) as Map<String, dynamic>;
    final stops = (m['stops'] as List)
        .map((s) => BusStop(
              s['name'] as String,
              GeoPoint((s['lat'] as num).toDouble(), (s['lng'] as num).toDouble()),
            ))
        .toList();
    final rawPath = (m['path'] as List? ?? const []);
    final pts = rawPath.isEmpty
        ? stops.map((s) => s.point).toList()
        : rawPath
            .map((e) => GeoPoint((e[0] as num).toDouble(), (e[1] as num).toDouble()))
            .toList();
    return RouteData(m['name'] as String? ?? 'Yo\'nalish', stops, RoutePath(pts));
  }

  static Future<RouteData> load() async =>
      parse(await rootBundle.loadString('assets/route.json'));
}
