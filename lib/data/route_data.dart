import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../core/geo.dart';

class BusStop {
  final String name;
  final GeoPoint point;
  const BusStop(this.name, this.point);
}

/// Bitta yo'nalish (masalan, "Qo'shkechik orqali"): assets/route.json dan.
class RouteData {
  /// Haydovchi ilovasi serverga yuboradigan nom (buses/UID/route).
  final String id;
  final String name;
  final List<BusStop> stops;
  final RoutePath path;

  RouteData(this.name, this.stops, this.path, {this.id = defaultId});

  /// Eski ilovalar shu nomni yuboradi: u birinchi yo'nalish hisoblanadi.
  static const defaultId = 'quva-fargona';

  static RouteData _fromMap(Map<String, dynamic> m) {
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
    return RouteData(m['name'] as String? ?? 'Yo\'nalish', stops, RoutePath(pts),
        id: m['id'] as String? ?? defaultId);
  }

  /// Fayldagi barcha yo'nalishlar (eski bitta yo'nalishli fayl ham o'qiladi).
  static List<RouteData> parseAll(String jsonText) {
    final m = jsonDecode(jsonText) as Map<String, dynamic>;
    final list = m['routes'] as List?;
    if (list == null) return [_fromMap(m)];
    return list.map((e) => _fromMap(e as Map<String, dynamic>)).toList();
  }

  /// Birinchi (asosiy) yo'nalish.
  static RouteData parse(String jsonText) => parseAll(jsonText).first;

  static Future<List<RouteData>> loadAll() async =>
      parseAll(await rootBundle.loadString('assets/route.json'));
}

/// Avtobus yuborgan yo'nalish nomi bo'yicha yo'nalishni topadi; noma'lum
/// bo'lsa (eski ilova) birinchisi.
RouteData routeFor(List<RouteData> routes, String? id) =>
    routes.firstWhere((r) => r.id == id, orElse: () => routes.first);
