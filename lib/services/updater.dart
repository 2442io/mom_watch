import 'package:flutter/material.dart';
import 'package:ota_update/ota_update.dart';

import 'models.dart';

/// Build-Nummer dieser App (setzt GitHub Actions beim Bauen).
const int kBuild = int.fromEnvironment('BUILD');

/// Versionsnummer dieser App (aus der Datei VERSION im Repo).
const String kVersion = String.fromEnvironment('VERSION', defaultValue: '0.0.0');

/// So steht die Version überall: „0.5.0 (v21)“ – v21 ist auch der Name in der Weiche.
String versionLabel(String release, int build) =>
    build > 0 ? '${release.isEmpty ? '?' : release} (v$build)' : 'Entwicklungs-Build';

String get appVersionLabel => versionLabel(kVersion, kBuild);

/// Gibt es am Server eine neuere App?
bool updateAvailable(AppUpdate? u) => u != null && kBuild > 0 && u.build > kBuild;

/// Lädt die neue APK vom eigenen Server und startet die Installation.
/// Android fragt beim ersten Mal, ob Mom Watch Apps installieren darf.
Future<void> installUpdate(BuildContext context, AppUpdate u) async {
  final progress = ValueNotifier<String>('Wird geladen …');
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (d) => AlertDialog(
      title: Text('Update auf ${versionLabel(u.release, u.build)}'),
      content: ValueListenableBuilder<String>(
        valueListenable: progress,
        builder: (_, v, __) => Column(mainAxisSize: MainAxisSize.min, children: [
          const LinearProgressIndicator(),
          const SizedBox(height: 12),
          Text(v),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Schließen'))],
    ),
  );
  try {
    OtaUpdate()
        .execute(u.url, destinationFilename: 'mom-watch.apk', sha256checksum: u.sha256)
        .listen((e) {
      switch (e.status) {
        case OtaStatus.DOWNLOADING:
          progress.value = 'Wird geladen … ${e.value ?? 0} %';
        case OtaStatus.INSTALLING:
        case OtaStatus.INSTALLATION_DONE:
          progress.value = 'Bitte jetzt „Aktualisieren“ bzw. „Installieren“ tippen.';
        case OtaStatus.PERMISSION_NOT_GRANTED_ERROR:
          progress.value = 'Bitte erlauben: Einstellungen › Apps › Mom Watch › '
              '„Unbekannte Apps installieren“. Dann noch einmal versuchen.';
        case OtaStatus.CHECKSUM_ERROR:
          progress.value = 'Die Datei war beschädigt. Bitte noch einmal versuchen.';
        default:
          progress.value = 'Hat nicht geklappt (${e.value ?? e.status.name}). Bitte später noch einmal.';
      }
    }, onError: (Object err) => progress.value = 'Hat nicht geklappt: $err');
  } catch (err) {
    progress.value = 'Hat nicht geklappt: $err';
  }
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
        title: const Text('Neue Version verfügbar'),
        subtitle: Text('${versionLabel(u!.release, u.build)} · du hast $appVersionLabel'),
        trailing: FilledButton(onPressed: () => installUpdate(context, u), child: const Text('Installieren')),
      ),
    );
  }
}
