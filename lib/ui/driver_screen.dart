import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

import '../data/models.dart';
import '../data/route_data.dart';
import '../main.dart';
import '../services/backend.dart';
import '../services/driver_service.dart';
import 'passenger_screen.dart' show lastSeenText;

/// Haydovchi rejimiga kirish: Firebase sozlanmagan bo'lsa tushuntiradi,
/// kirilmagan bo'lsa login so'raydi.
class DriverGate extends StatelessWidget {
  final AppContext ctx;
  /// Bo'lim tanlov ekraniga qaytish.
  final VoidCallback? onSwitchRole;
  const DriverGate({super.key, required this.ctx, this.onSwitchRole});

  @override
  Widget build(BuildContext context) {
    final switchAction = onSwitchRole == null
        ? <Widget>[]
        : [
            IconButton(
              tooltip: 'Bo\'limni almashtirish',
              icon: const Icon(Icons.swap_horiz),
              onPressed: onSwitchRole,
            ),
          ];
    if (!ctx.firebaseReady) {
      return Scaffold(
        appBar: AppBar(title: const Text('Haydovchi rejimi'), actions: switchAction),
        body: _NotConnectedYet(onSwitchRole: onSwitchRole),
      );
    }
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final user = snap.data;
        if (user == null) return _AuthScreen(actions: switchAction);
        return StreamBuilder<DatabaseEvent>(
          stream: ctx.db!.ref('drivers/${user.uid}').onValue,
          builder: (context, approved) {
            if (approved.hasError) {
              return _PendingScreen(uid: user.uid, actions: switchAction);
            }
            if (!approved.hasData) {
              return const Scaffold(body: Center(child: CircularProgressIndicator()));
            }
            if (approved.data!.snapshot.value != true) {
              return _PendingScreen(uid: user.uid, actions: switchAction);
            }
            return DriverScreen(ctx: ctx, uid: user.uid, onSwitchRole: onSwitchRole);
          },
        );
      },
    );
  }
}

/// Hisobi o'chirilgan (yoki haydovchi bo'lmagan) foydalanuvchi.
class _PendingScreen extends StatelessWidget {
  final String uid;
  final List<Widget> actions;
  const _PendingScreen({required this.uid, required this.actions});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Haydovchi'), actions: actions),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Icon(Icons.block, size: 48),
          const SizedBox(height: 16),
          const Text(
            'Bu hisob hozir haydovchi sifatida faol emas. Boshqaruvchi uni yoqqach, '
            'shu ekran o\'zi reys ekraniga almashadi.',
          ),
          const SizedBox(height: 24),
          FilledButton(onPressed: () => DriverAuth.signOut(), child: const Text('Chiqish')),
        ],
      ),
    );
  }
}

/// Haydovchi kirishi: login va parolni boshqaruvchi beradi.
class _AuthScreen extends StatelessWidget {
  final List<Widget> actions;
  const _AuthScreen({required this.actions});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Haydovchi'), actions: actions),
      body: const LoginForm(
        intro: 'Boshqaruvchi bergan login va parol bilan kiring. '
            'Login yo\'q bo\'lsa, boshqaruvchiga murojaat qiling.',
      ),
    );
  }
}

/// Login va parol formasi (haydovchi va boshqaruvchi uchun umumiy).
class LoginForm extends StatefulWidget {
  final String intro;
  const LoginForm({super.key, required this.intro});
  @override
  State<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<LoginForm> {
  final _login = TextEditingController();
  final _pass = TextEditingController();
  String? _error;
  bool _busy = false;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await DriverAuth.signIn(_login.text, _pass.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(widget.intro),
        const SizedBox(height: 16),
        TextField(
          controller: _login,
          autocorrect: false,
          keyboardType: TextInputType.visiblePassword,
          decoration: const InputDecoration(labelText: 'Login', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _pass,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Parol', border: OutlineInputBorder()),
          onSubmitted: (_) => _busy ? null : _submit(),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(_busy ? 'Kirilmoqda...' : 'Kirish'),
        ),
      ],
    );
  }
}

class DriverScreen extends StatefulWidget {
  final AppContext ctx;
  final String uid;
  final VoidCallback? onSwitchRole;
  const DriverScreen({super.key, required this.ctx, required this.uid, this.onSwitchRole});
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
    _svc.init().then((_) async {
      if (_svc.number.isEmpty) {
        try {
          final snap = await widget.ctx.db!.ref('driverProfiles/${widget.uid}/bus').get();
          if (snap.value is String) _svc.setNumber(snap.value as String);
        } catch (_) {}
      }
      if (mounted) _number.text = _svc.number;
    });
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
          if (!s.active && widget.onSwitchRole != null)
            IconButton(
              tooltip: 'Bo\'limni almashtirish',
              icon: const Icon(Icons.swap_horiz),
              onPressed: widget.onSwitchRole,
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
          if (widget.ctx.routes.length > 1) ...[
            const SizedBox(height: 16),
            const Text('Yo\'nalish', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: [
                for (final r in widget.ctx.routes)
                  ButtonSegment(value: r.id, label: Text(r.name)),
              ],
              selected: {routeFor(widget.ctx.routes, s.routeId).id},
              onSelectionChanged: s.active ? null : (v) => s.setRoute(v.first),
            ),
          ],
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

/// Sinov (namoyish) versiyasida haydovchi bo'limi o'rniga chiqadigan ekran.
class _NotConnectedYet extends StatelessWidget {
  final VoidCallback? onSwitchRole;
  const _NotConnectedYet({this.onSwitchRole});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Icon(Icons.cloud_off, size: 64, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 16),
        Text('Bu xato emas', style: t.headlineSmall, textAlign: TextAlign.center),
        const SizedBox(height: 16),
        Text(
          'Siz hozir ilovaning sinov versiyasidasiz. U hali serverga ulanmagan, '
          'shuning uchun haydovchi kira olmaydi va avtobus joylashuvi yuborilmaydi.',
          style: t.bodyLarge,
        ),
        const SizedBox(height: 12),
        Text(
          'Yo\'lovchi bo\'limidagi avtobuslar ham hozircha namuna uchun ko\'rsatilgan.',
          style: t.bodyLarge,
        ),
        const SizedBox(height: 12),
        Text(
          'Server ulangach, ilovada "Yangilash" tugmasi chiqadi. Yangilagandan keyin '
          'bu bo\'limda kirish ochiladi.',
          style: t.bodyLarge,
        ),
        if (onSwitchRole != null) ...[
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: onSwitchRole,
            icon: const Icon(Icons.person),
            label: const Text('Yo\'lovchi bo\'limiga o\'tish'),
          ),
        ],
      ],
    );
  }
}
