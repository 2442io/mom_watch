import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api.dart';
import '../services/i18n.dart';
import '../services/visible_timer.dart';
import '../services/location_service.dart';
import '../services/models.dart';
import '../services/route_export.dart';
import '../services/track.dart';
import 'emergency_screen.dart' show callNumber;
import 'help_screen.dart';
import 'log_screen.dart';
import 'palette.dart';
import 'ui.dart';

/// Karte mit Route einer Unterwegs-Meldung – direkt in der App statt Google Maps.
/// Kartenbild: OpenStreetMap (kostenlos, ohne Schlüssel). Punkte: [Track] (bei Ende-zu-Ende auf dem Handy entschlüsselt).
class TripMap extends StatelessWidget {
  final Checkin checkin;
  final List<TrackPoint> points;
  final bool interactive;
  final MapController? controller;
  final bool attribution; // „© OpenStreetMap“ (große Karte zeigt es selbst über der Leiste)
  final EdgeInsets? fitPadding; // Rand beim Einpassen der Route (große Karte: unten Platz für die Leiste)
  final LatLng? me; // eigener Standort (blauer Punkt), nur wenn „Mein Standort“ an ist
  final double? meAcc;
  final VoidCallback? onMapReady;
  const TripMap({super.key, required this.checkin, required this.points, this.interactive = true, this.controller, this.attribution = true, this.fitPadding, this.me, this.meAcc, this.onMapReady});

  /// Farbe für „ich“ – wie man es von Karten-Apps kennt.
  static const meColor = Color(0xFF1A73E8);

  /// Nur für Bildschirmfotos: Kacheln aus einem Ordner ({z}/{x}/{y}.png, Zoom 14) statt aus dem Netz.
  static String? debugTileDir;

  static const _osm = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  static CameraFit fit(List<TrackPoint> pts, {EdgeInsets padding = const EdgeInsets.all(36)}) => pts.length < 2
      ? CameraFit.coordinates(coordinates: [pts.isEmpty ? const LatLng(47.5, 14.5) : pts.first.pos], maxZoom: pts.isEmpty ? 6 : 15)
      : CameraFit.coordinates(coordinates: [for (final p in pts) p.pos], padding: padding, maxZoom: 16);

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final alarm = checkin.isAlarm && checkin.status != 'due';
    final tone = alarm ? p.danger : p.brand;
    final line = [for (final x in points) x.pos];
    final end = points.isEmpty ? null : points.last;
    return FlutterMap(
      mapController: controller,
      options: MapOptions(
        initialCameraFit: fit(points, padding: fitPadding ?? EdgeInsets.all(interactive ? 56 : 28)),
        onMapReady: onMapReady,
        interactionOptions: InteractionOptions(flags: interactive ? InteractiveFlag.all & ~InteractiveFlag.rotate : InteractiveFlag.none),
        backgroundColor: dark ? const Color(0xFF1D2420) : const Color(0xFFEFEDE6),
      ),
      children: [
        TileLayer(
          urlTemplate: debugTileDir != null ? '$debugTileDir/{z}/{x}/{y}.png' : _osm,
          tileProvider: debugTileDir != null ? FileTileProvider() : null,
          userAgentPackageName: 'at.momwatch.mom_watch',
          minNativeZoom: debugTileDir != null ? 14 : 0,
          maxNativeZoom: debugTileDir != null ? 14 : 19,
          tileBuilder: dark ? darkModeTileBuilder : null,
        ),
        if (line.length > 1)
          PolylineLayer(
            polylines: [
              Polyline(
                points: line,
                strokeWidth: 9,
                color: Colors.white.withValues(alpha: dark ? .25 : .85),
              ),
              Polyline(points: line, strokeWidth: 5, color: tone),
            ],
          ),
        if (end?.acc != null && end!.acc! > 15)
          CircleLayer(
            circles: [
              CircleMarker(
                point: end.pos,
                radius: end.acc!.clamp(0, 2000),
                useRadiusInMeter: true,
                color: tone.withValues(alpha: .12),
                borderColor: tone.withValues(alpha: .4),
                borderStrokeWidth: 1,
              ),
            ],
          ),
        if (me != null && (meAcc ?? 0) > 10)
          CircleLayer(
            circles: [
              CircleMarker(
                point: me!,
                radius: meAcc!.clamp(0, 2000),
                useRadiusInMeter: true,
                color: TripMap.meColor.withValues(alpha: .10),
                borderColor: TripMap.meColor.withValues(alpha: .35),
                borderStrokeWidth: 1,
              ),
            ],
          ),
        MarkerLayer(
          markers: [
            if (me != null)
              Marker(
                point: me!,
                width: 26,
                height: 26,
                child: Semantics(
                  label: tr('Mein Standort'),
                  child: Container(
                    decoration: BoxDecoration(
                      color: TripMap.meColor,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3.5),
                      boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 5, offset: Offset(0, 1))],
                    ),
                  ),
                ),
              ),
            if (line.length > 1)
              Marker(
                point: line.first,
                width: 18,
                height: 18,
                child: Container(
                  decoration: BoxDecoration(
                    color: tone,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                  ),
                ),
              ),
            if (end != null)
              Marker(
                point: end.pos,
                width: interactive ? 64 : 48,
                height: interactive ? 64 : 48,
                child: _Me(name: checkin.traveler, color: tone, size: interactive ? 44 : 32),
              ),
          ],
        ),
        if (attribution)
          Align(
            alignment: interactive ? Alignment.bottomRight : Alignment.topRight,
            child: GestureDetector(
              onTap: interactive ? osmCopyright : null,
              child: Container(
                margin: const EdgeInsets.all(6),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(color: (dark ? Colors.black : Colors.white).withValues(alpha: .7), borderRadius: BorderRadius.circular(5)),
                child: Text('© OpenStreetMap', style: TextStyle(fontSize: 9.5, color: p.muted)),
              ),
            ),
          ),
      ],
    );
  }
}

void osmCopyright() => launchUrl(Uri.parse('https://www.openstreetmap.org/copyright'), mode: LaunchMode.externalApplication);

/// Letzter Standort: Avatar mit pulsierendem Ring.
class _Me extends StatelessWidget {
  final String name;
  final Color color;
  final double size;
  const _Me({required this.name, required this.color, required this.size});

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.center,
    children: [
      PulseDot(color: color.withValues(alpha: .35), size: size * 1.35),
      Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 2))],
        ),
        child: Avatar(name, size: size),
      ),
    ],
  );
}

/// „Standort von 14:32 · 3,4 km“
String trackSummary(List<TrackPoint> pts) {
  if (pts.isEmpty) return tr('Noch kein Standort geteilt.');
  final t = DateFormat.Hm(I18n.locale).format(pts.last.at);
  final km = Track.km(pts);
  return pts.length > 1 && km >= .05
      ? tr('Standort von {t} · {km} km Weg', {'t': t, 'km': NumberFormat('0.0', I18n.locale).format(km)})
      : tr('Standort von {t}', {'t': t});
}

/// Kurz für die kleine Karte: „13:31 · 2,8 km“
String trackShort(List<TrackPoint> pts) {
  if (pts.isEmpty) return '–';
  final t = DateFormat.Hm(I18n.locale).format(pts.last.at);
  final km = Track.km(pts);
  return km >= .05 ? '$t · ${NumberFormat('0.0', I18n.locale).format(km)} km' : t;
}

/// Kleine Karte in der Karte der Meldung; antippen öffnet die große Karte.
class TripMapPreview extends StatefulWidget {
  final Checkin checkin;
  final double height;
  const TripMapPreview({super.key, required this.checkin, this.height = 170});

  @override
  State<TripMapPreview> createState() => _TripMapPreviewState();
}

class _TripMapPreviewState extends State<TripMapPreview> {
  List<TrackPoint> _pts = const [];
  VisibleTimer? _t;
  int _gen = 0; // neue Kamera, wenn neue Punkte da sind

  @override
  void initState() {
    super.initState();
    _pts = Track.cached(widget.checkin.id);
    _load();
    _t = VisibleTimer(const Duration(seconds: 60), _load);
  }

  @override
  void didUpdateWidget(TripMapPreview old) {
    super.didUpdateWidget(old);
    if (old.checkin.locAt != widget.checkin.locAt) _load();
  }

  Future<void> _load() async {
    try {
      final pts = await Track.load(widget.checkin.id);
      if (!mounted) return;
      if (pts.length != _pts.length) _gen++;
      setState(() => _pts = pts);
    } catch (_) {
      /* nächstes Mal */
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Semantics(
      button: true,
      label: tr('Karte öffnen'),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          height: widget.height,
          child: Stack(
            children: [
              if (_pts.isEmpty)
                Container(
                  color: p.okSoft,
                  alignment: Alignment.center,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.map_rounded, color: p.brand),
                      const SizedBox(width: 8),
                      Text(
                        tr('Karte wird geladen …'),
                        style: TextStyle(color: p.brand, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                )
              else
                Positioned.fill(
                  child: IgnorePointer(
                    child: TripMap(key: ValueKey(_gen), checkin: widget.checkin, points: _pts, interactive: false, fitPadding: const EdgeInsets.fromLTRB(28, 30, 28, 56)),
                  ),
                ),
              Positioned.fill(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(onTap: () => openTripMap(context, widget.checkin)),
                ),
              ),
              Positioned(
                left: 10,
                right: 10,
                bottom: 10,
                child: IgnorePointer(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: _Chip(icon: Icons.my_location_rounded, text: trackShort(_pts)),
                      ),
                      const SizedBox(width: 8),
                      _Chip(icon: Icons.open_in_full_rounded, text: tr('Karte'), strong: true),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final IconData icon;
  final String text;
  final bool strong;
  const _Chip({required this.icon, required this.text, this.strong = false});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final fg = strong ? Colors.white : p.ink;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: strong ? p.brand : p.card.withValues(alpha: .92),
        borderRadius: BorderRadius.circular(99),
        boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 6, offset: Offset(0, 2))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: fg),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: fg, fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

void openTripMap(BuildContext context, Checkin c) => Navigator.push(context, MaterialPageRoute(builder: (_) => TripMapScreen(checkin: c)));

/// Große Karte: ganze Route, letzter Standort, Weg in km, hinfahren, anrufen. Aktualisiert sich alle 30 Sekunden.
class TripMapScreen extends StatefulWidget {
  final Checkin checkin;
  final String? myId;
  const TripMapScreen({super.key, required this.checkin, this.myId});

  /// Nur für Bildschirmfotos: eigener Standort und „Folgen“ schon an.
  static LatLng? debugMe;
  static bool debugFollow = false;

  @override
  State<TripMapScreen> createState() => _TripMapScreenState();
}

class _TripMapScreenState extends State<TripMapScreen> {
  final _map = MapController();
  List<TrackPoint> _pts = const [];
  bool _loading = true;
  bool _moved = false;
  bool _failed = false; // Route nicht geladen: dann ist auch nicht bekannt, ob eine fehlt
  bool _follow = false; // Karte bleibt bei der Person
  StreamSubscription<Position>? _meSub; // „Mein Standort“
  LatLng? _me;
  double? _meAcc;
  bool _meWaiting = false;
  VisibleTimer? _t;
  bool _mePaused = false; // „Mein Standort“ ruht, solange die App nicht zu sehen ist

  /// Das eigene GPS nur messen, solange die Karte zu sehen ist.
  void _visibility() {
    if (!AppVisible.now.value) {
      if (_meSub == null) return;
      _mePaused = true;
      _meSub?.cancel();
      _meSub = null;
    } else if (_mePaused) {
      _mePaused = false;
      _listenMe(first: false);
    }
  }

  bool get _open => widget.checkin.isOpen;

  @override
  void initState() {
    super.initState();
    AppVisible.now.addListener(_visibility);
    _pts = Track.cached(widget.checkin.id);
    _loading = _pts.isEmpty;
    if (TripMapScreen.debugMe != null) {
      _me = TripMapScreen.debugMe;
      _meAcc = 12;
      _follow = TripMapScreen.debugFollow;
    }
    _load();
    // beendete Tour (Verlauf): die Route ändert sich nicht mehr
    if (_open) _t = VisibleTimer(Duration(seconds: _follow ? 15 : 30), _load);
  }

  @override
  void dispose() {
    _t?.cancel();
    _meSub?.cancel();
    AppVisible.now.removeListener(_visibility);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final pts = await Track.load(widget.checkin.id);
      if (!mounted) return;
      final grew = pts.length != _pts.length;
      setState(() {
        _pts = pts;
        _loading = _failed = false;
      });
      if (grew && pts.isNotEmpty) {
        if (_ready) _place(); // sonst, sobald die Karte bereit ist (onMapReady)
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  static const _pad = EdgeInsets.fromLTRB(48, 96, 48, 360);
  bool _ready = false;

  void _onReady() {
    _ready = true;
    // die Karte passt die Route erst nach dem ersten Layout ein – danach erst folgen/einpassen
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pts.isNotEmpty) _place();
    });
  }

  /// Kamera nach neuen Punkten: beim Folgen zur Person, sonst (unberührt) alles einpassen.
  void _place() {
    if (_follow) {
      _center();
    } else if (!_moved) {
      _fitAll();
    }
  }

  void _fitAll() {
    try {
      final all = [..._pts, if (_me != null) TrackPoint(DateTime.now(), _me!)];
      _map.fitCamera(TripMap.fit(all, padding: _pad));
    } catch (_) {
      /* Karte noch nicht bereit */
    }
  }

  /// Letzten Standort der Person in die Mitte (über der Leiste unten).
  void _center() {
    if (_pts.isEmpty) return;
    try {
      final z = math.max(_map.camera.zoom, 16.0);
      _map.move(_pts.last.pos, z, offset: const Offset(0, -130));
    } catch (_) {
      /* Karte noch nicht bereit */
    }
  }

  void _toggleFollow() {
    setState(() => _follow = !_follow);
    _t?.cancel();
    if (_open) _t = VisibleTimer(Duration(seconds: _follow ? 15 : 30), _load);
    if (_follow) {
      _moved = true;
      _center();
      _load();
    }
  }

  Future<void> _toggleMe() async {
    if (_meSub != null || _me != null) {
      await _meSub?.cancel();
      setState(() {
        _meSub = null;
        _me = null;
        _meAcc = null;
      });
      return;
    }
    setState(() => _meWaiting = true);
    final ok = await LocationService.ensurePermission();
    if (!mounted) return;
    if (!ok) {
      setState(() => _meWaiting = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Standort ist nicht freigegeben. Bitte in den Android-Einstellungen erlauben.'))));
      return;
    }
    _listenMe(first: true);
    setState(() {});
  }

  void _listenMe({required bool first}) {
    _meSub = Geolocator.getPositionStream(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 3)).listen(
      (pos) {
        if (!mounted) return;
        setState(() {
          _me = LatLng(pos.latitude, pos.longitude);
          _meAcc = pos.accuracy;
          _meWaiting = false;
        });
        if (first) {
          first = false;
          if (!_follow) {
            _moved = true;
            _fitAll(); // Route und ich auf einen Blick
          }
        }
      },
      onError: (Object e) {
        if (mounted) setState(() => _meWaiting = false);
      },
    );
  }

  Future<void> _gmaps() async {
    if (_pts.length < 2) return;
    await launchUrl(RouteExport.googleMapsUrl(_pts), mode: LaunchMode.externalApplication);
  }

  Future<void> _gpx() async {
    if (_pts.length < 2) return;
    try {
      await RouteExport.shareGpx(widget.checkin, _pts);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Widget _roundButton({required String tag, required String tooltip, required IconData icon, required VoidCallback? onPressed, bool active = false, Color? activeColor, bool busy = false}) {
    final p = Pal.of(context);
    final on = activeColor ?? p.brand;
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: FloatingActionButton.small(
        heroTag: tag,
        tooltip: tooltip,
        elevation: 2,
        backgroundColor: active ? on : p.card,
        foregroundColor: active ? Colors.white : (activeColor ?? p.brand),
        onPressed: onPressed,
        child: busy ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: activeColor ?? p.brand)) : Icon(icon),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.checkin;
    final p = Pal.of(context);
    final hm = DateFormat.Hm(I18n.locale);
    final end = _pts.isEmpty ? null : _pts.last;
    final ago = end == null ? null : DateTime.now().difference(end.at);
    final km = Track.km(_pts);
    final done = !_open;
    final canExport = _pts.length > 1;
    final noRoute = done && !_loading && !_failed && !canExport;
    final ended = c.endedAt ?? end?.at ?? c.deadline;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: Padding(
          padding: const EdgeInsets.all(6),
          child: IconButton.filledTonal(
            style: IconButton.styleFrom(backgroundColor: p.card.withValues(alpha: .95)),
            tooltip: tr('Zurück'),
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        actions: [
          if (!done && canExport)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: DecoratedBox(
                decoration: BoxDecoration(color: p.card.withValues(alpha: .95), shape: BoxShape.circle),
                child: PopupMenuButton<String>(
                  tooltip: tr('Weg weitergeben'),
                  icon: const Icon(Icons.more_vert_rounded),
                  onSelected: (v) => v == 'gpx' ? _gpx() : _gmaps(),
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 'gmaps', child: ListTile(leading: const Icon(Icons.directions_walk_rounded), title: Text(tr('Weg in Google Maps')), contentPadding: EdgeInsets.zero)),
                    PopupMenuItem(value: 'gpx', child: ListTile(leading: const Icon(Icons.file_download_outlined), title: Text(tr('Als GPX-Datei teilen')), contentPadding: EdgeInsets.zero)),
                  ],
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: DecoratedBox(
              decoration: BoxDecoration(color: p.card.withValues(alpha: .95), shape: BoxShape.circle),
              child: const HelpButton(),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: _loading
                ? Center(child: CircularProgressIndicator(color: p.brand))
                : Listener(
                    onPointerDown: (_) {
                      _moved = true;
                      if (_follow) setState(() => _follow = false); // selbst verschieben beendet das Folgen
                    },
                    child: TripMap(checkin: c, points: _pts, controller: _map, attribution: false, fitPadding: _pad, me: _me, meAcc: _meAcc, onMapReady: _onReady),
                  ),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // über der Leiste: Quelle der Karte, „Ganze Route“, „Folgen“, „Mein Standort“
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      GestureDetector(
                        onTap: osmCopyright,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: p.card.withValues(alpha: .85), borderRadius: BorderRadius.circular(6)),
                          child: Text('© OpenStreetMap', style: TextStyle(fontSize: 10.5, color: p.muted)),
                        ),
                      ),
                      const Spacer(),
                      if (!_loading && _pts.length > 1)
                        _roundButton(
                          tag: 'fit',
                          tooltip: tr('Ganze Route'),
                          icon: Icons.fit_screen_rounded,
                          onPressed: () {
                            setState(() => _follow = false);
                            _moved = false;
                            _fitAll();
                          },
                        ),
                      if (!_loading && !done && _pts.isNotEmpty)
                        _roundButton(
                          tag: 'follow',
                          tooltip: _follow ? tr('Nicht mehr folgen') : tr('{name} folgen', {'name': c.traveler}),
                          icon: Icons.center_focus_strong_rounded,
                          active: _follow,
                          onPressed: _toggleFollow,
                        ),
                      if (!_loading)
                        _roundButton(
                          tag: 'me',
                          tooltip: _me != null ? tr('Mein Standort aus') : tr('Mein Standort'),
                          icon: _me != null ? Icons.my_location_rounded : Icons.location_searching_rounded,
                          active: _me != null,
                          activeColor: TripMap.meColor,
                          busy: _meWaiting,
                          onPressed: _toggleMe,
                        ),
                    ],
                  ),
                  if (_follow || _me != null) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(color: p.card.withValues(alpha: .92), borderRadius: BorderRadius.circular(99)),
                        child: Text(
                          [
                            if (_follow) tr('Karte folgt {name}', {'name': c.traveler}),
                            if (_me != null && end != null)
                              done
                                  ? tr('Du bist {d} vom Weg entfernt', {'d': _dist(_nearest(_me!))})
                                  : tr('Du bist {d} entfernt', {'d': _dist(Track.km([TrackPoint(end.at, _me!), end]))}),
                          ].join(' · '),
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.ink),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  SoftCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Avatar(c.traveler, size: 46),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${c.act.emoji}  ${c.title.isNotEmpty ? c.title : c.whoWith(widget.myId ?? '')}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -.3),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    done
                                        ? tr('{name} · {day}', {'name': c.traveler, 'day': DateFormat('EEEE d. MMMM', I18n.locale).format(c.startedAt)})
                                        : end == null
                                        ? (_loading ? tr('Karte wird geladen …') : tr('Noch kein Standort geteilt.'))
                                        : ago!.inMinutes < 1
                                        ? tr('{name} · Standort gerade eben', {'name': c.traveler})
                                        : tr('{name} · Standort von {t} (vor {m} Min.)', {'name': c.traveler, 't': hm.format(end.at), 'm': ago.inMinutes}),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: p.muted, fontSize: 14),
                                  ),
                                ],
                              ),
                            ),
                            if (c.isOpen && !c.isAlarm) PulseDot(color: p.brand, size: 10),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            _Stat(value: NumberFormat('0.0', I18n.locale).format(km), unit: 'km', label: tr('Weg')),
                            _Stat(value: hm.format(c.startedAt), unit: '', label: tr('Start')),
                            done
                                ? _Stat(value: hm.format(ended), unit: '', label: c.roundTrip ? tr('zurück') : tr('angekommen'))
                                : _Stat(value: hm.format(c.deadline), unit: '', label: c.roundTrip ? tr('zurück bis') : tr('Ankunft bis')),
                          ],
                        ),
                        const SizedBox(height: 14),
                        if (noRoute)
                          _NoRoute(checkin: c, points: _pts.length, mine: c.travelerId.isNotEmpty && c.travelerId == (widget.myId ?? Api.instance.last?.myId))
                        else if (done)
                          Row(
                            children: [
                              Expanded(
                                child: BrandButton(
                                  label: tr('Google Maps'),
                                  icon: Icons.directions_walk_rounded,
                                  height: 50,
                                  onPressed: canExport ? _gmaps : null,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                                  onPressed: canExport ? _gpx : null,
                                  icon: const Icon(Icons.file_download_outlined),
                                  label: Text(tr('GPX-Datei')),
                                ),
                              ),
                            ],
                          )
                        else
                          Row(
                            children: [
                              Expanded(
                                child: BrandButton(
                                  label: tr('Hinfahren'),
                                  icon: Icons.directions_car_rounded,
                                  height: 50,
                                  gradient: c.isAlarm && c.status != 'due' ? p.dangerGradient : null,
                                  onPressed: end == null
                                      ? null
                                      : () => launchUrl(
                                          Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${end.pos.latitude},${end.pos.longitude}'),
                                          mode: LaunchMode.externalApplication,
                                        ),
                                ),
                              ),
                              if (c.travelerPhone.isNotEmpty) ...[
                                const SizedBox(width: 10),
                                IconButton.filledTonal(
                                  tooltip: tr('{name} anrufen', {'name': c.traveler}),
                                  style: IconButton.styleFrom(minimumSize: const Size(50, 50)),
                                  onPressed: () => callNumber(c.travelerPhone),
                                  icon: const Icon(Icons.call_rounded),
                                ),
                              ],
                            ],
                          ),
                        if (!noRoute) const SizedBox(height: 8),
                        if (!noRoute) Text(
                          done
                              ? tr('Google Maps zeigt den Weg ungefähr, die GPX-Datei genau. Gespeichert bis {d}.',
                                  {'d': DateFormat('d. MMMM', I18n.locale).format(ended.add(Duration(days: Track.keepDays)))})
                              : tr('Nur während der Tour geteilt. Die Route wird {n} Tage nach dem Ende gelöscht.', {'n': Track.keepDays}),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: p.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Abstand zum nächsten Punkt des Wegs (km) – zum Nachgehen wichtiger als der Abstand zum Ende.
  double _nearest(LatLng me) {
    var best = double.infinity;
    for (final x in _pts) {
      final d = Track.km([TrackPoint(x.at, me), x]);
      if (d < best) best = d;
    }
    return best;
  }

  /// „350 m“ / „2,4 km“
  String _dist(double km) => km < 1 ? '${(km * 1000 / 10).round() * 10} m' : '${NumberFormat('0.0', I18n.locale).format(km)} km';
}

class _Stat extends StatelessWidget {
  final String value, unit, label;
  const _Stat({required this.value, required this.unit, required this.label});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Expanded(
      child: Column(
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: value,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -.4),
                ),
                if (unit.isNotEmpty)
                  TextSpan(
                    text: ' $unit',
                    style: TextStyle(fontSize: 13, color: p.muted, fontWeight: FontWeight.w600),
                  ),
              ],
            ),
          ),
          Text(
            label,
            style: TextStyle(fontSize: 12, color: p.muted, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// Beendete Tour ohne Weg: sagen, was fehlt, statt zweier grauer Knöpfe. Bei der eigenen Tour führt ein
/// Knopf zu den Log-Einträgen genau dieser Zeit.
class _NoRoute extends StatelessWidget {
  final Checkin checkin;
  final int points;
  final bool mine;
  const _NoRoute({required this.checkin, required this.points, required this.mine});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    final locked = Track.locked(checkin.id);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(locked > 0 ? Icons.lock_outline_rounded : Icons.location_off_rounded, color: p.muted, size: 22),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Kein Weg aufgezeichnet'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
            const SizedBox(height: 2),
            Text(
              locked > 0
                  ? tr('Der Weg ist verschlüsselt und auf diesem Handy nicht lesbar.')
                  : points == 0
                      ? tr('Während dieser Tour kam kein Standort an.')
                      : tr('Während dieser Tour kam nur ein einziger Standort an.'),
              style: TextStyle(color: p.muted, fontSize: 14),
            ),
          ]),
        ),
      ]),
      if (mine) ...[
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
          icon: const Icon(Icons.receipt_long_rounded),
          label: Text(tr('Was war los? Log ansehen')),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => LogScreen(
                from: checkin.startedAt.subtract(const Duration(minutes: 5)),
                to: (checkin.endedAt ?? checkin.deadline).add(const Duration(minutes: 5)),
              ),
            ),
          ),
        ),
      ],
    ]);
  }
}
