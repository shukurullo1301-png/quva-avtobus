import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:ota_update/ota_update.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../core/update_info.dart';

/// Yangilanish jarayonining holati (ekranda ko'rsatish uchun).
class UpdateProgress {
  /// 0..100 yuklab olish foizi, o'rnatish bosqichida null.
  final int? percent;
  final bool installing;
  final String? error;
  const UpdateProgress({this.percent, this.installing = false, this.error});
}

abstract class UpdateService {
  /// Yangi versiya bo'lsa, uning ma'lumotini qaytaradi; aks holda null.
  Future<UpdateInfo?> checkForUpdate();

  /// APK'ni yuklab oladi va Android o'rnatish oynasini ochadi.
  Stream<UpdateProgress> install(UpdateInfo info);
}

class GithubUpdateService implements UpdateService {
  final http.Client _client;
  GithubUpdateService([http.Client? client]) : _client = client ?? http.Client();

  @override
  Future<UpdateInfo?> checkForUpdate() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      final pkg = await PackageInfo.fromPlatform();
      final current = int.tryParse(pkg.buildNumber) ?? 0;
      final r = await _client.get(latestVersionUrl).timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return null;
      final info = UpdateInfo.parse(r.body);
      if (info == null || !info.isNewerThan(current)) return null;
      return info;
    } catch (e) {
      debugPrint('Yangilanishni tekshirib bo\'lmadi: $e');
      return null;
    }
  }

  @override
  Stream<UpdateProgress> install(UpdateInfo info) {
    // Har safar yangi obyekt: kutubxona bitta obyektda oqimni eslab qoladi.
    return OtaUpdate()
        .execute(
          info.apkUrl.toString(),
          destinationFilename: 'quva-avtobus.apk',
          sha256checksum: info.sha256,
        )
        .map(_map);
  }

  static UpdateProgress _map(OtaEvent e) {
    switch (e.status) {
      case OtaStatus.DOWNLOADING:
        return UpdateProgress(percent: int.tryParse(e.value ?? '') ?? 0);
      case OtaStatus.INSTALLING:
      case OtaStatus.INSTALLATION_DONE:
        return const UpdateProgress(installing: true);
      case OtaStatus.PERMISSION_NOT_GRANTED_ERROR:
        return const UpdateProgress(
            error: 'Ruxsat berilmadi. Sozlamalarda "Noma\'lum ilovalarni o\'rnatish"ga ruxsat bering.');
      case OtaStatus.CHECKSUM_ERROR:
        return const UpdateProgress(error: 'Yuklangan fayl buzilgan. Qayta urinib ko\'ring.');
      case OtaStatus.DOWNLOAD_ERROR:
        return const UpdateProgress(error: 'Yuklab bo\'lmadi. Internetni tekshirib, qayta urining.');
      case OtaStatus.ALREADY_RUNNING_ERROR:
        return const UpdateProgress(error: 'Yangilanish allaqachon yuklanyapti.');
      case OtaStatus.CANCELED:
        return const UpdateProgress(error: 'Bekor qilindi.');
      case OtaStatus.INSTALLATION_ERROR:
      case OtaStatus.INTERNAL_ERROR:
        return const UpdateProgress(error: 'O\'rnatib bo\'lmadi. Qayta urinib ko\'ring.');
    }
  }
}
