// Firebase-Konfiguration.
//
// Diese Werte sind NICHT geheim (sie stehen in jeder Firebase-App öffentlich
// drin). Sie kommen aus der Firebase-Konsole:
//   Projekteinstellungen > Allgemein > "Meine Apps".
// Solange hier nichts eingetragen ist, zeigt die App einen Hinweis-Bildschirm.

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

const String kProjectId = '';
const String kApiKey = '';
const String kMessagingSenderId = '';
const String kAndroidAppId = ''; // 1:...:android:...
const String kWebAppId = ''; // 1:...:web:...
const String kWebApiKey = ''; // meist identisch mit kApiKey, falls leer wird kApiKey genommen

/// Web-Push-Schlüssel (Projekteinstellungen > Cloud Messaging >
/// Web-Push-Zertifikate > Schlüsselpaar).
const String kVapidKey = '';

/// Firebase-Region der Cloud Functions (muss zur Firestore-Region passen).
const String kRegion = 'europe-west3';

bool get firebaseConfigured =>
    kProjectId.isNotEmpty &&
    kApiKey.isNotEmpty &&
    (kIsWeb ? kWebAppId.isNotEmpty : kAndroidAppId.isNotEmpty);

FirebaseOptions get firebaseOptions => FirebaseOptions(
      apiKey: kIsWeb && kWebApiKey.isNotEmpty ? kWebApiKey : kApiKey,
      appId: kIsWeb ? kWebAppId : kAndroidAppId,
      messagingSenderId: kMessagingSenderId,
      projectId: kProjectId,
      authDomain: '$kProjectId.firebaseapp.com',
      storageBucket: '$kProjectId.firebasestorage.app',
    );
