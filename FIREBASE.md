# Firebase'ni ochish: qisqa qo'llanma (15–20 daqiqa)

Buning natijasida ilova soxta avtobuslar o'rniga haqiqiy haydovchilar joylashuvini ko'rsatadi. Hammasi bepul, karta so'ralmaydi.

## A. Loyiha va baza

1. Kompyuterda https://console.firebase.google.com saytini oching va Google hisobingiz bilan kiring.
2. **Create a project** (Loyiha yaratish) ni bosing. Nomi: `quva-avtobus`. Google Analytics so'rasa, o'chirib qo'ying. **Create project**.
3. Chap menyuda **Build > Authentication > Get started**. **Sign-in method** bo'limida **Email/Password** ni tanlab, birinchi tugmani yoqing va **Save**.
4. Chap menyuda **Build > Realtime Database > Create Database**. Joylashuv: **Belgium (europe-west1)**. Keyingi oynada **Start in locked mode** ni tanlang va **Enable**.
5. Shu sahifadagi **Rules** yorlig'ini oching, ichidagi matnni o'chirib, repozitoriydagi `database.rules.json` faylining matnini to'liq qo'ying va **Publish** bosing.

## B. Ilova sozlamasi (menga yuboradigan fayl)

6. Chap yuqoridagi tishli g'ildirak > **Project settings**. Pastda **Your apps** bo'limida Android belgisini bosing.
7. **Android package name** maydoniga aynan shuni yozing: `uz.quvabus.quva_avtobus`. Qolgan maydonlarni bo'sh qoldirib, **Register app**.
8. **Download google-services.json** tugmasini bosing. Shu faylni menga chatga yuboring: men uni ilovaga qo'shib, yangi APK yig'aman. Qolgan qadamlarni (SDK qo'shish va h.k.) o'tkazib yuboring, ular kerak emas.

Muhim: faylni 4-qadamdan keyin yuklab oling, aks holda unda baza manzili bo'lmaydi. Agar oldinroq yuklagan bo'lsangiz, shu sahifadan qayta yuklab oling.

## C. Haydovchilarni qo'shish (har bir haydovchi uchun)

9. **Authentication > Users > Add user**. Email (masalan `haydovchi1@quva-avtobus.uz`, haqiqiy bo'lishi shart emas) va kamida 6 belgili parol yozing. **Add user**.
10. Ro'yxatda shu qatorning **User UID** qiymatini nusxalang.
11. **Realtime Database > Data**. Ildiz yozuvi yonidagi **+** ni bosing: Key = `drivers`, keyin uning ichiga yana **+**: Key = nusxalangan UID, Value = `true`. **Add**.
12. Email va parolni haydovchiga bering. U ilovada menyu > Haydovchi rejimi orqali kiradi.

## D. Birinchi reysdan keyin

13. Haydovchi reys davomida bekatlarda **Shu yerda bekat bor** tugmasini bossin.
14. Reysdan keyin **Realtime Database > Data** sahifasida yuqori o'ngdagi uch nuqta > **Export JSON**. Shu faylni ham menga yuboring: undan haqiqiy yo'l va bekatlarni ilovaga qo'shaman (`tools/route_from_export.py`).
