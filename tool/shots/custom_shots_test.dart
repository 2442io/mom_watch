// Bilder für 0.21.0: eigene Aktivität und Dauer frei wählen.
// flutter test tool/shots/custom_shots_test.dart → build/shots/custom-*.png
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mom_watch/screens/trip_new_screen.dart';
import 'package:mom_watch/services/api.dart';
import 'package:mom_watch/services/models.dart';
import 'shots_test.dart' as base;

void main() {
  base.main();
  testWidgets('custom', (t) async {
    t.view.physicalSize = const Size(412 * 2.5, 892 * 2.5);
    t.view.devicePixelRatio = 2.5;
    Api.instance.last = AppState.fromJson({
      'me': {'id': 'c', 'name': 'Christoph', 'role': 'kind'},
      'my_activities': [
        {'label': 'Auszeit', 'emoji': '🧘'},
        {'label': 'Schlafen', 'emoji': '😴'},
      ],
    });
    final nets = [Network('n1', 'Familie', 'founder', 5)];
    await base.shot(t, 'custom-1-was', TripNewScreen(networks: nets));
    await base.shot(t, 'custom-2-eigenes', Builder(builder: (c) {
      WidgetsBinding.instance.addPostFrameCallback((_) => showModalBottomSheet(
            context: c,
            isScrollControlled: true,
            showDragHandle: true,
            builder: (_) => const OwnActivitySheetForShots(),
          ));
      return TripNewScreen(networks: nets);
    }));
    await base.shot(t, 'custom-3-dauer', Builder(builder: (c) {
      WidgetsBinding.instance.addPostFrameCallback((_) => pickDuration(c, const Duration(hours: 4, minutes: 30)));
      return TripNewScreen(networks: nets);
    }));
  });
}
