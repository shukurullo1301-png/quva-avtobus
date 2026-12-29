import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quva_avtobus/core/update_info.dart';
import 'package:quva_avtobus/services/update_service.dart';
import 'package:quva_avtobus/ui/update_banner.dart';

String _json({int code = 12, String? url, String sha = 'a'}) => jsonEncode({
      'versionCode': code,
      'versionName': '1.0.$code',
      'apkUrl': url ?? 'https://github.com/$updateRepo/releases/download/v1.0.$code/quva-avtobus.apk',
      'sha256': sha * 64,
    });

class _FakeService implements UpdateService {
  final UpdateInfo? info;
  final controller = StreamController<UpdateProgress>();
  int installs = 0;
  _FakeService(this.info);
  @override
  Future<UpdateInfo?> checkForUpdate() async => info;
  @override
  Stream<UpdateProgress> install(UpdateInfo i) {
    installs++;
    return controller.stream;
  }
}

void main() {
  test('to\'g\'ri versiya fayli o\'qiladi', () {
    final i = UpdateInfo.parse(_json())!;
    expect(i.versionCode, 12);
    expect(i.versionName, '1.0.12');
    expect(i.sha256, 'a' * 64);
    expect(i.isNewerThan(11), isTrue);
    expect(i.isNewerThan(12), isFalse);
  });

  test('begona yoki https bo\'lmagan manzil rad etiladi', () {
    expect(UpdateInfo.parse(_json(url: 'https://example.com/x.apk')), isNull);
    expect(UpdateInfo.parse(_json(url: 'http://github.com/$updateRepo/releases/download/v1/a.apk')), isNull);
    expect(UpdateInfo.parse(_json(url: 'https://github.com/boshqa/repo/releases/download/v1/a.apk')), isNull);
    expect(UpdateInfo.parse('buzuq'), isNull);
    expect(UpdateInfo.parse(_json(code: 0)), isNull);
  });

  test('noto\'g\'ri sha256 e\'tiborsiz qoldiriladi', () {
    expect(UpdateInfo.parse(_json(sha: 'z'))!.sha256, isNull);
  });

  testWidgets('yangi versiya bo\'lsa "Yangilash" tugmasi chiqadi va yuklash boshlanadi', (tester) async {
    final info = UpdateInfo.parse(_json())!;
    final svc = _FakeService(info);
    await tester.pumpWidget(MaterialApp(
      builder: (c, child) => UpdateGate(service: svc, child: child!),
      home: const Scaffold(body: Text('ekran')),
    ));
    await tester.pump();
    expect(find.text('Yangi versiya bor: 1.0.12'), findsOneWidget);
    await tester.tap(find.text('Yangilash'));
    await tester.pump();
    expect(svc.installs, 1);
    svc.controller.add(const UpdateProgress(percent: 40));
    await tester.pump();
    expect(find.text('Yuklanyapti: 40%'), findsOneWidget);
    svc.controller.add(const UpdateProgress(error: 'Yuklab bo\'lmadi.'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Yuklab bo\'lmadi.'), findsOneWidget);
    expect(find.text('Yangilash'), findsOneWidget);
  });

  testWidgets('yangi versiya bo\'lmasa hech narsa chiqmaydi', (tester) async {
    await tester.pumpWidget(MaterialApp(
      builder: (c, child) => UpdateGate(service: _FakeService(null), child: child!),
      home: const Scaffold(body: Text('ekran')),
    ));
    await tester.pump();
    expect(find.text('Yangilash'), findsNothing);
    expect(find.text('ekran'), findsOneWidget);
  });
}
