import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

import '../data/models.dart';
import '../main.dart';
import '../services/backend.dart';
import '../services/driver_service.dart';
import 'passenger_screen.dart' show lastSeenText;

/// Haydovchi rejimiga kirish: Firebase sozlanmagan bo'lsa tushuntiradi,
/// kirilmagan bo'lsa login so'raydi.
class DriverGate extends StatelessWidget {
  final AppContext ctx;
  const DriverGate({super.key, required this.ctx});

  @override
  Widget build(BuildContext context) {
    if (!ctx.firebaseReady) {
      return Scaffold(
        appBar: AppBar(title: const Text('Haydovchi rejimi')),
        body: const Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Haydovchi rejimi ishlashi uchun ilova Firebase serveriga ulangan bo\'lishi kerak.\n\n'
            'Hozir ilova namoyish rejimida: xaritadagi avtobuslar soxta.\n\n'
            'Ulash tartibi README faylida yozilgan (google-services.json faylini qo\'yib, ilovani qayta yig\'ish).',
          ),
        ),
      );
    }
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final user = snap.data;
        if (user == null) return const _LoginScreen();
        return DriverScreen(ctx: ctx, uid: user.uid);
      },
    );
  }
}

class _LoginScreen extends StatefulWidget {
  const _LoginScreen();
  @override
  State<_LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<_LoginScreen> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Haydovchi kirishi')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text('Login va parolni avtobus kuzatuv tizimi egasidan oling.'),
          const SizedBox(height: 16),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Login (email)', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pass,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Parol', border: OutlineInputBorder()),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy
                ? null
                : () async {
                    setState(() {
                      _busy = true;
                      _error = null;
                    });
                    final err = await DriverAuth.signIn(_email.text, _pass.text);
                    if (!mounted) return;
                    setState(() {
                      _busy = false;
                      _error = err;
                    });
                  },
            child: Text(_busy ? 'Kirilmoqda...' : 'Kirish'),
          ),
        ],
      ),
    );
  }
}

class DriverScreen extends StatefulWidget {
  final AppContext ctx;
  final String uid;
  const DriverScreen({super.key, required this.ctx, required this.uid});
  @override
  State<DriverScreen> createState() => _DriverScreenState();
}

class _DriverScreenState extends State<DriverScreen> {
  late final DriverService _svc = DriverService(widget.ctx.db!, widget.uid);
  final _number = TextEditingController();

  @override
  void initState() {
    super.initState();
    _svc.addListener(_onChange);
    _svc.init().then((_) => _number.text = _svc.number);
  }

  void _onChange() => setState(() {});

  @override
  void dispose() {
    _svc.removeListener(_onChange);
    // Reys faol bo'lsa ham xizmat ishlashda davom etadi: ekranni yopish
    // reysni to'xtatmaydi. Shuning uchun dispose chaqirmaymiz.
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = _svc;
    final scheme = Theme.of(context).colorScheme;
    final fix = s.lastFix;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Haydovchi'),
        actions: [
          IconButton(
            tooltip: 'Batareya sozlamalari',
            icon: const Icon(Icons.battery_alert),
            onPressed: () => _showBatteryHelp(context),
          ),
          if (!s.active)
            IconButton(
              tooltip: 'Chiqish',
              icon: const Icon(Icons.logout),
              onPressed: () => DriverAuth.signOut(),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            controller: _number,
            enabled: !s.active,
            decoration: const InputDecoration(
                labelText: 'Avtobus raqami (masalan, Q-01)', border: OutlineInputBorder()),
            onChanged: s.setNumber,
          ),
          const SizedBox(height: 16),
          SegmentedButton<TripDirection>(
            segments: const [
              ButtonSegment(value: TripDirection.forward, label: Text('Quva → Farg\'ona')),
              ButtonSegment(value: TripDirection.backward, label: Text('Farg\'ona → Quva')),
            ],
            selected: {s.direction},
            onSelectionChanged: (v) => s.setDirection(v.first),
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 72,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: s.active ? scheme.error : const Color(0xFF2E7D32),
              ),
              onPressed: s.starting ? null : (s.active ? s.stop : s.start),
              icon: Icon(s.active ? Icons.stop_circle : Icons.play_circle, size: 32),
              label: Text(
                s.starting ? 'Yoqilmoqda...' : (s.active ? 'Reysni tugatish' : 'Reysdaman'),
                style: const TextStyle(fontSize: 22),
              ),
            ),
          ),
          if (s.error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(s.error!, style: TextStyle(color: scheme.error)),
            ),
          if (s.active)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: OutlinedButton.icon(
                icon: const Icon(Icons.add_location_alt),
                label: const Text('Shu yerda bekat bor'),
                onPressed: () => _markStop(context),
              ),
            ),
          const SizedBox(height: 24),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.active ? 'Reys faol: yo\'lovchilar avtobusni ko\'ryapti' : 'Reys o\'chiq: avtobus xaritada ko\'rinmaydi',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Text('Oxirgi yuborilgan: ${s.lastSentAt == null ? 'hali yo\'q' : lastSeenText(DateTime.now().difference(s.lastSentAt!).inMinutes)}'),
                  Text('Yuborilmay turgan nuqtalar: ${s.pending}'),
                  Text('GPS aniqligi: ${fix == null ? '-' : '${fix.accuracy.round()} m'}'),
                  if (s.pending > 0)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text('Internet qaytishi bilan nuqtalar o\'zi yuboriladi.'),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Ekranni o\'chirib qo\'yishingiz yoki boshqa ilovadan foydalanishingiz mumkin: reys yoqiq turganda joylashuv yuborilaveradi. '
            'Reys tugagach, albatta "Reysni tugatish"ni bosing.',
            style: TextStyle(color: Colors.black54),
          ),
        ],
      ),
    );
  }

  Future<void> _markStop(BuildContext context) async {
    final name = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bekatni belgilash'),
        content: TextField(
          controller: name,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Bekat nomi (ixtiyoriy)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Bekor qilish')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Saqlash')),
        ],
      ),
    );
    if (ok != true) return;
    final msg = await _svc.markStop(name.text);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> _showBatteryHelp(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Batareya tejash cheklovini o\'chirish'),
        content: const SingleChildScrollView(
          child: Text(
            'Ba\'zi telefonlar ekran o\'chganda ilovani to\'xtatib qo\'yadi. Buning oldini olish uchun:\n\n'
            'Xiaomi / Redmi / POCO:\n'
            '1. Sozlamalar > Ilovalar > Quva avtobus\n'
            '2. "Avtoishga tushirish"ni yoqing\n'
            '3. "Batareya tejash" > "Cheklovsiz" ni tanlang\n'
            '4. Oxirgi ilovalar ro\'yxatida ilovani pastga tortib qulflang\n\n'
            'Samsung:\n'
            '1. Sozlamalar > Ilovalar > Quva avtobus > Batareya\n'
            '2. "Cheklanmagan" ni tanlang\n'
            '3. Sozlamalar > Batareya > Fon cheklovlari: ilovani "Hech qachon uxlamaydigan ilovalar"ga qo\'shing\n\n'
            'Joylashuv ruxsati: Sozlamalar > Ilovalar > Quva avtobus > Ruxsatlar > Joylashuv > "Ilovadan foydalanganda" yoki "Har doim".',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await ph.Permission.ignoreBatteryOptimizations.request();
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Cheklovni o\'chirish'),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Yopish')),
        ],
      ),
    );
  }
}
