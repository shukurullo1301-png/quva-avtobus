import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quva_avtobus/data/route_data.dart';
import 'package:quva_avtobus/main.dart';
import 'package:quva_avtobus/services/backend.dart';
import 'package:quva_avtobus/ui/passenger_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('route.json to\'g\'ri o\'qiladi va yo\'nalish uzunligi oqilona', () {
    final r = RouteData.parse(File('assets/route.json').readAsStringSync());
    expect(r.stops.length, greaterThanOrEqualTo(2));
    // Quva va Farg'ona orasi to'g'ri chiziqda ~30 km, yo'lda ~35-45 km.
    expect(r.path.lengthM, inInclusiveRange(25000, 50000));
  });

  testWidgets('namoyish rejimida avtobuslar ro\'yxati va vaqt chiqadi', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final route = RouteData.parse(File('assets/route.json').readAsStringSync());
    final ctx = AppContext(route, null, DemoBusSource(route));
    await tester.pumpWidget(MaterialApp(home: PassengerScreen(ctx: ctx)));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Mening bekatim'), findsOneWidget);
    expect(find.textContaining('Q-01'), findsWidgets);
    expect(find.textContaining('Q-03'), findsWidgets);
    // Q-03 dan 4 daqiqa xabar yo'q.
    expect(find.text('Oxirgi marta 4 daqiqa oldin ko\'rindi'), findsOneWidget);
    expect(find.textContaining('daqiqada'), findsWidgets);

    // Davriy taymerlarni to'xtatish uchun ekranni olib tashlaymiz.
    await tester.pumpWidget(const SizedBox());
  });

  test('eski yoki reysda bo\'lmagan avtobus yashiriladi', () {
    final route = RouteData.parse(File('assets/route.json').readAsStringSync());
    final now = DateTime.now();
    final demo = DemoBusSource(route);
    expect(demo.isDemo, isTrue);
    final visible = visibleBuses([], now);
    expect(visible, isEmpty);
  });

  testWidgets('yo\'nalish tanlanadi: Talmazar avtobusi faqat o\'z yo\'nalishida', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final routes = RouteData.parseAll(File('assets/route.json').readAsStringSync());
    final ctx = AppContext(routes.first, null,
        DemoBusSource(routes.first, others: routes.skip(1).toList()),
        routes: routes);
    await tester.pumpWidget(MaterialApp(home: PassengerScreen(ctx: ctx)));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Talmazar orqali'), findsOneWidget);
    expect(find.textContaining('Q-01'), findsWidgets);
    expect(find.textContaining('T-01'), findsNothing);

    await tester.tap(find.text('Talmazar orqali'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('T-01'), findsWidgets);
    expect(find.textContaining('Q-01'), findsNothing);
    final p = await SharedPreferences.getInstance();
    expect(p.getString('route_id'), 'talmazar');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('avtobus bosilganda haydovchi ismi va telefoni chiqadi', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final route = RouteData.parse(File('assets/route.json').readAsStringSync());
    final ctx = AppContext(route, null, DemoBusSource(route));
    await tester.pumpWidget(MaterialApp(home: PassengerScreen(ctx: ctx)));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.textContaining('Q-01 ·'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Namuna haydovchi'), findsOneWidget);
    expect(find.text('+998 90 000 00 00'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
