import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';

import '../core/geo.dart';
import '../core/offline_queue.dart';
import '../data/models.dart';
import '../data/route_data.dart';

/// Yo'lovchi tomoni uchun manba: haqiqiy Firebase yoki namoyish (demo).
abstract class BusSource {
  Stream<List<BusState>> watchBuses();
  bool get isDemo;

  /// Avtobus bosilganda ko'rsatiladigan haydovchi ma'lumoti (ism, telefon).
  /// Boshqaruvchi kiritmagan bo'lsa null.
  Future<DriverPublicInfo?> driverInfo(String busId);
}

/// Yo'lovchiga ko'rinadigan haydovchi ma'lumoti: boshqaruvchi kiritadi.
class DriverPublicInfo {
  final String name;
  final String phone;
  final String bus;
  const DriverPublicInfo({required this.name, this.phone = '', this.bus = ''});

  static DriverPublicInfo? fromJson(Object? v) {
    if (v is! Map) return null;
    final name = (v['name'] ?? '').toString().trim();
    if (name.isEmpty) return null;
    return DriverPublicInfo(
        name: name,
        phone: (v['phone'] ?? '').toString().trim(),
        bus: (v['bus'] ?? '').toString().trim());
  }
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
  Future<DriverPublicInfo?> driverInfo(String busId) async {
    final snap = await db.ref('busInfo/$busId').get().timeout(const Duration(seconds: 10));
    return DriverPublicInfo.fromJson(snap.value);
  }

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
  /// Qo'shimcha yo'nalishlar: har birida bitta namuna avtobus.
  final List<RouteData> others;
  final DateTime _start = DateTime.now();
  DemoBusSource(this.route, {this.others = const []});

  @override
  bool get isDemo => true;

  @override
  Future<DriverPublicInfo?> driverInfo(String busId) async =>
      const DriverPublicInfo(name: 'Namuna haydovchi', phone: '+998 90 000 00 00');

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
        {Duration lag = Duration.zero, RouteData? on}) {
      final r = on ?? route;
      final path = dir == TripDirection.forward ? r.path : r.path.reversed();
      final along = (offsetM + speed * (secs - lag.inSeconds)) % r.path.lengthM;
      final GeoPoint pos = path.pointAt(along);
      return BusState(
        id: id,
        number: number,
        direction: dir,
        active: true,
        routeId: r.id,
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
      for (var i = 0; i < others.length; i++)
        bus('demo-t$i', 'T-0${i + 1}', TripDirection.forward, others[i].path.lengthM * 0.3,
            on: others[i]),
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

  Future<void> setTrip(
          {required bool active,
          required String number,
          required TripDirection dir,
          String routeId = RouteData.defaultId}) =>
      db.ref('buses/$uid').update({
        'active': active,
        'number': number,
        'dir': dir.code,
        'route': routeId,
      }).timeout(_timeout);

  static String _two(int v) => v.toString().padLeft(2, '0');
}

/// Login: boshqaruvchi beradigan qisqa nom (masalan, ali01). Firebase email
/// talab qiladi, shuning uchun ichkarida soxta domenli emailga aylantiriladi.
/// "@" bor bo'lsa (boshqaruvchining o'z emaili), o'zgarishsiz ishlatiladi.
const String loginDomain = 'haydovchi.quvabus.uz';

String loginToEmail(String login) {
  final l = login.trim().toLowerCase();
  return l.contains('@') ? l : '$l@$loginDomain';
}

String emailToLogin(String email) {
  final e = email.toLowerCase();
  return e.endsWith('@$loginDomain') ? e.substring(0, e.length - loginDomain.length - 1) : e;
}

/// Boshqaruvchi yangi haydovchi qo'shayotgandagi ma'lumotlar.
class NewDriverData {
  final String name;
  final String busNumber;
  final String login;
  final String password;
  /// Yo'lovchilarga ko'rinadi (ixtiyoriy).
  final String phone;
  const NewDriverData({
    required this.name,
    required this.busNumber,
    required this.login,
    required this.password,
    this.phone = '',
  });

  /// Xato bo'lsa, ko'rsatiladigan matn; hammasi joyida bo'lsa null.
  String? validate() {
    final n = name.trim();
    if (n.length < 2 || n.length > 60) return 'Ism va familiyani yozing';
    final b = busNumber.trim();
    if (b.isEmpty || b.length > 20) return 'Avtobus raqamini yozing (20 belgigacha)';
    if (!RegExp(r'^[a-z0-9._-]{3,30}$').hasMatch(login.trim().toLowerCase())) {
      return 'Login 3-30 ta lotin harfi yoki raqam bo\'lsin (bo\'sh joysiz)';
    }
    if (password.length < 6) return 'Parol kamida 6 belgi bo\'lsin';
    final ph = phone.trim();
    if (ph.isNotEmpty && !RegExp(r'^\+?[0-9 ()-]{7,25}$').hasMatch(ph)) {
      return 'Telefon raqami noto\'g\'ri';
    }
    return null;
  }
}

/// Boshqaruvchi ro'yxatida ko'rinadigan haydovchi.
class DriverEntry {
  final String uid;
  final String name;
  final String bus;
  final String login;
  final String phone;
  final bool enabled;
  const DriverEntry(
      {required this.uid,
      required this.name,
      required this.bus,
      required this.login,
      this.phone = '',
      required this.enabled});
}

String _authError(FirebaseAuthException e, {required String fallback}) {
  switch (e.code) {
    case 'invalid-credential':
    case 'wrong-password':
    case 'user-not-found':
    case 'invalid-email':
      return 'Login yoki parol noto\'g\'ri';
    case 'email-already-in-use':
      return 'Bu login band. Boshqa login tanlang';
    case 'weak-password':
      return 'Parol juda oddiy. Uzunroq parol tanlang';
    case 'network-request-failed':
      return 'Internet yo\'q. Aloqa bor joyda qayta urinib ko\'ring';
    case 'too-many-requests':
      return 'Juda ko\'p urinish. Birozdan keyin qayta urinib ko\'ring';
    case 'operation-not-allowed':
      return 'Kirish hozir yopiq (Firebase sozlamasi)';
    default:
      // Noma'lum xatoda Firebase xabarini ham ko'rsatamiz, sababi ko'rinsin.
      final msg = (e.message ?? '').trim();
      return msg.isEmpty ? '$fallback (${e.code})' : '$fallback (${e.code}): $msg';
  }
}

class DriverAuth {
  static User? get current => FirebaseAuth.instance.currentUser;

  /// Haydovchi ham, boshqaruvchi ham shu bilan kiradi.
  static Future<String?> signIn(String login, String password) async {
    if (login.trim().isEmpty || password.isEmpty) return 'Login va parolni yozing';
    try {
      await FirebaseAuth.instance
          .signInWithEmailAndPassword(email: loginToEmail(login), password: password);
      return null;
    } on FirebaseAuthException catch (e) {
      return _authError(e, fallback: 'Kirib bo\'lmadi');
    } catch (_) {
      return 'Kirib bo\'lmadi. Internetni tekshiring';
    }
  }

  static Future<void> signOut() => FirebaseAuth.instance.signOut();
}

/// Boshqaruvchi (tizim egasi) amallari.
class AdminService {
  final FirebaseDatabase db;
  AdminService(this.db);

  /// Boshqaruvchi hali tayinlanmaganmi (birinchi ishga tushirish).
  Stream<bool> watchAdminSet() =>
      db.ref('adminSet').onValue.map((e) => e.snapshot.value == true);

  Stream<bool> watchIsAdmin(String uid) =>
      db.ref('admins/$uid').onValue.map((e) => e.snapshot.value == true);

  /// Birinchi marta: boshqaruvchi hisobini yaratadi va o'zini boshqaruvchi qiladi.
  /// Qoidalar bunga faqat hali boshqaruvchi bo'lmaganda ruxsat beradi.
  Future<String?> createFirstAdmin(String login, String password) async {
    if (!RegExp(r'^[a-z0-9._@-]{3,60}$').hasMatch(login.trim().toLowerCase())) {
      return 'Login 3 ta belgidan uzun, lotin harflari va raqamlardan bo\'lsin';
    }
    if (password.length < 8) return 'Boshqaruvchi paroli kamida 8 belgi bo\'lsin';
    try {
      final cred = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(email: loginToEmail(login), password: password);
      final uid = cred.user!.uid;
      try {
        await db.ref().update({'admins/$uid': true, 'adminSet': true});
      } catch (_) {
        await FirebaseAuth.instance.signOut();
        return 'Boshqaruvchi allaqachon tayinlangan. Uning login va paroli bilan kiring';
      }
      return null;
    } on FirebaseAuthException catch (e) {
      return _authError(e, fallback: 'Hisob yaratib bo\'lmadi');
    } catch (_) {
      return 'Hisob yaratib bo\'lmadi. Internetni tekshiring';
    }
  }

  Stream<List<DriverEntry>> watchDrivers() {
    Map profiles = const {};
    Map enabled = const {};
    var gotProfiles = false;
    var gotEnabled = false;
    late final StreamController<List<DriverEntry>> out;
    final subs = <StreamSubscription>[];
    void emit() {
      if (!gotProfiles || !gotEnabled) return;
      final list = <DriverEntry>[];
      profiles.forEach((k, p) {
        if (p is! Map) return;
        list.add(DriverEntry(
          uid: k.toString(),
          name: (p['name'] ?? '').toString(),
          bus: (p['bus'] ?? '').toString(),
          login: (p['login'] ?? '').toString(),
          phone: (p['phone'] ?? '').toString(),
          enabled: enabled[k] == true,
        ));
      });
      list.sort((a, b) => a.name.compareTo(b.name));
      out.add(list);
    }

    out = StreamController<List<DriverEntry>>(
      onListen: () {
        subs.add(db.ref('driverProfiles').onValue.listen((e) {
          final v = e.snapshot.value;
          profiles = v is Map ? v : const {};
          gotProfiles = true;
          emit();
        }, onError: out.addError));
        subs.add(db.ref('drivers').onValue.listen((e) {
          final v = e.snapshot.value;
          enabled = v is Map ? v : const {};
          gotEnabled = true;
          emit();
        }, onError: out.addError));
      },
      onCancel: () async {
        for (final s in subs) {
          await s.cancel();
        }
      },
    );
    return out.stream;
  }

  /// Yangi haydovchi hisobi. Ikkinchi Firebase nusxasi ishlatiladi, shunda
  /// boshqaruvchi o'z hisobidan chiqib ketmaydi.
  Future<String?> addDriver(NewDriverData d) async {
    final v = d.validate();
    if (v != null) return v;
    FirebaseApp? helper;
    try {
      helper = await Firebase.initializeApp(
          name: 'driver-create-${DateTime.now().millisecondsSinceEpoch}',
          options: Firebase.app().options);
      final auth = FirebaseAuth.instanceFor(app: helper);
      final login = d.login.trim().toLowerCase();
      final cred = await auth.createUserWithEmailAndPassword(
          email: loginToEmail(login), password: d.password);
      final uid = cred.user!.uid;
      await auth.signOut();
      final phone = d.phone.trim();
      await db.ref().update({
        'drivers/$uid': true,
        'driverProfiles/$uid': {
          'name': d.name.trim(),
          'bus': d.busNumber.trim(),
          'login': login,
          if (phone.isNotEmpty) 'phone': phone,
          'created': ServerValue.timestamp,
        },
        'busInfo/$uid': {
          'name': d.name.trim(),
          'bus': d.busNumber.trim(),
          if (phone.isNotEmpty) 'phone': phone,
        },
      });
      return null;
    } on FirebaseAuthException catch (e) {
      return _authError(e, fallback: 'Haydovchi qo\'shib bo\'lmadi');
    } catch (e) {
      return 'Haydovchi qo\'shib bo\'lmadi. Internetni tekshiring';
    } finally {
      await helper?.delete();
    }
  }

  /// O'chirilgan haydovchi kira oladi, lekin joylashuv yubora olmaydi.
  Future<void> setEnabled(String uid, bool enabled) => db.ref('drivers/$uid').set(enabled);
}
