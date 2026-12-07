"""Ergänzt die von `flutter create` erzeugte android/app/build.gradle.kts.

Läuft in GitHub Actions nach `flutter create`, damit die Gradle-Dateien
immer zur verwendeten Flutter-Version passen.
"""
import re
import sys
from pathlib import Path

path = Path(sys.argv[1] if len(sys.argv) > 1 else "android/app/build.gradle.kts")
src = path.read_text()
orig = src

if "isCoreLibraryDesugaringEnabled" not in src:
    src, n = re.subn(r"compileOptions\s*\{", "compileOptions {\n        isCoreLibraryDesugaringEnabled = true", src, count=1)
    if n != 1:
        sys.exit("compileOptions-Block nicht gefunden")

if "desugar_jdk_libs" not in src:
    src += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'

# flutter_local_notifications 23 braucht compileSdk 37
src = re.sub(r"compileSdk\s*=\s*flutter\.compileSdkVersion", "compileSdk = maxOf(flutter.compileSdkVersion, 37)", src)

# Fester Signatur-Schlüssel, damit Updates über die alte App installiert werden können
if 'create("release")' not in src:
    signing = '''
    signingConfigs {
        create("release") {
            storeFile = file("mom-watch-release.jks")
            storePassword = System.getenv("KEYSTORE_PASSWORD") ?: "momwatch-family"
            keyAlias = "momwatch"
            keyPassword = System.getenv("KEYSTORE_PASSWORD") ?: "momwatch-family"
        }
    }

    buildTypes {'''
    src, n = re.subn(r"\n\s*buildTypes\s*\{", signing, src, count=1)
    if n != 1:
        sys.exit("buildTypes-Block nicht gefunden")
    src = src.replace('signingConfigs.getByName("debug")', 'signingConfigs.getByName("release")')

if src != orig:
    path.write_text(src)
print(src)
