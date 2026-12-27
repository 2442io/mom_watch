import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../services/app_log.dart';
import '../services/i18n.dart';
import '../services/updater.dart';
import 'palette.dart';
import 'ui.dart';

/// Fehler-Log dieses Handys: neueste oben, nach Tagen. [from]/[to]: nur eine Tour.
class LogScreen extends StatefulWidget {
  final DateTime? from, to;
  const LogScreen({super.key, this.from, this.to});

  @override
  State<LogScreen> createState() => _LogScreenState();
}

class _LogScreenState extends State<LogScreen> {
  // Bei einer bestimmten Tour zählt der ganze Ablauf, sonst zuerst nur die Probleme
  late bool _all = widget.from != null;

  bool get _trip => widget.from != null;

  @override
  void initState() {
    super.initState();
    AppLog.reload(); // auch Einträge aus dem Hintergrund
  }

  List<LogEntry> _range(List<LogEntry> l) => [
        for (final e in l)
          if ((widget.from == null || !e.at.isBefore(widget.from!)) && (widget.to == null || !e.at.isAfter(widget.to!))) e
      ];

  /// Geteilt wird immer der ganze Ablauf, auch wenn nur Probleme angezeigt werden: Ohne das Davor hilft ein Fehler wenig.
  Future<void> _share() async {
    final now = DateTime.now();
    final name = 'mom-watch-log-${DateFormat('yyyy-MM-dd-HHmm').format(now)}.txt';
    final text = AppLog.export(_range(AppLog.entries.value), header: 'Mom Watch $appVersionLabel');
    try {
      await SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(utf8.encode(text), mimeType: 'text/plain', name: name)],
        fileNameOverrides: [name],
        subject: tr('Fehler-Log'),
      ));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        content: Text(tr('Alle Einträge auf diesem Handy löschen?')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Abbrechen'))),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('Löschen'))),
        ],
      ),
    );
    if (ok == true) await AppLog.clear();
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return ValueListenableBuilder<List<LogEntry>>(
      valueListenable: AppLog.entries,
      builder: (context, all, _) {
        final range = _range(all);
        final list = [
          for (final e in range.reversed)
            if (_all || e.level != LogLevel.info) e
        ];
        return Scaffold(
          appBar: AppBar(title: Text(_trip ? tr('Log dieser Tour') : tr('Fehler-Log')), actions: [
            IconButton(tooltip: tr('Log teilen'), icon: const Icon(Icons.share_rounded), onPressed: range.isEmpty ? null : _share),
            if (!_trip)
              IconButton(tooltip: tr('Löschen'), icon: const Icon(Icons.delete_outline_rounded), onPressed: all.isEmpty ? null : _clear),
          ]),
          body: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            itemCount: list.isEmpty ? 2 : list.length + 1,
            itemBuilder: (context, i) {
              if (i == 0) return _head(p);
              if (list.isEmpty) {
                return SoftCard(
                  child: Text(
                    range.isEmpty && _trip
                        ? tr('Für diese Zeit gibt es keine Einträge. Das Log läuft erst seit Version 0.41.0 und reicht 14 Tage zurück.')
                        : range.isEmpty
                            ? tr('Noch keine Einträge.')
                            : tr('Keine Probleme aufgezeichnet.'),
                  ),
                );
              }
              final e = list[i - 1];
              final day = i == 1 || !DateUtils.isSameDay(list[i - 2].at, e.at);
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (day) SectionTitle(DateFormat('EEEE d. MMMM', I18n.locale).format(e.at)),
                _row(p, e),
              ]);
            },
          ),
        );
      },
    );
  }

  Widget _head(Pal p) => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
            tr('Was die App im Hintergrund gemacht hat und was schiefging. Bleibt 14 Tage nur auf diesem Handy, ohne Orte und Nachrichten. Zum Fehlersuchen oben auf Teilen tippen.'),
            style: TextStyle(color: p.muted, fontSize: 14),
          ),
          const SizedBox(height: 14),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: false, label: Text(tr('Probleme'))),
              ButtonSegment(value: true, label: Text(tr('Alles'))),
            ],
            selected: {_all},
            onSelectionChanged: (v) => setState(() => _all = v.first),
          ),
        ]),
      );

  Widget _row(Pal p, LogEntry e) {
    final (icon, color) = switch (e.level) {
      LogLevel.info => (Icons.circle, p.brand),
      LogLevel.warn => (Icons.warning_amber_rounded, Theme.of(context).colorScheme.secondary),
      LogLevel.error => (Icons.error_outline_rounded, Theme.of(context).colorScheme.error),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 24,
          child: Padding(
            padding: EdgeInsets.only(top: e.level == LogLevel.info ? 6 : 1),
            child: Icon(icon, size: e.level == LogLevel.info ? 8 : 19, color: color),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${DateFormat.Hms(I18n.locale).format(e.at)} · ${e.area}', style: TextStyle(color: p.muted, fontSize: 12.5)),
            const SizedBox(height: 1),
            SelectableText(e.text, style: const TextStyle(fontSize: 15, height: 1.35)),
          ]),
        ),
      ]),
    );
  }
}
