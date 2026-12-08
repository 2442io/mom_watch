#!/usr/bin/env bash
# Ende-zu-Ende: Browser (e2e.js), PHP-Referenz und – falls vorhanden – App (Dart) öffnen gegenseitig ihre Umschläge.
set -euo pipefail
cd "$(dirname "$0")"
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
fail=0; t() { if eval "$2"; then echo "  ✓ $1"; else echo "  ✗ $1"; fail=1; fi; }
php -r 'require "E2eRef.php"; $k = E2eRef::keypair(); file_put_contents($argv[1]."/php.sk", base64_encode($k["sk"])); file_put_contents($argv[1]."/php.pub", base64_encode($k["pk"]));' "$D"
node e2e_interop.js "$D" > "$D/run1.txt"
t "Browser → PHP" '[[ "$(php -r '\''require "E2eRef.php"; $d=$argv[1]; $sk=base64_decode(file_get_contents("$d/php.sk")); echo E2eRef::open(file_get_contents("$d/from-js.json"), ["sk"=>$sk,"pk"=>sodium_crypto_scalarmult_base($sk)]);'\'' "$D")" == "Grüße aus dem Browser 🥾" ]]'
t "Browser: Datei ver- und entschlüsseln" 'grep -q "Datei rund: DATEI" "$D/run1.txt"'
cp "$D/js.pub" "$D/js.pub.prev"; cp "$D/js.jwk" "$D/js.jwk.prev"
php -r 'require "E2eRef.php"; $d=$argv[1]; file_put_contents("$d/from-php.json", E2eRef::seal("Hallo vom Server-Test", [base64_decode(file_get_contents("$d/js.pub.prev"))]));' "$D"
node e2e_interop.js "$D" > "$D/run2.txt"
t "PHP → Browser" 'grep -q "JS öffnet PHP: Hallo vom Server-Test" "$D/run2.txt"'
# App (Dart): Umschlag aus dem Flutter-Test (build/e2e_from_dart.json) mit dem dort festen Testschlüssel
DART=../../build/e2e_from_dart.json
if [[ -f $DART ]]; then
  t "App → PHP" '[[ "$(php -r '\''require "E2eRef.php"; $j=json_decode(file_get_contents($argv[1]),true); $sk=base64_decode($j["php_sk"]); echo E2eRef::open($j["env"], ["sk"=>$sk,"pk"=>sodium_crypto_scalarmult_base($sk)]);'\'' "$DART")" == "Grüße aus der App" ]]'
else
  echo "  – App → PHP übersprungen (erst flutter test test/e2e_test.dart laufen lassen)"
fi
exit $fail
