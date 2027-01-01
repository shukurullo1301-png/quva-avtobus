import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../services/backend.dart';
import 'driver_screen.dart' show LoginForm;

/// Boshqaruvchi bo'limi: haydovchilarni qo'shish va o'chirish.
class AdminGate extends StatelessWidget {
  final AppContext ctx;
  final VoidCallback onSwitchRole;
  const AdminGate({super.key, required this.ctx, required this.onSwitchRole});

  @override
  Widget build(BuildContext context) {
    final actions = [
      IconButton(
        tooltip: 'Bo\'limni almashtirish',
        icon: const Icon(Icons.swap_horiz),
        onPressed: onSwitchRole,
      ),
    ];
    if (!ctx.firebaseReady) {
      return Scaffold(
        appBar: AppBar(title: const Text('Boshqaruvchi'), actions: actions),
        body: const Padding(
          padding: EdgeInsets.all(24),
          child: Text('Sinov versiyasida boshqaruvchi bo\'limi ishlamaydi.'),
        ),
      );
    }
    final admin = AdminService(ctx.db!);
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final user = snap.data;
        if (user == null) {
          return StreamBuilder<bool>(
            stream: admin.watchAdminSet(),
            builder: (context, set) => Scaffold(
              appBar: AppBar(title: const Text('Boshqaruvchi'), actions: actions),
              body: !set.hasData
                  ? const Center(child: CircularProgressIndicator())
                  : set.data!
                      ? const LoginForm(intro: 'Boshqaruvchi login va paroli bilan kiring.')
                      : _FirstAdminForm(admin: admin),
            ),
          );
        }
        return StreamBuilder<bool>(
          stream: admin.watchIsAdmin(user.uid),
          builder: (context, isAdmin) {
            if (!isAdmin.hasData && !isAdmin.hasError) {
              return const Scaffold(body: Center(child: CircularProgressIndicator()));
            }
            if (isAdmin.data != true) {
              return Scaffold(
                appBar: AppBar(title: const Text('Boshqaruvchi'), actions: actions),
                body: ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    const Text('Bu hisob boshqaruvchi emas.'),
                    const SizedBox(height: 16),
                    FilledButton(
                        onPressed: () => DriverAuth.signOut(), child: const Text('Chiqish')),
                  ],
                ),
              );
            }
            return AdminScreen(admin: admin, actions: actions);
          },
        );
      },
    );
  }
}

/// Birinchi ishga tushirishda boshqaruvchi hisobini yaratish.
class _FirstAdminForm extends StatefulWidget {
  final AdminService admin;
  const _FirstAdminForm({required this.admin});
  @override
  State<_FirstAdminForm> createState() => _FirstAdminFormState();
}

class _FirstAdminFormState extends State<_FirstAdminForm> {
  final _login = TextEditingController();
  final _pass = TextEditingController();
  final _pass2 = TextEditingController();
  String? _error;
  bool _busy = false;

  Future<void> _submit() async {
    if (_pass.text != _pass2.text) {
      setState(() => _error = 'Parollar bir xil emas');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await widget.admin.createFirstAdmin(_login.text, _pass.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err;
    });
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration dec(String l) => InputDecoration(labelText: l, border: const OutlineInputBorder());
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Text(
          'Boshqaruvchi hali yo\'q. O\'zingiz uchun login va parol o\'ylab toping. '
          'Bu faqat bir marta qilinadi: shundan keyin boshqa hech kim boshqaruvchi bo\'la olmaydi.',
        ),
        const SizedBox(height: 16),
        TextField(controller: _login, autocorrect: false, decoration: dec('Login (masalan, admin)')),
        const SizedBox(height: 12),
        TextField(controller: _pass, obscureText: true, decoration: dec('Parol (kamida 8 belgi)')),
        const SizedBox(height: 12),
        TextField(controller: _pass2, obscureText: true, decoration: dec('Parolni takrorlang')),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(_busy ? 'Yaratilmoqda...' : 'Boshqaruvchi hisobini yaratish'),
        ),
      ],
    );
  }
}

class AdminScreen extends StatelessWidget {
  final AdminService admin;
  final List<Widget> actions;
  const AdminScreen({super.key, required this.admin, required this.actions});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Haydovchilar'),
        actions: [
          ...actions,
          IconButton(
            tooltip: 'Chiqish',
            icon: const Icon(Icons.logout),
            onPressed: () => DriverAuth.signOut(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.person_add),
        label: const Text('Haydovchi qo\'shish'),
        onPressed: () => showDialog<void>(
          context: context,
          builder: (_) => _AddDriverDialog(admin: admin),
        ),
      ),
      body: StreamBuilder<List<DriverEntry>>(
        stream: admin.watchDrivers(),
        builder: (context, snap) {
          if (snap.hasError) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Text('Ro\'yxatni o\'qib bo\'lmadi. Internetni tekshiring.'),
            );
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final list = snap.data!;
          if (list.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Text('Hali haydovchi yo\'q. Pastdagi "Haydovchi qo\'shish" tugmasini bosing.'),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.only(bottom: 96),
            itemCount: list.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final d = list[i];
              return SwitchListTile(
                title: Text(d.name),
                subtitle: Text([
                  'Avtobus ${d.bus}',
                  if (d.phone.isNotEmpty) d.phone,
                  'login: ${d.login}',
                ].join(' · ')),
                value: d.enabled,
                onChanged: (v) => admin.setEnabled(d.uid, v),
              );
            },
          );
        },
      ),
    );
  }
}

class _AddDriverDialog extends StatefulWidget {
  final AdminService admin;
  const _AddDriverDialog({required this.admin});
  @override
  State<_AddDriverDialog> createState() => _AddDriverDialogState();
}

class _AddDriverDialogState extends State<_AddDriverDialog> {
  final _name = TextEditingController();
  final _bus = TextEditingController();
  final _login = TextEditingController();
  final _pass = TextEditingController();
  final _phone = TextEditingController();
  String? _error;
  bool _busy = false;

  Future<void> _submit() async {
    final data = NewDriverData(
        name: _name.text,
        busNumber: _bus.text,
        login: _login.text,
        password: _pass.text,
        phone: _phone.text);
    final v = data.validate();
    if (v != null) {
      setState(() => _error = v);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await widget.admin.addDriver(data);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _busy = false;
        _error = err;
      });
      return;
    }
    final login = _login.text.trim().toLowerCase();
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: const Duration(seconds: 8),
      content: Text('Qo\'shildi. Haydovchiga bering: login $login va siz yozgan parol'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration dec(String l) => InputDecoration(labelText: l, border: const OutlineInputBorder());
    return AlertDialog(
      title: const Text('Yangi haydovchi'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: dec('Ism va familiya')),
            const SizedBox(height: 12),
            TextField(controller: _bus, decoration: dec('Avtobus raqami (masalan, 40 609 RAA)')),
            const SizedBox(height: 12),
            TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: dec('Telefon (yo\'lovchilarga ko\'rinadi)')),
            const SizedBox(height: 12),
            TextField(controller: _login, autocorrect: false, decoration: dec('Login (masalan, ali01)')),
            const SizedBox(height: 12),
            TextField(controller: _pass, decoration: dec('Parol (kamida 6 belgi)')),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Bekor qilish')),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(_busy ? 'Qo\'shilmoqda...' : 'Qo\'shish'),
        ),
      ],
    );
  }
}
