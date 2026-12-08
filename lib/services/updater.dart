import 'package:flutter/material.dart';
import 'package:ota_update/ota_update.dart';
import 'package:url_launcher/url_launcher.dart';

import 'models.dart';
import 'i18n.dart';

/// Build-Nummer dieser App (setzt GitHub Actions beim Bauen).
const int kBuild = int.fromEnvironment('BUILD');

/// Versionsnummer dieser App (aus der Datei VERSION im Repo).
const String kVersion = String.fromEnvironment('VERSION', defaultValue: '0.0.0');

/// So steht die Version überall: „0.5.0 (v21)“ – v21 ist auch der Name in der Weiche.
String versionLabel(String release, int build) =>
    build > 0 ? '${release.isEmpty ? '?' : release} (v$build)' : tr('Entwicklungs-Build');

String get appVersionLabel => versionLabel(kVersion, kBuild);

/// Gibt es am Server eine neuere App?
bool updateAvailable(AppUpdate? u) => u != null && kBuild > 0 && u.build > kBuild;

/// Lädt die neue APK vom eigenen Server und startet die Installation.
/// Android fragt beim ersten Mal, ob Mom Watch Apps installieren darf.
Future<void> installUpdate(BuildContext context, AppUpdate u) async {
  final progress = ValueNotifier<String>(tr('Wird geladen …'));
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (d) => AlertDialog(
      title: Text(tr('Update auf {v}', {'v': versionLabel(u.release, u.build)})),
      content: ValueListenableBuilder<String>(
        valueListenable: progress,
        builder: (_, v, __) => Column(mainAxisSize: MainAxisSize.min, children: [
          const LinearProgressIndicator(),
          const SizedBox(height: 12),
          Text(v),
        ]),
      ),
      actions: [
        // Klappt der Download in der App nicht (schlechtes Netz), lädt der Browser die Datei und setzt ihn fort
        TextButton(
          onPressed: () => launchUrl(Uri.parse(u.url), mode: LaunchMode.externalApplication),
          child: Text(tr('Im Browser laden')),
        ),
        TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('Schließen'))),
      ],
    ),
  );
  // Bricht der Download ab (schlechtes Netz, Server trennt), bis zu 3-mal selbst neu versuchen
  var attempt = 1;
  const attempts = 3;
  void run() {
    try {
      OtaUpdate()
          .execute(u.url, destinationFilename: 'mom-watch.apk', sha256checksum: u.sha256)
          .listen((e) {
        switch (e.status) {
          case OtaStatus.DOWNLOADING:
            progress.value = attempt > 1
                ? tr('Neuer Versuch {n} von {m} … {p} %', {'n': attempt, 'm': attempts, 'p': e.value ?? 0})
                : tr('Wird geladen … {p} %', {'p': e.value ?? 0});
          case OtaStatus.INSTALLING:
          case OtaStatus.INSTALLATION_DONE:
            progress.value = tr('Bitte jetzt „Aktualisieren“ bzw. „Installieren“ tippen.');
          case OtaStatus.PERMISSION_NOT_GRANTED_ERROR:
            progress.value = tr('Bitte erlauben: Einstellungen › Apps › Mom Watch › „Unbekannte Apps installieren“. Dann noch einmal versuchen.');
          case OtaStatus.CHECKSUM_ERROR:
            progress.value = tr('Die Datei war beschädigt. Bitte noch einmal versuchen.');
          default:
            if (attempt < attempts) {
              attempt++;
              progress.value = tr('Verbindung unterbrochen, neuer Versuch {n} von {m} …', {'n': attempt, 'm': attempts});
              Future.delayed(Duration(seconds: 2 * attempt), run);
            } else {
              progress.value = tr('Hat nicht geklappt ({e}). Tipp: „Im Browser laden“ setzt abgebrochene Downloads fort.', {'e': e.value ?? e.status.name});
            }
        }
      }, onError: (Object err) => progress.value = tr('Hat nicht geklappt: {e}', {'e': err}));
    } catch (err) {
      progress.value = tr('Hat nicht geklappt: {e}', {'e': err});
    }
  }

  run();
}

/// Hinweis oben in der App, wenn eine neue Version bereitliegt.
class UpdateBanner extends StatelessWidget {
  final AppUpdate? update;
  const UpdateBanner({super.key, required this.update});

  @override
  Widget build(BuildContext context) {
    final u = update;
    if (!updateAvailable(u)) return const SizedBox.shrink();
    return Card(
      color: Theme.of(context).colorScheme.primaryContainer,
      child: ListTile(
        leading: const Icon(Icons.system_update_rounded, size: 32),
        title: Text(tr('Neue Version verfügbar')),
        subtitle: Text(tr('{v} · du hast {mine}', {'v': versionLabel(u!.release, u.build), 'mine': appVersionLabel})),
        trailing: FilledButton(onPressed: () => installUpdate(context, u), child: Text(tr('Installieren'))),
      ),
    );
  }
}
