import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../main.dart';
import 'admin_screen.dart';
import 'driver_screen.dart';
import 'passenger_screen.dart';

/// Telefonda saqlanadigan tanlov: kim sifatida foydalaniladi.
class UserRole {
  static const key = 'user_role';
  static const driver = 'driver';
  static const passenger = 'passenger';
  static const admin = 'admin';
  static const passengerNameKey = 'passenger_name';

  static Future<String?> load() async =>
      (await SharedPreferences.getInstance()).getString(key);

  static Future<void> save(String role) async =>
      (await SharedPreferences.getInstance()).setString(key, role);

  static Future<void> clear() async => (await SharedPreferences.getInstance()).remove(key);
}

/// Ilova ochilganda: bo'lim tanlanmagan bo'lsa tanlov ekrani, aks holda
/// tanlangan bo'lim.
class RoleGate extends StatefulWidget {
  final AppContext ctx;
  const RoleGate({super.key, required this.ctx});

  @override
  State<RoleGate> createState() => _RoleGateState();
}

class _RoleGateState extends State<RoleGate> {
  String? _role;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    UserRole.load().then((r) {
      if (!mounted) return;
      setState(() {
        _role = r;
        _loaded = true;
      });
    });
  }

  Future<void> _set(String? role) async {
    if (role == null) {
      await UserRole.clear();
    } else {
      await UserRole.save(role);
    }
    if (!mounted) return;
    setState(() => _role = role);
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final screen = _screen();
    if (_role == null) return screen;
    // Telefonning "orqaga" tugmasi ilovani yopmasin: bosh sahifaga qaytaradi.
    // Tanlangan bo'lim eslab qolinadi, haydovchining reysi ham to'xtamaydi.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _role = null);
      },
      child: screen,
    );
  }

  Widget _screen() {
    switch (_role) {
      case UserRole.passenger:
        return PassengerScreen(ctx: widget.ctx, onSwitchRole: () => _set(null));
      case UserRole.driver:
        return DriverGate(ctx: widget.ctx, onSwitchRole: () => _set(null));
      case UserRole.admin:
        return AdminGate(ctx: widget.ctx, onSwitchRole: () => _set(null));
      case 'passenger_signup':
        return PassengerSignupScreen(
          ctx: widget.ctx,
          onDone: () => _set(UserRole.passenger),
          onBack: () => setState(() => _role = null),
        );
      default:
        return RoleChoiceScreen(
          onPassenger: () async {
            final p = await SharedPreferences.getInstance();
            final hasName = (p.getString(UserRole.passengerNameKey) ?? '').isNotEmpty;
            if (!mounted) return;
            if (hasName) {
              await _set(UserRole.passenger);
            } else {
              setState(() => _role = 'passenger_signup');
            }
          },
          onDriver: () => _set(UserRole.driver),
          onAdmin: () => _set(UserRole.admin),
        );
    }
  }
}

class RoleChoiceScreen extends StatelessWidget {
  final VoidCallback onPassenger;
  final VoidCallback onDriver;
  final VoidCallback? onAdmin;
  const RoleChoiceScreen(
      {super.key, required this.onPassenger, required this.onDriver, this.onAdmin});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              Icon(Icons.directions_bus, size: 64, color: theme.colorScheme.primary),
              const SizedBox(height: 12),
              Text('Quva – Farg\'ona avtobuslari',
                  textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              const Text('Kim sifatida foydalanasiz?', textAlign: TextAlign.center),
              const Spacer(),
              _RoleButton(
                icon: Icons.person,
                title: 'Yo\'lovchi',
                subtitle: 'Avtobus qayerda va bekatga qachon kelishini ko\'rish',
                onTap: onPassenger,
              ),
              const SizedBox(height: 16),
              _RoleButton(
                icon: Icons.drive_eta,
                title: 'Haydovchi',
                subtitle: 'Boshqaruvchi bergan login bilan kirib, joylashuvni yuborish',
                onTap: onDriver,
              ),
              const Spacer(),
              Text('Bo\'limni keyin menyudan almashtirish mumkin.',
                  textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
              if (onAdmin != null)
                TextButton(onPressed: onAdmin, child: const Text('Boshqaruvchi (admin)')),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleButton extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  const _RoleButton(
      {required this.icon, required this.title, required this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.primaryContainer,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Icon(icon, size: 40, color: scheme.onPrimaryContainer),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(color: scheme.onPrimaryContainer)),
                    const SizedBox(height: 4),
                    Text(subtitle, style: TextStyle(color: scheme.onPrimaryContainer)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Yo'lovchi ro'yxatdan o'tishi: ism va o'z bekati. Faqat telefonda saqlanadi,
/// serverga yuborilmaydi.
class PassengerSignupScreen extends StatefulWidget {
  final AppContext ctx;
  final VoidCallback onDone;
  final VoidCallback onBack;
  const PassengerSignupScreen(
      {super.key, required this.ctx, required this.onDone, required this.onBack});

  @override
  State<PassengerSignupScreen> createState() => _PassengerSignupScreenState();
}

class _PassengerSignupScreenState extends State<PassengerSignupScreen> {
  final _name = TextEditingController();
  int _route = 0;
  int _stop = 0;
  String? _error;

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.length < 2) {
      setState(() => _error = 'Ismingizni yozing');
      return;
    }
    final p = await SharedPreferences.getInstance();
    await p.setString(UserRole.passengerNameKey, name);
    await p.setString('route_id', widget.ctx.routes[_route].id);
    await p.setInt('stop_index', _stop);
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final routes = widget.ctx.routes;
    final stops = routes[_route].stops;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: widget.onBack),
        title: const Text('Yo\'lovchi'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text('Ro\'yxatdan o\'tish. Ma\'lumotlar faqat telefoningizda saqlanadi.'),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: 'Ismingiz',
              border: const OutlineInputBorder(),
              errorText: _error,
            ),
          ),
          if (routes.length > 1) ...[
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              initialValue: _route,
              decoration: const InputDecoration(
                  labelText: 'Qaysi yo\'nalishdagi avtobusda yurasiz', border: OutlineInputBorder()),
              items: [
                for (var i = 0; i < routes.length; i++)
                  DropdownMenuItem(value: i, child: Text(routes[i].name)),
              ],
              onChanged: (v) => setState(() {
                _route = v ?? 0;
                if (_stop >= 0) _stop = 0;
              }),
            ),
          ],
          const SizedBox(height: 16),
          DropdownButtonFormField<int>(
            key: ValueKey('signup-stops-$_route'),
            initialValue: _stop,
            decoration:
                const InputDecoration(labelText: 'Odatda qaysi bekatdan chiqasiz', border: OutlineInputBorder()),
            items: [
              for (var i = 0; i < stops.length; i++)
                DropdownMenuItem(value: i, child: Text(stops[i].name)),
              const DropdownMenuItem(value: -1, child: Text('Mening joylashuvim (GPS)')),
            ],
            onChanged: (v) => setState(() => _stop = v ?? 0),
          ),
          const SizedBox(height: 24),
          FilledButton(onPressed: _save, child: const Text('Davom etish')),
        ],
      ),
    );
  }
}
