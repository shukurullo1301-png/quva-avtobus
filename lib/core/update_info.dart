import 'dart:convert';

/// Yangi versiyalar e'lon qilinadigan ochiq repozitoriy (faqat APK va
/// versiya fayli turadi, kod emas).
const String updateRepo = 'shukurullo1301-png/quva-avtobus-yangilanish';

/// Eng oxirgi versiya haqidagi fayl manzili.
final Uri latestVersionUrl =
    Uri.parse('https://github.com/$updateRepo/releases/latest/download/version.json');

/// version.json mazmuni.
class UpdateInfo {
  final int versionCode;
  final String versionName;
  final Uri apkUrl;
  final String? sha256;
  final String notes;

  const UpdateInfo({
    required this.versionCode,
    required this.versionName,
    required this.apkUrl,
    this.sha256,
    this.notes = '',
  });

  bool isNewerThan(int currentVersionCode) => versionCode > currentVersionCode;

  /// Faylni o'qiydi. Noto'g'ri yoki begona manzilga ishora qilsa null qaytaradi:
  /// APK faqat [updateRepo] relizlaridan, https orqali yuklanadi.
  static UpdateInfo? parse(String body) {
    try {
      final j = jsonDecode(body);
      if (j is! Map) return null;
      final code = j['versionCode'];
      final name = j['versionName'];
      final url = j['apkUrl'];
      final sha = j['sha256'];
      if (code is! int || code <= 0 || name is! String || url is! String) return null;
      final uri = Uri.tryParse(url);
      if (uri == null || !isAllowedApkUrl(uri)) return null;
      String? shaOk;
      if (sha is String && RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(sha)) {
        shaOk = sha.toLowerCase();
      }
      final notes = j['notes'];
      return UpdateInfo(
        versionCode: code,
        versionName: name,
        apkUrl: uri,
        sha256: shaOk,
        notes: notes is String ? notes : '',
      );
    } catch (_) {
      return null;
    }
  }

  static bool isAllowedApkUrl(Uri u) =>
      u.scheme == 'https' &&
      u.host == 'github.com' &&
      u.path.startsWith('/$updateRepo/releases/download/') &&
      u.path.endsWith('.apk');
}
