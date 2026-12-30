import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/geo.dart';
import '../core/offline_queue.dart';
import '../data/models.dart';
import '../data/route_data.dart';

/// Yo'lovchi tomoni uchun manba: haqiqiy Firebase yoki namoyish (demo).
abstract class BusSource {
  Stream<List<BusState>> watchBuses();
  bool get isDemo;
}

/// Reysda bo'lmagan yoki shuncha vaqtdan beri xabar bermagan avtobus
/// xaritada ko'rsatilmaydi (haydovchi reysni o'chirishni unutgan bo'lsa).
const Duration hideAfter = Duration(minutes: 30);

List<BusState> visibleBuses(Iterable<BusState> all, DateTime now) => all
    .where((b) =>
        b.active &&
        b.point != null &&
        now.millisecondsSinceEpoch - b.point!.t < hideAfter.inMilliseconds)
    .toList()
  ..sort((a, b) => a.number.compareTo(b.number));

class FirebaseBusSource implements BusSource {
  final FirebaseDatabase db;
  FirebaseBusSource(this.db);

  @override
  bool get isDemo => false;

  @override
  Stream<List<BusState>> watchBuses() =>
      db.ref('buses').onValue.map((event) {
        final v = event.snapshot.value;
        if (v is! Map) return <BusState>[];
        return v.entries
            .where((e) => e.value is Map)
            .map((e) => BusState.fromJson(e.key.toString(), e.value as Map))
            .toList();
      });
}

/// Firebase ulanmagan paytda xaritani ko'rish uchun soxta avtobuslar.
class DemoBusSource implements BusSource {
  final RouteData route;
  final DateTime _start = DateTime.now();
  DemoBusSource(this.route);

  @override
  bool get isDemo => true;

  @override
  Stream<List<BusState>> watchBuses() async* {
    yield _snapshot();
    yield* Stream.periodic(const Duration(seconds: 3), (_) => _snapshot());
  }

  List<BusState> _snapshot() {
    final now = DateTime.now();
    final secs = now.difference(_start).inMilliseconds / 1000.0;
    final len = route.path.lengthM;
    const speed = 9.0; // m/s
    BusState bus(String id, String number, TripDirection dir, double offsetM,
        {Duration lag = Duration.zero}) {
      final path = dir == TripDirection.forward ? route.path : route.path.reversed();
      final along = (offsetM + speed * (secs - lag.inSeconds)) % len;
      final GeoPoint pos = path.pointAt(along);
      return BusState(
        id: id,
        number: number,
        direction: dir,
        active: true,
        point: BusPoint(
          lat: pos.lat,
          lng: pos.lng,
          speed: speed,
          t: now.subtract(lag).millisecondsSinceEpoch,
        ),
      );
    }

    return [
      bus('demo1', 'Q-01', TripDirection.forward, len * 0.15),
      bus('demo2', 'Q-02', TripDirection.backward, len * 0.55),
      // Bu avtobusdan 4 daqiqa xabar yo'q: "oxirgi ko'ringan" holatini ko'rsatadi.
      bus('demo3', 'Q-03', TripDirection.forward, len * 0.6, lag: const Duration(minutes: 4)),
    ];
  }
}

/// Haydovchi tomoni: joylashuvni Firebase'ga yozadi.
class FirebasePointSender implements PointSender {
  final FirebaseDatabase db;
  final String uid;
  static const _timeout = Duration(seconds: 12);

  FirebasePointSender(this.db, this.uid);

  @override
  Future<void> sendLatest(BusPoint p) =>
      db.ref('buses/$uid/p').set(p.toJson()).timeout(_timeout);

  @override
  Future<void> sendHistory(List<BusPoint> points) {
    // Kalit = GPS vaqti, shuning uchun qayta yuborilsa ham takrorlanmaydi.
    final updates = <String, Object>{};
    for (final p in points) {
      final d = DateTime.fromMillisecondsSinceEpoch(p.t);
      final day = '${d.year}${_two(d.month)}${_two(d.day)}';
      updates['tracks/$uid/$day/${p.t}'] = p.toJson();
    }
    return db.ref().update(updates).timeout(_timeout);
  }

  Future<void> setTrip({required bool active, required String number, required TripDirection dir}) =>
      db.ref('buses/$uid').update({
        'active': active,
        'number': number,
        'dir': dir.code,
        'route': 'quva-fargona',
      }).timeout(_timeout);

  static String _two(int v) => v.toString().padLeft(2, '0');
}

/// Haydovchi ro'yxatdan o'tish ma'lumotlari va ularni tekshirish.
class DriverSignupData {
  final String name;
  final String busNumber;
  final String email;
  final String password;
  final String passwordRepeat;
  const DriverSignupData({
    required this.name,
    required this.busNumber,
    required this.email,
    required this.password,
    required this.passwordRepeat,
  });

  /// Xato bo'lsa, foydalanuvchiga ko'rsatiladigan matn; hammasi joyida bo'lsa null.
  String? validate() {
    final n = name.trim();
    if (n.length < 2 || n.length > 60) return 'Ism va familiyani yozing';
    final b = busNumber.trim();
    if (b.isEmpty || b.length > 20) return 'Avtobus raqamini yozing (20 belgigacha)';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email.trim())) {
      return 'Email noto\'g\'ri';
    }
    if (password.length < 6) return 'Parol kamida 6 belgi bo\'lsin';
    if (password != passwordRepeat) return 'Parollar bir xil emas';
    return null;
  }
}

class DriverAuth {
  static User? get current => FirebaseAuth.instance.currentUser;

  /// Yangi haydovchi hisobi. Profil (ism, avtobus raqami) faqat haydovchining
  /// o'ziga va tizim egasiga ko'rinadi. Joylashuv yuborish uchun tizim egasi
  /// `drivers/UID = true` qilib tasdiqlashi kerak.
  static Future<String?> signUp({
    required String name,
    required String busNumber,
    required String email,
    required String password,
  }) async {
    try {
      final cred = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(email: email.trim(), password: password);
      final uid = cred.user!.uid;
      await FirebaseDatabase.instance.ref('driverProfiles/$uid').set({
        'name': name,
        'bus': busNumber,
        'created': ServerValue.timestamp,
      });
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('bus_number', busNumber);
      return null;
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'email-already-in-use':
          return 'Bu email bilan hisob bor. "Kirish" bo\'limidan kiring';
        case 'invalid-email':
          return 'Email noto\'g\'ri';
        case 'weak-password':
          return 'Parol juda oddiy. Uzunroq parol tanlang';
        case 'network-request-failed':
          return 'Internet yo\'q. Aloqa bor joyda qayta urinib ko\'ring';
        case 'operation-not-allowed':
          return 'Ro\'yxatdan o\'tish hozir yopiq. Tizim egasiga murojaat qiling';
        default:
          return 'Ro\'yxatdan o\'tib bo\'lmadi (${e.code})';
      }
    } catch (_) {
      return 'Ro\'yxatdan o\'tib bo\'lmadi. Internetni tekshiring';
    }
  }

  static Future<String?> signIn(String email, String password) async {
    try {
      await FirebaseAuth.instance
          .signInWithEmailAndPassword(email: email.trim(), password: password);
      return null;
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'invalid-credential':
        case 'wrong-password':
        case 'user-not-found':
        case 'invalid-email':
          return 'Login yoki parol noto\'g\'ri';
        case 'network-request-failed':
          return 'Internet yo\'q. Aloqa bor joyda qayta urinib ko\'ring';
        case 'too-many-requests':
          return 'Juda ko\'p urinish. Birozdan keyin qayta urinib ko\'ring';
        default:
          return 'Kirib bo\'lmadi (${e.code})';
      }
    } catch (_) {
      return 'Kirib bo\'lmadi. Internetni tekshiring';
    }
  }

  static Future<void> signOut() => FirebaseAuth.instance.signOut();
}
