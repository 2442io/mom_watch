import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../screens/palette.dart';
import '../screens/ui.dart';
import 'api.dart';
import 'i18n.dart';
import 'models.dart';
import 'notification_service.dart';
import 'updater.dart';

/// Aktiv auf ein neues Update hinweisen:
/// - im Vordergrund einmal pro Version ein Fenster („Jetzt installieren“ / „Später“), nach „Später“ erst in 3 Tagen wieder,
/// - im Hintergrund eine Meldung in der Statusleiste (einmal pro Version),
/// - dazu Banner auf der Übersicht (auch bei Mama) und ein Punkt am Reiter „Einstellungen“.
const String tapUpdate = 'update';
const int updateNotificationId = 7300001;
const Duration remindAgainAfter = Duration(days: 3);

/// Soll das Fenster jetzt (wieder) kommen? Reine Logik, damit sie testbar ist.
bool shouldPromptUpdate({required int build, required int? askedBuild, required DateTime? askedAt, required DateTime now}) {
  if (askedBuild == null || askedBuild < build) return true;
  if (askedAt == null) return true;
  return now.difference(askedAt) >= remindAgainAfter;
}

bool _open = false;

/// Im Vordergrund: Fenster zeigen, wenn eine neue Version bereitliegt und wir nicht gerade erst gefragt haben.
Future<void> maybePromptUpdate(GlobalKey<NavigatorState> nav, AppState? s) async {
  final u = s?.update;
  if (_open || !updateAvailable(u) || nav.currentContext == null) return;
  final p = await SharedPreferences.getInstance();
  final at = p.getInt('update_asked_at');
  if (!shouldPromptUpdate(
      build: u!.build,
      askedBuild: p.getInt('update_asked_build'),
      askedAt: at == null ? null : DateTime.fromMillisecondsSinceEpoch(at),
      now: DateTime.now())) {
    return;
  }
  await p.setInt('update_asked_build', u.build);
  await p.setInt('update_asked_at', DateTime.now().millisecondsSinceEpoch);
  await cancelLocal(updateNotificationId);
  final ctx = nav.currentContext;
  if (ctx == null || !ctx.mounted) return;
  _open = true;
  try {
    final go = await showModalBottomSheet<bool>(
      context: ctx,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => UpdateSheet(update: u),
    );
    if (go == true && nav.currentContext != null && nav.currentContext!.mounted) {
      await installUpdate(nav.currentContext!, u);
    }
  } finally {
    _open = false;
  }
}

/// Meldung angetippt: gleich installieren, wenn der Stand bekannt ist, sonst zu den Einstellungen.
Future<void> openUpdateFromTap(GlobalKey<NavigatorState> nav) async {
  var s = appState.value;
  try {
    s = await Api.instance.state();
  } catch (_) {}
  final u = s?.update;
  final ctx = nav.currentContext;
  if (ctx == null || !ctx.mounted) return;
  if (updateAvailable(u)) {
    await installUpdate(ctx, u!);
  } else {
    homeTab.value = 4;
  }
}

/// Im Hintergrund (WorkManager, etwa alle 15 Min): höchstens alle 6 Stunden nachsehen, einmal pro Version melden.
Future<void> notifyUpdateInBackground() async {
  if (kBuild <= 0 || !Api.instance.paired || Api.instance.role == 'mama') return;
  final p = await SharedPreferences.getInstance();
  final now = DateTime.now().millisecondsSinceEpoch;
  if (now - (p.getInt('update_bg_at') ?? 0) < const Duration(hours: 6).inMilliseconds) return;
  await p.setInt('update_bg_at', now);
  final AppState s;
  try {
    s = await Api.instance.state();
  } catch (_) {
    return;
  }
  final u = s.update;
  if (!updateAvailable(u) || (p.getInt('update_notified') ?? 0) >= u!.build) return;
  await p.setInt('update_notified', u.build);
  await showLocal(
    id: updateNotificationId,
    title: tr('Neue Version von Mom Watch'),
    body: tr('{v} ist bereit. Tippen zum Installieren.', {'v': versionLabel(u.release, u.build)}),
    alarm: false,
    payload: tapUpdate,
  );
}

/// Das Fenster selbst: was neu ist und ein großer Knopf.
class UpdateSheet extends StatelessWidget {
  final AppUpdate update;
  const UpdateSheet({super.key, required this.update});

  @override
  Widget build(BuildContext context) {
    final p = Pal.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(
            child: Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(shape: BoxShape.circle, color: p.brand.withValues(alpha: .12)),
              child: Icon(Icons.system_update_rounded, size: 40, color: p.brand),
            ),
          ),
          const SizedBox(height: 16),
          Text(tr('Neue Version verfügbar'),
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(tr('{v} · du hast {mine}', {'v': versionLabel(update.release, update.build), 'mine': appVersionLabel}),
              textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
          const SizedBox(height: 12),
          Text(tr('Updates bringen Verbesserungen und Fehlerbehebungen. Deine Daten bleiben erhalten.'),
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
          const SizedBox(height: 20),
          BrandButton(label: tr('Jetzt installieren'), icon: Icons.download_rounded, height: 56, onPressed: () => Navigator.pop(context, true)),
          const SizedBox(height: 6),
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Später'))),
        ]),
      ),
    );
  }
}
