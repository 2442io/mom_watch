import 'package:flutter/material.dart';

import '../services/i18n.dart';
import 'palette.dart';

/// Standort teilen: live, alle 5/15/30 Min. oder gar nicht.
const locModes = <int>[0, 5, 15, 30, -1];

String locModeLabel(int m) => m < 0 ? tr('Aus') : (m == 0 ? tr('Live') : tr('alle {n} Min.', {'n': m}));

String locModeHint(int m) => m < 0
    ? tr('Dein Netzwerk sieht keinen Standort (auch nicht beim Alarm, außer beim Notruf).')
    : m == 0
        ? tr('Zu Fuß etwa jede Minute, schneller unterwegs öfter. Am genauesten, braucht am meisten Akku.')
        : tr('Spart Akku. Dein Netzwerk sieht, wo du vor höchstens {n} Minuten warst.', {'n': m});

/// Auswahl als wischbare Zeile mit Erklärung darunter.
class LocModePicker extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;
  const LocModePicker({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final m in locModes)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  avatar: Icon(m < 0 ? Icons.location_off_rounded : (m == 0 ? Icons.my_location_rounded : Icons.timer_outlined), size: 18),
                  label: Text(locModeLabel(m)),
                  selected: value == m,
                  onSelected: (_) => onChanged(m),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 6),
        Text(locModeHint(value), style: TextStyle(color: Pal.of(context).muted, fontSize: 13.5)),
      ]);
}

/// Unten aufgehendes Blatt zum Ändern während der Tour. Gibt den neuen Modus zurück oder null.
Future<int?> pickLocMode(BuildContext context, int current) {
  var v = current;
  return showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    builder: (s) => StatefulBuilder(
      builder: (s, set) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Standort teilen'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            LocModePicker(value: v, onChanged: (m) => set(() => v = m)),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => Navigator.pop(s, v), child: Text(tr('Übernehmen'))),
          ]),
        ),
      ),
    ),
  );
}
