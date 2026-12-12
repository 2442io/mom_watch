import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/i18n.dart';
import '../services/models.dart';
import '../services/track.dart';
import 'emergency_screen.dart' show callNumber;
import 'help_screen.dart';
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
  const TripMap({super.key, required this.checkin, required this.points, this.interactive = true, this.controller, this.attribution = true, this.fitPadding});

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
        MarkerLayer(
          markers: [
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
  Timer? _t;
  int _gen = 0; // neue Kamera, wenn neue Punkte da sind

  @override
  void initState() {
    super.initState();
    _pts = Track.cached(widget.checkin.id);
    _load();
    _t = Timer.periodic(const Duration(seconds: 60), (_) => _load());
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

  @override
  State<TripMapScreen> createState() => _TripMapScreenState();
}

class _TripMapScreenState extends State<TripMapScreen> {
  final _map = MapController();
  List<TrackPoint> _pts = const [];
  bool _loading = true;
  bool _moved = false;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _pts = Track.cached(widget.checkin.id);
    _loading = _pts.isEmpty;
    _load();
    _t = Timer.periodic(const Duration(seconds: 30), (_) => _load());
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final pts = await Track.load(widget.checkin.id);
      if (!mounted) return;
      final grew = pts.length != _pts.length;
      setState(() {
        _pts = pts;
        _loading = false;
      });
      if (grew && !_moved && pts.isNotEmpty) _fitAll();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  static const _pad = EdgeInsets.fromLTRB(48, 96, 48, 340);

  void _fitAll() {
    try {
      _map.fitCamera(TripMap.fit(_pts, padding: _pad));
    } catch (_) {
      /* Karte noch nicht bereit */
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.checkin;
    final p = Pal.of(context);
    final hm = DateFormat.Hm(I18n.locale);
    final end = _pts.isEmpty ? null : _pts.last;
    final ago = end == null ? null : DateTime.now().difference(end.at);
    final km = Track.km(_pts);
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
                    onPointerDown: (_) => _moved = true,
                    child: TripMap(checkin: c, points: _pts, controller: _map, attribution: false, fitPadding: _pad),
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
                  // über der Leiste: Quelle der Karte und „Ganze Route“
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
                        FloatingActionButton.small(
                          heroTag: 'fit',
                          tooltip: tr('Ganze Route'),
                          elevation: 2,
                          backgroundColor: p.card,
                          foregroundColor: p.brand,
                          onPressed: () {
                            _moved = false;
                            _fitAll();
                          },
                          child: const Icon(Icons.fit_screen_rounded),
                        ),
                    ],
                  ),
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
                                    end == null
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
                            _Stat(value: hm.format(c.deadline), unit: '', label: c.roundTrip ? tr('zurück bis') : tr('Ankunft bis')),
                          ],
                        ),
                        const SizedBox(height: 14),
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
                        const SizedBox(height: 8),
                        Text(
                          tr('Nur während der Tour sichtbar. Die Route wird einen Tag nach dem Ende gelöscht.'),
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
