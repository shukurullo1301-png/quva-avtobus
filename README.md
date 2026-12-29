# Quva avtobus: Quva–Farg'ona avtobuslarini kuzatish ilovasi

Bitta Android ilova, ikki rejim:

- **Yo'lovchi rejimi** (ilova ochilganda shu chiqadi): xaritada yo'nalish, bekatlar va hozir reysdagi avtobuslar. Bekatingizni tanlasangiz, har bir avtobus uchun "N daqiqada" deb chiqadi. Avtobusdan uzoq xabar kelmasa, "Oxirgi marta N daqiqa oldin ko'rindi" yoziladi va belgi yo'nalish bo'ylab taxminiy joyga suriladi.
- **Haydovchi rejimi** (yuqori o'ngdagi menyu > "Haydovchi rejimi"): haydovchi login bilan kiradi, avtobus raqami va yo'nalishni tanlaydi, "Reysdaman" tugmasini bosadi. Shundan keyin ekran o'chsa ham joylashuv har 15 soniyada yuboriladi, telefonning yuqori qismida "Reys faol" belgisi turadi. Internet yo'q joyda nuqtalar telefonda saqlanib, aloqa qaytganda yuboriladi.

Firebase ulanmagan bo'lsa, ilova **namoyish rejimida** ishlaydi: xaritada 3 ta soxta avtobus yuradi (biri "4 daqiqa oldin ko'rindi" holatida). Shu bilan ilovani serversiz ko'rib chiqish mumkin.

Yo'lovchiga faqat avtobus raqami, yo'nalishi va joylashuvi ko'rinadi. Haydovchining ismi yoki telefon raqami hech qayerda saqlanmaydi.

## Nimalar sinovdan o'tgan

`flutter test` bilan 25 ta test o'tadi (yo'l va bekatlarni eksportdan olish dasturi uchun alohida tekshiruv: `python3 tools/test_route_from_export.py`):

- ETA (taxminiy vaqt) hisobi: qolgan masofa / tezlik, to'xtab turgan avtobus, bekatdan o'tib ketgan avtobus, teskari yo'nalish, eskirgan nuqtani oldinga surish (ko'pi bilan 10 daqiqa), soat noto'g'ri bo'lgan telefon.
- Oflayn navbat: internet yo'qda saqlash, ilova qayta ochilganda saqlanib qolish, avval eng oxirgi nuqtani yuborish, 200 talik to'plamlar, yarim yo'lda uzilish, navbat chegarasi (2000 nuqta).
- Yo'lovchi ekrani namoyish rejimida avtobuslar va vaqtni ko'rsatishi.

Haqiqiy telefonda va haqiqiy Firebase bilan hali sinalmagan: buni sinov bosqichida tekshirasiz.

## 1. APK yig'ish

### A variant: o'z kompyuteringizda (Windows)

1. Flutter SDK'ni o'rnating: https://docs.flutter.dev/get-started/install/windows
2. Android Studio'ni o'rnating va uning ichidan Android SDK'ni yuklang (birinchi ochilishda o'zi taklif qiladi).
3. Buyruqlar oynasida (PowerShell) shu papkaga kirib:

```
flutter doctor
flutter pub get
flutter test
flutter build apk --release
```

4. Tayyor fayl: `build\app\outputs\flutter-apk\app-release.apk`. Uni Telegram orqali yuborsangiz bo'ladi. Telefonda "Noma'lum manbalardan o'rnatish"ga ruxsat berish kerak bo'ladi.

### B variant: GitHub orqali (kompyuterga hech narsa o'rnatmasdan)

1. Bu papkani GitHub'dagi yangi (yopiq) repozitoriyga yuklang.
2. Firebase ulamoqchi bo'lsangiz: repozitoriy > Settings > Secrets and variables > Actions > New secret. Nomi `GOOGLE_SERVICES_JSON`, qiymati google-services.json faylining butun matni.
3. Actions bo'limida "Build APK" ni tanlab, "Run workflow" ni bosing.
4. 10 daqiqacha o'tib, shu sahifadan `quva-avtobus-apk` faylini yuklab olasiz.

## 2. Firebase ulash (bepul)

Buni o'z Google hisobingiz bilan o'zingiz qilasiz. Rasmlarsiz qisqa qo'llanma `FIREBASE.md` faylida.

1. https://console.firebase.google.com ga kiring, "Loyiha yaratish" (Create project). Nomi, masalan, `quva-avtobus`. Google Analytics shart emas.
2. **Authentication** > Get started > Sign-in method > **Email/Password** ni yoqing.
3. **Realtime Database** > Create database. Joylashuv: `europe-west1` (bizga eng yaqini). "Locked mode" bilan boshlang.
4. Realtime Database > **Rules** bo'limiga shu papkadagi `database.rules.json` faylining matnini qo'yib, **Publish** bosing. Bu qoidalar shuni bildiradi:
   - avtobuslar joylashuvini hamma o'qiy oladi;
   - joylashuvni faqat siz ro'yxatga qo'shgan haydovchi va faqat o'z avtobusi uchun yoza oladi;
   - reys tarixini faqat o'sha haydovchining o'zi o'qiydi.
5. Loyiha sozlamalari (tishli g'ildirak) > General > **Android ilova qo'shish**. Package name: `uz.quvabus.quva_avtobus`. Qolganini o'tkazib yuboring.
6. **google-services.json** faylini yuklab oling va shu papkadagi `android/app/` ichiga qo'ying. Muhim: faylni 3-qadamdan (Realtime Database yaratilgandan) keyin yuklab oling, aks holda unda baza manzili bo'lmaydi.
7. APK'ni qayta yig'ing. Endi ilova haqiqiy serverga ulanadi va "Namoyish" belgisi yo'qoladi.

## 3. Haydovchi qo'shish

Har bir haydovchi uchun:

1. Firebase > Authentication > Users > **Add user**. Email (masalan, `haydovchi1@quva-avtobus.uz`, haqiqiy bo'lishi shart emas) va parol yozing.
2. Ro'yxatda shu foydalanuvchining **User UID** ustunidagi qiymatini nusxalang.
3. Realtime Database > Data. Ildiz yonidagi "+" belgisi bilan `drivers` nomli bo'lim qo'shing, ichiga kalit = nusxalangan UID, qiymat = `true`.
4. Haydovchiga email va parolni bering. U ilovada Haydovchi rejimiga kirib, bir marta login qiladi.

Haydovchini o'chirish uchun `drivers` dan uning UID'sini o'chirasiz: shu zahoti yoza olmay qoladi.

## 4. Bekatlar va yo'l

`assets/route.json` da hozircha faqat Quva va Farg'ona shahar markazlari bor (koordinatalar Vikipediyadan). Avtovokzallar va oraliq bekatlarning aniq joyi ochiq manbalarda topilmadi, shuning uchun ular birinchi sinov reysida yig'iladi:

- **Yo'lovchi:** bekat ro'yxatida "Mening joylashuvim (GPS)" bor. Shuni tanlasa, ilova uning turgan joyiga avtobus qachon kelishini hisoblaydi.
- **Haydovchi:** reys paytida bekatga yetganda "Shu yerda bekat bor" tugmasini bosadi (nomini yozsa ham bo'ladi).
- **Keyin:** Firebase'dan Export JSON qilib, `python3 tools/route_from_export.py eksport.json assets/route.json` buyrug'ini ishga tushirasiz (yoki faylni menga yuborasiz). Dastur eng to'liq reysdan yo'l chizig'ini, belgilardan bekatlar ro'yxatini tuzadi.

Qo'lda to'g'rilamoqchi bo'lsangiz: Google Maps'da nuqtani bosib turing, chiqqan `40.52361, 72.07172` raqamlarini `lat` va `lng` ga yozing.

## 5. Haydovchi telefonini sozlash

Birinchi "Reysdaman" bosilganda ilova joylashuv va bildirishnoma ruxsatini so'raydi: ikkalasiga ham ruxsat bering.

Xiaomi va Samsung telefonlari ekran o'chganda ilovani to'xtatib qo'yishi mumkin. Haydovchi ekranidagi batareya belgisini bossangiz, qadamlar va "Cheklovni o'chirish" tugmasi chiqadi:

- **Xiaomi / Redmi / POCO:** Sozlamalar > Ilovalar > Quva avtobus > "Avtoishga tushirish"ni yoqing, "Batareya tejash" > "Cheklovsiz".
- **Samsung:** Sozlamalar > Ilovalar > Quva avtobus > Batareya > "Cheklanmagan".

## 6. Fayllar tuzilishi

| Fayl | Nima qiladi |
| --- | --- |
| `lib/core/geo.dart` | Masofa, yo'nalish chizig'iga proyeksiya |
| `lib/core/eta.dart` | Taxminiy vaqt va eskirgan avtobusni surish |
| `lib/core/offline_queue.dart` | Internet yo'q paytdagi navbat |
| `lib/services/driver_service.dart` | GPS, "Reys faol" xizmati, yuborish |
| `lib/services/backend.dart` | Firebase va namoyish manbasi, haydovchi logini |
| `lib/ui/passenger_screen.dart` | Yo'lovchi xaritasi va ro'yxati |
| `lib/ui/driver_screen.dart` | Haydovchi kirishi va reys ekrani |
| `assets/route.json` | Bekatlar va yo'nalish |
| `tools/route_from_export.py` | Firebase eksportidan haqiqiy yo'l va bekatlarni oladi |
| `FIREBASE.md` | Firebase ochish bo'yicha qisqa qo'llanma |
| `database.rules.json` | Firebase xavfsizlik qoidalari |
| `.github/workflows/build-apk.yml` | GitHub'da APK yig'ish |

## Ma'lumot tuzilishi (Firebase)

```
buses/<haydovchi UID>: { number: "Q-01", dir: 1 yoki -1, active: true, route: "quva-fargona",
                         p: { la, lo, s (m/s), h (gradus), a (aniqlik, m), t (vaqt, ms) } }
tracks/<UID>/<YYYYMMDD>/<vaqt>: { la, lo, s, h, a, t }
stopMarks/<UID>/<vaqt>: { la, lo, t, name, dir }   (haydovchi belgilagan bekatlar)
drivers/<UID>: true      (faqat konsoldan qo'shiladi)
```

## Cheklovlar

- **Xarita plitkalari:** hozir OpenStreetMap'ning ommaviy serveridan olinadi. Sinov uchun bu yetadi, lekin foydalanuvchi ko'paysa, OSM qoidalari bo'yicha boshqa xarita xizmatiga o'tish kerak (https://operations.osmfoundation.org/policies/tiles/).
- **Firebase bepul tarifi:** bir vaqtda 100 ta ulanish. Undan ko'p yo'lovchi bir paytda ochsa, Blaze tarifiga o'tish kerak.
- Faqat Android uchun sozlangan. iPhone versiyasi keyingi bosqichda.
