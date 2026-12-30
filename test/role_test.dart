import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quva_avtobus/data/route_data.dart';
import 'package:quva_avtobus/main.dart';
import 'package:quva_avtobus/services/backend.dart';
import 'package:quva_avtobus/ui/role_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

AppContext _ctx() {
  final route = RouteData.parse(File('assets/route.json').readAsStringSync());
  return AppContext(route, null, DemoBusSource(route));
}

void main() {
  test('haydovchi ro\'yxatdan o\'tish ma\'lumotlari tekshiriladi', () {
    DriverSignupData d(
            {String n = 'Ali Valiyev',
            String b = 'Q-01',
            String e = 'ali@misol.uz',
            String p = 'parol123',
            String p2 = 'parol123'}) =>
        DriverSignupData(name: n, busNumber: b, email: e, password: p, passwordRepeat: p2);
    expect(d().validate(), isNull);
    expect(d(n: 'A').validate(), isNotNull);
    expect(d(b: '').validate(), isNotNull);
    expect(d(e: 'ali').validate(), isNotNull);
    expect(d(p: '123', p2: '123').validate(), isNotNull);
    expect(d(p2: 'boshqa12').validate(), 'Parollar bir xil emas');
  });

  testWidgets('birinchi ochilishda bo\'lim tanlanadi, yo\'lovchi ro\'yxatdan o\'tadi', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(MaterialApp(home: RoleGate(ctx: _ctx())));
    await tester.pump();
    expect(find.text('Kim sifatida foydalanasiz?'), findsOneWidget);
    expect(find.text('Haydovchi'), findsOneWidget);

    await tester.tap(find.text('Yo\'lovchi'));
    await tester.pumpAndSettle();
    expect(find.text('Ismingiz'), findsOneWidget);

    await tester.tap(find.text('Davom etish'));
    await tester.pump();
    expect(find.text('Ismingizni yozing'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Malika');
    await tester.tap(find.text('Davom etish'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Mening bekatim'), findsOneWidget);

    final p = await SharedPreferences.getInstance();
    expect(p.getString(UserRole.key), UserRole.passenger);
    expect(p.getString(UserRole.passengerNameKey), 'Malika');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('saqlangan bo\'lim to\'g\'ridan-to\'g\'ri ochiladi', (tester) async {
    SharedPreferences.setMockInitialValues({UserRole.key: UserRole.passenger});
    await tester.pumpWidget(MaterialApp(home: RoleGate(ctx: _ctx())));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Mening bekatim'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Firebase yo\'q paytda haydovchi bo\'limi tushuntirish beradi', (tester) async {
    SharedPreferences.setMockInitialValues({UserRole.key: UserRole.driver});
    await tester.pumpWidget(MaterialApp(home: RoleGate(ctx: _ctx())));
    await tester.pump();
    expect(find.textContaining('Firebase serveriga ulangan'), findsOneWidget);
    expect(find.byTooltip('Bo\'limni almashtirish'), findsOneWidget);
    await tester.tap(find.byTooltip('Bo\'limni almashtirish'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Kim sifatida foydalanasiz?'), findsOneWidget);
  });
}
