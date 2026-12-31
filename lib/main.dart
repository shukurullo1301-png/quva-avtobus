import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/route_data.dart';
import 'services/backend.dart';
import 'services/update_service.dart';
import 'ui/driver_screen.dart';
import 'ui/role_screen.dart';
import 'ui/update_banner.dart';

/// Ilova holati: Firebase ulanganmi yoki namoyish rejimidami.
class AppContext {
  /// Asosiy (birinchi) yo'nalish.
  final RouteData route;
  /// Barcha yo'nalishlar; birinchisi [route].
  final List<RouteData> routes;
  final FirebaseDatabase? db;
  final BusSource source;
  AppContext(this.route, this.db, this.source, {List<RouteData>? routes})
      : routes = routes ?? [route];
  bool get firebaseReady => db != null;
}

Future<FirebaseDatabase?> _initFirebase() async {
  // Veb-demoda Firebase sozlamasi yo'q: to'g'ridan-to'g'ri namoyish rejimi.
  if (kIsWeb) return null;
  try {
    // android/app/google-services.json bo'lsa, sozlamalar shundan olinadi.
    await Firebase.initializeApp();
    return FirebaseDatabase.instance;
  } catch (e) {
    debugPrint('Firebase sozlanmagan, namoyish rejimi: $e');
    return null;
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final routes = await RouteData.loadAll();
  final route = routes.first;
  final db = await _initFirebase();
  final prefs = await SharedPreferences.getInstance();
  final forceDemo = prefs.getBool('force_demo') ?? false;
  final source = (db == null || forceDemo)
      ? DemoBusSource(route, others: routes.skip(1).toList())
      : FirebaseBusSource(db);
  runApp(QuvaAvtobusApp(ctx: AppContext(route, db, source, routes: routes)));
}

class QuvaAvtobusApp extends StatelessWidget {
  final AppContext ctx;
  final UpdateService? updates;
  const QuvaAvtobusApp({super.key, required this.ctx, this.updates});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Quva avtobus',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1565C0)),
        useMaterial3: true,
      ),
      builder: (context, child) => UpdateGate(
        service: updates ?? GithubUpdateService(),
        child: child ?? const SizedBox(),
      ),
      routes: {
        '/': (_) => RoleGate(ctx: ctx),
        '/driver': (_) => DriverGate(ctx: ctx),
      },
    );
  }
}
