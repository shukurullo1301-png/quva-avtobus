#!/usr/bin/env bash
# GitHub Actions'da APK yig'ish va yangi versiyani shu repozitoriy relizlariga
# e'lon qilish. Qo'shimcha token kerak emas: o'rnatilgan GITHUB_TOKEN ishlatiladi.
#
# Doimiy imzo kaliti: android/app/release.p12 (parol bilan shifrlangan).
#   Parol yashirin sozlamada: Settings > Secrets and variables > Actions >
#   RELEASE_KEYSTORE_PASS. Parol bo'lsa-yu, kalit fayli bo'lmasa, birinchi
#   yig'ishda kalit o'zi yaratiladi va repozitoriyga yoziladi.
#   Parol bo'lmasa, APK sinov kaliti bilan imzolanadi va e'lon qilinmaydi.
# Firebase: ildizdagi google-services.json yoki GOOGLE_SERVICES_JSON sozlamasi
#   (butun fayl matni yoki faqat Android API kaliti).
set -euo pipefail

BUILD_NUMBER="${GITHUB_RUN_NUMBER:-1}"
VERSION_NAME="1.0.${BUILD_NUMBER}"
KS=android/app/release.p12

# 1) Firebase sozlamasi
if [ -f google-services.json ]; then cp google-services.json android/app/google-services.json; fi
if [ ! -f android/app/google-services.json ] && [ -n "${GOOGLE_SERVICES_JSON:-}" ]; then
  GS_VAL="$(printf '%s' "$GOOGLE_SERVICES_JSON" | tr -d '[:space:]"'"'"'')"
  case "$GS_VAL" in
    "{"*)
      printf '%s' "$GOOGLE_SERVICES_JSON" > android/app/google-services.json ;;
    *)
      # Faqat Android API kaliti berilgan: qolgan ochiq qiymatlardan faylni yig'amiz.
      echo "Firebase API kaliti berilgan: google-services.json shu kalitdan yig'iladi"
      GS_KEY="$GS_VAL" python3 - <<'PY'
import json, os
cfg = {
  "project_info": {
    "project_number": "458443398605",
    "firebase_url": "https://quva-avtobus-default-rtdb.europe-west1.firebasedatabase.app",
    "project_id": "quva-avtobus",
    "storage_bucket": "quva-avtobus.firebasestorage.app",
  },
  "client": [{
    "client_info": {
      "mobilesdk_app_id": "1:458443398605:android:1cb9527ec889d4605c3884",
      "android_client_info": {"package_name": "uz.quvabus.quva_avtobus"},
    },
    "oauth_client": [],
    "api_key": [{"current_key": os.environ["GS_KEY"]}],
    "services": {"appinvite_service": {"other_platform_oauth_client": []}},
  }],
  "configuration_version": "1",
}
with open("android/app/google-services.json", "w") as f:
    json.dump(cfg, f, indent=2)
PY
      ;;
  esac
fi
# Kalitni tekshirish (kalitning o'zi jurnalga yozilmaydi)
if [ -f android/app/google-services.json ]; then
  python3 - <<'PY' || true
import json, re, urllib.request, urllib.error
cfg = json.load(open("android/app/google-services.json"))
cl = cfg["client"][0]
key = cl["api_key"][0]["current_key"]
print("Kalit shakli:", "to'g'ri" if re.fullmatch(r"AIza[0-9A-Za-z_-]{35}", key) else f"NOTO'G'RI (uzunligi {len(key)})")
print("Ilova:", cl["client_info"]["mobilesdk_app_id"], cl["client_info"]["android_client_info"]["package_name"])
try:
    r = urllib.request.urlopen(f"https://identitytoolkit.googleapis.com/v1/projects?key={key}", timeout=20)
    print("Identity Toolkit javobi:", r.status)
except urllib.error.HTTPError as e:
    try: msg = json.load(e)["error"]["message"]
    except Exception: msg = ""
    print("Identity Toolkit xatosi:", e.code, msg.replace(key, "***"))
except Exception as e:
    print("Identity Toolkit tekshirilmadi:", type(e).__name__)
PY
fi
LIVE=0
if [ -f android/app/google-services.json ]; then LIVE=1; echo "Firebase sozlamasi topildi: jonli rejim"; else echo "Firebase sozlamasi yo'q: namoyish rejimi"; fi

# 2) Doimiy imzo kaliti
SIGNED=0
if [ -n "${RELEASE_KEYSTORE_PASS:-}" ]; then
  if [ ${#RELEASE_KEYSTORE_PASS} -lt 16 ]; then
    echo "RELEASE_KEYSTORE_PASS juda qisqa: ${#RELEASE_KEYSTORE_PASS} belgi, kamida 16 kerak. Imzo o'tkazib yuborildi"
  else
    if [ ! -f "$KS" ]; then
      echo "Imzo kaliti yo'q: yangisini yaratib, repozitoriyga yozaman"
      keytool -genkeypair -keystore "$KS" -storetype PKCS12 -alias quva -keyalg RSA -keysize 4096 \
        -validity 10000 -storepass "$RELEASE_KEYSTORE_PASS" -keypass "$RELEASE_KEYSTORE_PASS" \
        -dname "CN=Quva avtobus, O=Quva avtobus, C=UZ" >/dev/null 2>&1
      git add -f "$KS"
      git -c user.name="github-actions[bot]" -c user.email="41898282+github-actions[bot]@users.noreply.github.com" \
        commit -q -m "Doimiy imzo kaliti (parol bilan shifrlangan)"
      git push
    fi
    cat > android/key.properties <<PROPS
storeFile=release.p12
storePassword=$RELEASE_KEYSTORE_PASS
keyAlias=quva
keyPassword=$RELEASE_KEYSTORE_PASS
PROPS
    SIGNED=1
    echo "Doimiy kalit bilan imzolanadi"
  fi
else
  echo "RELEASE_KEYSTORE_PASS yo'q: sinov kaliti bilan imzolanadi, e'lon qilinmaydi"
fi

# 3) Tekshiruv va yig'ish
flutter pub get
flutter test
python3 tools/test_route_from_export.py
flutter build apk --release --build-number="$BUILD_NUMBER" --build-name="$VERSION_NAME"
APK=build/app/outputs/flutter-apk/app-release.apk
rm -f android/key.properties

# 4) E'lon qilish: faqat jonli rejim va doimiy kalit bo'lsa
if [ "$LIVE" = 1 ] && [ "$SIGNED" = 1 ] && [ -n "${GH_TOKEN:-}" ]; then
  TAG="v$VERSION_NAME"
  OUT="$RUNNER_TEMP/release"; mkdir -p "$OUT"
  cp "$APK" "$OUT/quva-avtobus.apk"
  SHA="$(sha256sum "$OUT/quva-avtobus.apk" | cut -d' ' -f1)"
  MSG="$(git log -1 --pretty=%s | head -c 200)"
  python3 - "$OUT/version.json" "$BUILD_NUMBER" "$VERSION_NAME" \
    "https://github.com/$GITHUB_REPOSITORY/releases/download/$TAG/quva-avtobus.apk" "$SHA" "$MSG" <<'PY'
import json, sys
path, code, name, url, sha, notes = sys.argv[1:]
json.dump({"versionCode": int(code), "versionName": name, "apkUrl": url,
           "sha256": sha, "notes": notes}, open(path, "w"), ensure_ascii=False)
PY
  gh release create "$TAG" "$OUT/quva-avtobus.apk" "$OUT/version.json" \
    -R "$GITHUB_REPOSITORY" --title "Quva avtobus $VERSION_NAME" --notes "$MSG" --latest
  echo "E'lon qilindi: $TAG"
else
  echo "E'lon qilinmadi (jonli=$LIVE, imzo=$SIGNED)"
fi
