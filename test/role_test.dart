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
  test('boshqaruvchi qo\'shadigan haydovchi ma\'lumotlari tekshiriladi', () {
    NewDriverData d(
            {String n = 'Ali Valiyev', String b = 'Q-01', String l = 'ali01', String p = 'parol123'}) =>
        NewDriverData(name: n, busNumber: b, login: l, password: p);
    expect(d().validate(), isNull);
    expect(d(l: 'Ali01').validate(), isNull);
    expect(d(n: 'A').validate(), isNotNull);
    expect(d(b: '').validate(), isNotNull);
    expect(d(l: 'al').validate(), isNotNull);
    expect(d(l: 'ali 01').validate(), isNotNull);
    expect(d(p: '123').validate(), isNotNull);
    expect(NewDriverData(name: 'Ali Valiyev', busNumber: '40 609 RAA', login: 'ali01',
            password: 'parol123', phone: '+998 91 130 73 45')
        .validate(), isNull);
    expect(NewDriverData(name: 'Ali Valiyev', busNumber: 'Q-01', login: 'ali01',
            password: 'parol123', phone: 'abc')
        .validate(), isNotNull);
  });

  test('login emailga aylantiriladi va qaytariladi', () {
    expect(loginToEmail(' Ali01 '), 'ali01@$loginDomain');
    expect(loginToEmail('men@gmail.com'), 'men@gmail.com');
    expect(emailToLogin('ali01@$loginDomain'), 'ali01');
  });

  testWidgets('birinchi ochilishda bo\'lim tanlanadi, yo\'lovchi ro\'yxatdan o\'tadi', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(MaterialApp(home: RoleGate(ctx: _ctx())));
    await tester.pump();
    expect(find.text('Kim sifatida foydalanasiz?'), findsOneWidget);
    expect(find.text('Haydovchi'), findsOneWidget);
    expect(find.text('Boshqaruvchi (admin)'), findsOneWidget);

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
    expect(find.text('Bu xato emas'), findsOneWidget);
    expect(find.byTooltip('Bo\'limni almashtirish'), findsOneWidget);
    await tester.tap(find.byTooltip('Bo\'limni almashtirish'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Kim sifatida foydalanasiz?'), findsOneWidget);
  });

  testWidgets('orqaga tugmasi ilovani yopmaydi, bosh sahifaga qaytaradi', (tester) async {
    SharedPreferences.setMockInitialValues({UserRole.key: UserRole.driver});
    await tester.pumpWidget(MaterialApp(home: RoleGate(ctx: _ctx())));
    await tester.pump();
    expect(find.text('Bu xato emas'), findsOneWidget);
    final handled = await tester.binding.handlePopRoute();
    await tester.pump();
    expect(handled, isTrue);
    expect(find.text('Kim sifatida foydalanasiz?'), findsOneWidget);
  });
}
