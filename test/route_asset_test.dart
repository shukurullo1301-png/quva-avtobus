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
}
