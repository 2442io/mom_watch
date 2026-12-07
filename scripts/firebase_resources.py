"""Schreibt die (öffentlichen) Firebase-Werte als Android-Ressourcen, damit Push
auch funktioniert, wenn die App geschlossen ist. Werte kommen aus GitHub-Variablen."""
import os
import sys
from pathlib import Path
from xml.sax.saxutils import escape

keys = {
    "google_app_id": os.environ.get("FIREBASE_APP_ID", ""),
    "google_api_key": os.environ.get("FIREBASE_API_KEY", ""),
    "gcm_defaultSenderId": os.environ.get("FIREBASE_SENDER_ID", ""),
    "project_id": os.environ.get("FIREBASE_PROJECT_ID", ""),
}
if not all(keys.values()):
    print("Firebase-Variablen nicht (vollständig) gesetzt: App wird ohne Push gebaut.")
    sys.exit(0)
keys["google_storage_bucket"] = keys["project_id"] + ".firebasestorage.app"
out = Path("android/app/src/main/res/values/firebase.xml")
out.parent.mkdir(parents=True, exist_ok=True)
out.write_text(
    '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
    + "".join(f'    <string name="{k}" translatable="false">{escape(v)}</string>\n' for k, v in keys.items())
    + "</resources>\n"
)
with open(os.environ.get("GITHUB_ENV", "/dev/null"), "a") as f:
    f.write("PUSH_DEFINE=--dart-define=FIREBASE=true\n")
print("Firebase-Ressourcen geschrieben, App mit Push.")
