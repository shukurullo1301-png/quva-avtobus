#!/usr/bin/env bash
# GitHub Actions'da APK yig'ish va yangi versiyani e'lon qilish.
# Kerakli yashirin sozlamalar (Settings > Secrets and variables > Actions):
#   RELEASE_TOKEN  - ochiq yangilanish repozitoriyiga yozish va shu repozitoriy
#                    yashirin sozlamalarini yozish huquqi bor token (bir marta).
#   RELEASE_KEYSTORE, RELEASE_KEYSTORE_PASS - imzo kaliti. Bo'lmasa, birinchi
#                    yig'ishda o'zi yaratiladi va RELEASE_TOKEN orqali saqlanadi.
#   GOOGLE_SERVICES_JSON - ixtiyoriy; ildizdagi google-services.json ham bo'ladi.
set -euo pipefail

UPDATE_REPO="shukurullo1301-png/quva-avtobus-yangilanish"
BUILD_NUMBER="${GITHUB_RUN_NUMBER:-1}"
VERSION_NAME="1.0.${BUILD_NUMBER}"

# 1) Firebase sozlamasi
if [ -f google-services.json ]; then cp google-services.json android/app/google-services.json; fi
if [ ! -f android/app/google-services.json ] && [ -n "${GOOGLE_SERVICES_JSON:-}" ]; then
  printf '%s' "$GOOGLE_SERVICES_JSON" > android/app/google-services.json
fi
LIVE=0
if [ -f android/app/google-services.json ]; then LIVE=1; echo "Firebase sozlamasi topildi: jonli rejim"; else echo "Firebase sozlamasi yo'q: namoyish rejimi"; fi

# 2) Doimiy imzo kaliti
KS="$RUNNER_TEMP/release.jks"
if [ -z "${RELEASE_KEYSTORE:-}" ] && [ -n "${RELEASE_TOKEN:-}" ]; then
  echo "Imzo kaliti yo'q: yangisini yaratib, yashirin sozlamaga saqlayman"
  PASS="$(openssl rand -hex 24)"
  echo "::add-mask::$PASS"
  keytool -genkeypair -v -keystore "$KS" -storetype PKCS12 -alias quva -keyalg RSA -keysize 4096 \
    -validity 10000 -storepass "$PASS" -keypass "$PASS" -dname "CN=Quva avtobus, O=Quva avtobus, C=UZ" >/dev/null 2>&1
  GH_TOKEN="$RELEASE_TOKEN" gh secret set RELEASE_KEYSTORE_PASS -R "$GITHUB_REPOSITORY" --body "$PASS"
  base64 -w0 "$KS" | GH_TOKEN="$RELEASE_TOKEN" gh secret set RELEASE_KEYSTORE -R "$GITHUB_REPOSITORY"
  RELEASE_KEYSTORE_PASS="$PASS"
elif [ -n "${RELEASE_KEYSTORE:-}" ]; then
  printf '%s' "$RELEASE_KEYSTORE" | base64 -d > "$KS"
fi
SIGNED=0
if [ -f "$KS" ] && [ -n "${RELEASE_KEYSTORE_PASS:-}" ]; then
  cat > android/key.properties <<PROPS
storeFile=$KS
storePassword=$RELEASE_KEYSTORE_PASS
keyAlias=quva
keyPassword=$RELEASE_KEYSTORE_PASS
PROPS
  SIGNED=1
  echo "Doimiy kalit bilan imzolanadi"
else
  echo "Doimiy kalit yo'q: sinov kaliti bilan imzolanadi, e'lon qilinmaydi"
fi

# 3) Tekshiruv va yig'ish
flutter pub get
flutter test
python3 tools/test_route_from_export.py
flutter build apk --release --build-number="$BUILD_NUMBER" --build-name="$VERSION_NAME"
APK=build/app/outputs/flutter-apk/app-release.apk
rm -f android/key.properties

# 4) E'lon qilish: faqat jonli rejim, doimiy kalit va token bo'lsa
if [ "$LIVE" = 1 ] && [ "$SIGNED" = 1 ] && [ -n "${RELEASE_TOKEN:-}" ]; then
  TAG="v$VERSION_NAME"
  OUT="$RUNNER_TEMP/release"; mkdir -p "$OUT"
  cp "$APK" "$OUT/quva-avtobus.apk"
  SHA="$(sha256sum "$OUT/quva-avtobus.apk" | cut -d' ' -f1)"
  MSG="$(git log -1 --pretty=%s | head -c 200)"
  python3 - "$OUT/version.json" "$BUILD_NUMBER" "$VERSION_NAME" \
    "https://github.com/$UPDATE_REPO/releases/download/$TAG/quva-avtobus.apk" "$SHA" "$MSG" <<'PY'
import json, sys
path, code, name, url, sha, notes = sys.argv[1:]
json.dump({"versionCode": int(code), "versionName": name, "apkUrl": url,
           "sha256": sha, "notes": notes}, open(path, "w"), ensure_ascii=False)
PY
  GH_TOKEN="$RELEASE_TOKEN" gh release create "$TAG" "$OUT/quva-avtobus.apk" "$OUT/version.json" \
    -R "$UPDATE_REPO" --title "Quva avtobus $VERSION_NAME" --notes "$MSG" --latest
  echo "E'lon qilindi: $TAG"
else
  echo "E'lon qilinmadi (jonli=$LIVE, imzo=$SIGNED, token=$([ -n "${RELEASE_TOKEN:-}" ] && echo bor || echo yo\'q))"
fi
