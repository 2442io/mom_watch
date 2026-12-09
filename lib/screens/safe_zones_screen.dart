import 'package:flutter/material.dart';

import '../services/i18n.dart';
import '../services/safe_zones.dart';
import 'help_screen.dart';
import 'palette.dart';
import 'ui.dart';

/// Einstellungen › Sichere Orte: Orte anlegen (aktueller Standort) und wählen, was beim Ankommen passiert.
class SafeZonesScreen extends StatefulWidget {
  const SafeZonesScreen({super.key});

  @override
  State<SafeZonesScreen> createState() => _SafeZonesScreenState();
}

class _SafeZonesScreenState extends State<SafeZonesScreen> {
  bool _busy = false;

  Future<void> _add() async {
    final name = TextEditingController();
    var radius = 150;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: Text(tr('Sicheren Ort hinzufügen')),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Dein aktueller Standort wird gespeichert. Am besten direkt dort hinzufügen, z. B. zu Hause.')),
            const SizedBox(height: 12),
            TextField(
              controller: name,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: tr('Name'), hintText: tr('z. B. Zuhause, Elternhaus, Büro')),
            ),
            const SizedBox(height: 14),
            Text(tr('Umkreis'), style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, children: [
              for (final r in [100, 150, 300, 500])
                ChoiceChip(label: Text('$r m'), selected: radius == r, onSelected: (_) => set(() => radius = r)),
            ]),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Abbrechen'))),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('Hier speichern'))),
          ],
        ),
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    final z = await SafeZones.addHere(name.text, radius);
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(z == null
            ? tr('Standort nicht verfügbar. Bitte Standort einschalten und erlauben.')
            : tr('„{n}“ gespeichert.', {'n': z.name}))));
  }

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Sichere Orte')), actions: const [HelpButton()]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : _add,
        icon: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.add_location_alt_rounded),
        label: Text(tr('Ort hinzufügen')),
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([SafeZones.zones, SafeZones.auto]),
        builder: (context, _) => ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
          Text(
            tr('Kommst du während einer Unterwegs-Meldung an einem sicheren Ort an, erinnert dich die App, die Meldung zu beenden – oder beendet sie von selbst. Die Orte bleiben nur auf diesem Handy. Funktioniert nur, wenn der Standort für die Tour geteilt wird (nicht bei „Aus“).'),
            style: TextStyle(color: p.muted, fontSize: 15, height: 1.4),
          ),
          const SizedBox(height: 14),
          SoftCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              RadioGroup<bool>(
                groupValue: SafeZones.auto.value,
                onChanged: (v) => SafeZones.setAuto(v ?? false),
                child: Column(children: [
                  RadioListTile<bool>(
                    value: false,
                    title: Text(tr('Nur erinnern')),
                    subtitle: Text(tr('„Bist du angekommen?“ – du tippst selbst auf Beenden.')),
                  ),
                  RadioListTile<bool>(
                    value: true,
                    title: Text(tr('Automatisch beenden')),
                    subtitle: Text(tr('Die Meldung wird beendet und dein Netzwerk informiert.')),
                  ),
                ]),
              ),
            ]),
          ),
          SectionTitle(tr('Deine Orte')),
          if (SafeZones.zones.value.isEmpty)
            EmptyState(emoji: '🏡', title: tr('Noch keine sicheren Orte'), text: tr('Füge z. B. dein Zuhause hinzu, wenn du gerade dort bist.')),
          for (final z in SafeZones.zones.value)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SoftCard(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: ListTile(
                  leading: const Text('🏡', style: TextStyle(fontSize: 26)),
                  title: Text(z.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(tr('Umkreis {r} m', {'r': z.radius})),
                  trailing: IconButton(
                    tooltip: tr('Entfernen'),
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () => SafeZones.remove(z),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
