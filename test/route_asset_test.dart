import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quva_avtobus/core/geo.dart';
import 'package:quva_avtobus/data/route_data.dart';

void main() {
  test('yo\'nalish fayli haqiqiy yo\'l bo\'yicha chizilgan', () {
    final route = RouteData.parse(File('assets/route.json').readAsStringSync());
    // To'g'ri chiziq emas: ko'p nuqtali yo'l, uzunligi 25–40 km.
    expect(route.path.points.length, greaterThan(100));
    final km = route.path.lengthM / 1000;
    expect(km, inInclusiveRange(25, 40));
    // Bekatlar yo'lning boshida va oxirida (200 m ichida).
    expect(distanceM(route.path.points.first, route.stops.first.point), lessThan(200));
    expect(distanceM(route.path.points.last, route.stops.last.point), lessThan(200));
  });

  test('ikkala yo\'nalish o\'qiladi va yo\'l bo\'yicha', () {
    final all = RouteData.parseAll(File('assets/route.json').readAsStringSync());
    expect(all.map((r) => r.id), ['quva-fargona', 'talmazar']);
    final t = all[1];
    expect(t.name, 'Talmazar orqali');
    expect(t.path.points.length, greaterThan(100));
    expect(t.path.lengthM / 1000, inInclusiveRange(25, 40));
    for (final s in t.stops) {
      final nearest = t.path.points.map((p) => distanceM(p, s.point)).reduce((a, b) => a < b ? a : b);
      expect(nearest, lessThan(200), reason: s.name);
    }
    expect(t.stops.map((s) => s.name), contains('Talmazar'));
    // Noma'lum yoki eski nom birinchi yo'nalishga tushadi.
    expect(routeFor(all, null).id, 'quva-fargona');
    expect(routeFor(all, 'talmazar').id, 'talmazar');
  });
}
