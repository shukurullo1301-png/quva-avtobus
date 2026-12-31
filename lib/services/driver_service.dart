import 'dart:async';

import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as ph;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/offline_queue.dart';
import '../data/models.dart';
import '../data/route_data.dart';
import 'backend.dart';

/// Navbatni telefon xotirasida saqlash.
class PrefsQueueStore implements QueueStore {
  static const _key = 'driver_queue_v1';
  @override
  Future<List<String>> load() async =>
      (await SharedPreferences.getInstance()).getStringList(_key) ?? const [];
  @override
  Future<void> save(List<String> items) async =>
      (await SharedPreferences.getInstance()).setStringList(_key, items);
}

/// Haydovchi reysi: GPS'ni o'qiydi, navbatga yozadi va serverga yuboradi.
class DriverService extends ChangeNotifier {
  static const Duration sendEvery = Duration(seconds: 15);
  static const _kActive = 'trip_active';
  static const _kNumber = 'bus_number';
  static const _kDir = 'trip_dir';
  static const _kRoute = 'trip_route';

  final FirebaseDatabase db;
  final String uid;
  late final FirebasePointSender _sender = FirebasePointSender(db, uid);
  final OfflineQueue queue = OfflineQueue(PrefsQueueStore());

  DriverService(this.db, this.uid);

  bool active = false;
  bool starting = false;
  String number = '';
  TripDirection direction = TripDirection.forward;
  /// Tanlangan yo'nalish nomi (masalan, "talmazar").
  String routeId = RouteData.defaultId;
  Position? lastFix;
  DateTime? lastSentAt;
  String? error;
  bool _tripFlagPending = false;

  StreamSubscription<Position>? _sub;
  Timer? _timer;
  int _lastAcceptedMs = 0;

  int get pending => queue.length;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    number = prefs.getString(_kNumber) ?? '';
    direction = TripDirection.fromCode(prefs.getInt(_kDir));
    routeId = prefs.getString(_kRoute) ?? RouteData.defaultId;
    await queue.init();
    notifyListeners();
    // Ilova yopilib qolgan bo'lsa, reysni davom ettiramiz.
    if (prefs.getBool(_kActive) == true) {
      await start();
    } else if (!queue.isEmpty) {
      unawaited(_flush());
    }
  }

  Future<void> setNumber(String v) async {
    number = v.trim();
    (await SharedPreferences.getInstance()).setString(_kNumber, number);
    notifyListeners();
  }

  Future<void> setRoute(String id) async {
    routeId = id;
    (await SharedPreferences.getInstance()).setString(_kRoute, id);
    notifyListeners();
    if (active) unawaited(_sendTripFlag());
  }

  Future<void> setDirection(TripDirection d) async {
    direction = d;
    (await SharedPreferences.getInstance()).setInt(_kDir, d.code);
    notifyListeners();
    if (active) unawaited(_sendTripFlag());
  }

  /// Joylashuv ruxsatini tekshiradi. Xato matnini yoki null qaytaradi.
  Future<String?> _ensurePermissions() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return 'Telefonda joylashuv (GPS) o\'chiq. Uni yoqing.';
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied) {
      return 'Joylashuvga ruxsat berilmadi.';
    }
    if (perm == LocationPermission.deniedForever) {
      return 'Joylashuvga ruxsat sozlamalarda o\'chirilgan. Sozlamalar > Ilovalar > Quva avtobus > Ruxsatlar bo\'limida yoqing.';
    }
    // Android 13+: "Reys faol" belgisi ko'rinishi uchun bildirishnoma ruxsati.
    if (!kIsWeb) {
      await ph.Permission.notification.request();
    }
    return null;
  }

  Future<void> start() async {
    if (active || starting) return;
    if (number.isEmpty) {
      error = 'Avval avtobus raqamini yozing.';
      notifyListeners();
      return;
    }
    starting = true;
    error = null;
    notifyListeners();
    final permError = await _ensurePermissions();
    if (permError != null) {
      starting = false;
      error = permError;
      notifyListeners();
      return;
    }

    final settings = defaultTargetPlatform == TargetPlatform.android
        ? AndroidSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 0,
            intervalDuration: sendEvery,
            foregroundNotificationConfig: const ForegroundNotificationConfig(
              notificationTitle: 'Reys faol',
              notificationText: 'Avtobus joylashuvi yo\'lovchilarga ko\'rsatilmoqda',
              notificationChannelName: 'Reys',
              setOngoing: true,
              enableWakeLock: true,
            ),
          )
        : const LocationSettings(accuracy: LocationAccuracy.high);

    _sub = Geolocator.getPositionStream(locationSettings: settings).listen(
      _onPosition,
      onError: (Object e) {
        error = 'GPS xatosi: $e';
        notifyListeners();
      },
    );
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _flush());
    active = true;
    starting = false;
    (await SharedPreferences.getInstance()).setBool(_kActive, true);
    notifyListeners();
    unawaited(_sendTripFlag());
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    _timer?.cancel();
    _timer = null;
    active = false;
    (await SharedPreferences.getInstance()).setBool(_kActive, false);
    notifyListeners();
    await _flush();
    await _sendTripFlag();
    // Internet bo'lmasa, "reys tugadi" belgisini keyinroq qayta yuboramiz.
    if (_tripFlagPending) {
      _timer = Timer.periodic(const Duration(seconds: 30), (t) async {
        await _flush();
        await _sendTripFlag();
        if (!_tripFlagPending && queue.isEmpty) t.cancel();
      });
    }
  }

  /// Haydovchi turgan joyni bekat sifatida belgilaydi. Bu belgilar keyin
  /// tools/route_from_export.py orqali route.json'ga aylantiriladi.
  /// Natija matnini qaytaradi.
  Future<String> markStop(String name) async {
    final fix = lastFix;
    if (fix == null) return 'GPS hali joylashuvni aniqlamadi. Birozdan keyin bosing.';
    final t = fix.timestamp.millisecondsSinceEpoch;
    try {
      await db.ref('stopMarks/$uid/$t').set({
        'la': double.parse(fix.latitude.toStringAsFixed(6)),
        'lo': double.parse(fix.longitude.toStringAsFixed(6)),
        't': t,
        'name': name.trim().isEmpty ? 'Bekat' : name.trim(),
        'dir': direction.code,
        'route': routeId,
      }).timeout(const Duration(seconds: 12));
      return 'Bekat belgilandi.';
    } catch (_) {
      return 'Internet yo\'q, bekat saqlanmadi. Aloqa bor joyda qayta urinib ko\'ring.';
    }
  }

  void _onPosition(Position pos) {
    final ms = pos.timestamp.millisecondsSinceEpoch;
    lastFix = pos;
    // Ba'zi telefonlar tez-tez yuboradi: 15 soniyada bittadan ko'p olmaymiz.
    if (ms - _lastAcceptedMs < sendEvery.inMilliseconds - 1000) {
      notifyListeners();
      return;
    }
    _lastAcceptedMs = ms;
    final p = BusPoint(
      lat: pos.latitude,
      lng: pos.longitude,
      speed: pos.speed < 0 ? 0 : pos.speed,
      heading: pos.heading < 0 ? 0 : pos.heading,
      accuracy: pos.accuracy,
      t: ms,
    );
    queue.add(p).then((_) => _flush());
    notifyListeners();
  }

  Future<void> _flush() async {
    final n = await queue.flush(_sender);
    if (n > 0) lastSentAt = DateTime.now();
    notifyListeners();
  }

  Future<void> _sendTripFlag() async {
    try {
      await _sender.setTrip(active: active, number: number, dir: direction, routeId: routeId);
      _tripFlagPending = false;
    } on FirebaseException catch (e) {
      _tripFlagPending = true;
      if (e.code == 'permission-denied') {
        error = 'Bu login haydovchilar ro\'yxatida yo\'q. Tizim egasiga murojaat qiling.';
        notifyListeners();
      }
    } catch (_) {
      _tripFlagPending = true;
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _timer?.cancel();
    super.dispose();
  }
}
