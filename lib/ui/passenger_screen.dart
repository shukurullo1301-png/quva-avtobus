import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/eta.dart';
import '../core/geo.dart';
import '../data/models.dart';
import '../data/route_data.dart';
import '../main.dart';
import '../services/backend.dart';

LatLng _ll(GeoPoint p) => LatLng(p.lat, p.lng);

String lastSeenText(int minutes) {
  if (minutes < 1) return 'hozir';
  if (minutes < 60) return '$minutes daqiqa oldin';
  final h = minutes ~/ 60;
  return '$h soat oldin';
}

String etaText(EtaResult r) {
  if (r.passed) return 'Bekatdan o\'tib ketdi';
  if (r.offRoute) return 'Yo\'nalishdan tashqarida';
  final m = r.minutes ?? 0;
  if (m <= 1) return 'Yetib kelyapti';
  return r.stale ? 'taxminan $m daqiqada' : '$m daqiqada';
}

class PassengerScreen extends StatefulWidget {
  final AppContext ctx;
  /// Bo'lim tanlov ekraniga qaytish (bo'lmasa, menyuda haydovchi rejimi chiqadi).
  final VoidCallback? onSwitchRole;
  const PassengerScreen({super.key, required this.ctx, this.onSwitchRole});

  @override
  State<PassengerScreen> createState() => _PassengerScreenState();
}

class _PassengerScreenState extends State<PassengerScreen> {
  late final Map<String, EtaCalculator> _calcs = {
    for (final r in widget.ctx.routes) r.id: EtaCalculator(r.path)
  };
  /// Tanlangan yo'nalish ([AppContext.routes] ichidagi o'rni).
  int _routeIndex = 0;
  RouteData get _route => widget.ctx.routes[_routeIndex];
  final _map = MapController();
  StreamSubscription<List<BusState>>? _sub;
  Timer? _tick;
  List<BusState> _all = const [];
  /// Tanlangan bekat; [myLocationIndex] bo'lsa, yo'lovchining o'z joylashuvi.
  int _stopIndex = 0;
  static const int myLocationIndex = -1;
  GeoPoint? _myPoint;
  String? _myError;
  bool _connected = false;

  @override
  void initState() {
    super.initState();
    _sub = widget.ctx.source.watchBuses().listen((b) {
      setState(() {
        _all = b;
        _connected = true;
      });
    });
    // "N daqiqa oldin" yozuvlari yangilanib turishi uchun.
    _tick = Timer.periodic(const Duration(seconds: 15), (_) => setState(() {}));
    SharedPreferences.getInstance().then((p) {
      final routeId = p.getString('route_id');
      final ri = widget.ctx.routes.indexWhere((r) => r.id == routeId);
      final i = p.getInt('stop_index') ?? 0;
      if (!mounted) return;
      if (ri > 0) setState(() => _routeIndex = ri);
      if (i == myLocationIndex) {
        _selectStop(i);
      } else if (i >= 0 && i < _route.stops.length) {
        setState(() => _stopIndex = i);
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final route = _route;
    final calc = _calcs[route.id]!;
    final usingMe = _stopIndex == myLocationIndex;
    final GeoPoint? stopPoint =
        usingMe ? _myPoint : route.stops[_stopIndex].point;
    final now = DateTime.now();
    final buses = visibleBuses(_all, now)
        .where((b) => routeFor(widget.ctx.routes, b.routeId).id == route.id)
        .toList();
    final rows = buses
        .map((b) => (
              bus: b,
              eta: calc.estimate(
                  point: b.point!,
                  direction: b.direction,
                  stop: stopPoint ?? route.stops.first.point,
                  now: now)
            ))
        .toList()
      ..sort((a, b) {
        // Kelayotganlar oldin, eng yaqini birinchi.
        final am = a.eta.passed ? 1 << 20 : (a.eta.minutes ?? 0);
        final bm = b.eta.passed ? 1 << 20 : (b.eta.minutes ?? 0);
        return am.compareTo(bm);
      });

    final center = route.path.pointAt(route.path.lengthM / 2);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.ctx.routes.length > 1 ? 'Quva – Farg\'ona' : route.name),
        actions: [
          if (widget.ctx.source.isDemo)
            const Padding(
              padding: EdgeInsets.only(right: 4),
              child: Chip(label: Text('Namoyish')),
            ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'driver') Navigator.of(context).pushNamed('/driver');
              if (v == 'role') widget.onSwitchRole?.call();
              if (v == 'demo') {
                final p = await SharedPreferences.getInstance();
                final cur = p.getBool('force_demo') ?? false;
                await p.setBool('force_demo', !cur);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('O\'zgarish ilova qayta ochilganda kuchga kiradi')));
              }
            },
            itemBuilder: (_) => [
              if (widget.onSwitchRole != null)
                const PopupMenuItem(value: 'role', child: Text('Bo\'limni almashtirish'))
              else
                const PopupMenuItem(value: 'driver', child: Text('Haydovchi rejimi')),
              if (widget.ctx.firebaseReady)
                const PopupMenuItem(value: 'demo', child: Text('Namoyish rejimini yoqish/o\'chirish')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            flex: 3,
            child: FlutterMap(
              mapController: _map,
              options: MapOptions(initialCenter: _ll(center), initialZoom: 11),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'uz.quvabus.quva_avtobus',
                ),
                PolylineLayer(polylines: [
                  for (final other in widget.ctx.routes)
                    if (other.id != route.id)
                      Polyline(
                        points: other.path.points.map(_ll).toList(),
                        strokeWidth: 3,
                        color: Colors.grey.withValues(alpha: 0.5),
                      ),
                  Polyline(
                    points: route.path.points.map(_ll).toList(),
                    strokeWidth: 5,
                    color: scheme.primary.withValues(alpha: 0.6),
                  ),
                ]),
                MarkerLayer(markers: [
                  for (var i = 0; i < route.stops.length; i++)
                    Marker(
                      point: _ll(route.stops[i].point),
                      width: 22,
                      height: 22,
                      child: GestureDetector(
                        onTap: () => _selectStop(i),
                        child: Container(
                          decoration: BoxDecoration(
                            color: i == _stopIndex ? scheme.tertiary : Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(color: scheme.primary, width: 3),
                          ),
                        ),
                      ),
                    ),
                  if (_myPoint != null)
                    Marker(
                      point: _ll(_myPoint!),
                      width: 30,
                      height: 30,
                      child: Icon(Icons.person_pin_circle, color: scheme.tertiary, size: 30),
                    ),
                  for (final r in rows)
                    Marker(
                      point: _ll(r.eta.estimatedPosition),
                      width: 74,
                      height: 34,
                      child: GestureDetector(
                        onTap: () => _showBus(r.bus, r.eta),
                        child: _BusBadge(bus: r.bus, stale: r.eta.stale),
                      ),
                    ),
                ]),
                Align(
                  alignment: Alignment.bottomRight,
                  child: GestureDetector(
                    onTap: () => launchUrl(Uri.parse('https://www.openstreetmap.org/copyright')),
                    child: Container(
                      color: Colors.white70,
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      child: const Text('© OpenStreetMap', style: TextStyle(fontSize: 11)),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.ctx.routes.length > 1)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: SegmentedButton<int>(
                      segments: [
                        for (var i = 0; i < widget.ctx.routes.length; i++)
                          ButtonSegment(value: i, label: Text(widget.ctx.routes[i].name)),
                      ],
                      selected: {_routeIndex},
                      onSelectionChanged: (v) => _selectRoute(v.first),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: DropdownButtonFormField<int>(
                    key: ValueKey('stops-${route.id}'),
                    initialValue: _stopIndex,
                    decoration: const InputDecoration(
                        labelText: 'Mening bekatim', border: OutlineInputBorder()),
                    items: [
                      const DropdownMenuItem(
                          value: myLocationIndex, child: Text('Mening joylashuvim (GPS)')),
                      for (var i = 0; i < route.stops.length; i++)
                        DropdownMenuItem(value: i, child: Text(route.stops[i].name)),
                    ],
                    onChanged: (v) => v == null ? null : _selectStop(v),
                  ),
                ),
                if (usingMe && (_myPoint == null || _myError != null))
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(_myError ?? 'Joylashuvingiz aniqlanmoqda...',
                        style: TextStyle(color: _myError == null ? null : scheme.error)),
                  ),
                Expanded(
                  child: !_connected
                      ? const Center(child: CircularProgressIndicator())
                      : rows.isEmpty
                          ? const Center(
                              child: Padding(
                              padding: EdgeInsets.all(24),
                              child: Text('Hozir reysdagi avtobus yo\'q',
                                  textAlign: TextAlign.center),
                            ))
                          : ListView(
                              children: [
                                for (final r in rows)
                                  ListTile(
                                    leading: Icon(Icons.directions_bus,
                                        color: r.eta.stale ? Colors.grey : scheme.primary),
                                    title: Text('${r.bus.number} · ${r.bus.direction.label}'),
                                    subtitle: Text(
                                        'Oxirgi marta ${lastSeenText(r.eta.lastSeenMinutes)} ko\'rindi'),
                                    trailing: Text(etaText(r.eta),
                                        style: const TextStyle(fontWeight: FontWeight.w600)),
                                    onTap: () => _showBus(r.bus, r.eta),
                                  ),
                              ],
                            ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Avtobus bosilganda: raqami, haydovchi ismi va telefoni.
  Future<void> _showBus(BusState bus, EtaResult eta) async {
    _map.move(_ll(eta.estimatedPosition), 13);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => _BusInfoSheet(
        bus: bus,
        eta: eta,
        info: widget.ctx.source.driverInfo(bus.id),
      ),
    );
  }

  Future<void> _selectRoute(int ri) async {
    if (ri == _routeIndex) return;
    setState(() {
      _routeIndex = ri;
      if (_stopIndex != myLocationIndex) _stopIndex = 0;
    });
    final p = await SharedPreferences.getInstance();
    await p.setString('route_id', _route.id);
    if (_stopIndex != myLocationIndex) await p.setInt('stop_index', _stopIndex);
    _map.move(_ll(_route.path.pointAt(_route.path.lengthM / 2)), 11);
  }

  Future<void> _selectStop(int i) async {
    setState(() => _stopIndex = i);
    (await SharedPreferences.getInstance()).setInt('stop_index', i);
    if (i == myLocationIndex) await _locateMe();
  }

  /// Yo'lovchining joylashuvini aniqlaydi: shunda bekat ro'yxatida bo'lmagan
  /// joyda turgan yo'lovchi ham avtobus qachon kelishini ko'radi.
  Future<void> _locateMe() async {
    setState(() => _myError = null);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        setState(() => _myError = 'Telefonda joylashuv (GPS) o\'chiq.');
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        setState(() => _myError = 'Joylashuvga ruxsat berilmadi. Ro\'yxatdan bekatni tanlang.');
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)));
      if (!mounted) return;
      setState(() => _myPoint = GeoPoint(pos.latitude, pos.longitude));
      _map.move(_ll(_myPoint!), 12);
    } catch (_) {
      if (mounted) setState(() => _myError = 'Joylashuvni aniqlab bo\'lmadi. Qayta tanlab ko\'ring.');
    }
  }
}

class _BusInfoSheet extends StatelessWidget {
  final BusState bus;
  final EtaResult eta;
  final Future<DriverPublicInfo?> info;
  const _BusInfoSheet({required this.bus, required this.eta, required this.info});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(bus.number, style: t.headlineSmall),
            const SizedBox(height: 4),
            Text('${bus.direction.label} · ${etaText(eta)}'),
            const SizedBox(height: 16),
            FutureBuilder<DriverPublicInfo?>(
              future: info,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const LinearProgressIndicator();
                }
                final d = snap.data;
                if (d == null) {
                  return const Text('Haydovchi ma\'lumoti kiritilmagan.');
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      const Icon(Icons.person),
                      const SizedBox(width: 8),
                      Expanded(child: Text(d.name, style: t.titleMedium)),
                    ]),
                    if (d.phone.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        icon: const Icon(Icons.call),
                        label: Text(d.phone),
                        onPressed: () => launchUrl(
                            Uri.parse('tel:${d.phone.replaceAll(RegExp(r'[^0-9+]'), '')}')),
                      ),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _BusBadge extends StatelessWidget {
  final BusState bus;
  final bool stale;
  const _BusBadge({required this.bus, required this.stale});

  @override
  Widget build(BuildContext context) {
    final color = stale
        ? Colors.grey.shade600
        : (bus.direction == TripDirection.forward
            ? const Color(0xFF1565C0)
            : const Color(0xFF2E7D32));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [BoxShadow(blurRadius: 3, color: Colors.black26)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(bus.direction == TripDirection.forward ? Icons.west : Icons.east,
              size: 14, color: Colors.white),
          const SizedBox(width: 2),
          Flexible(
            child: Text(stale ? '~${bus.number}' : bus.number,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}
