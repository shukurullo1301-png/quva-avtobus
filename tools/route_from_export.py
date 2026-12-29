#!/usr/bin/env python3
"""Birinchi sinov reysidan haqiqiy yo'l va bekatlarni oladi.

Ishlatish:
  1. Firebase > Realtime Database > Data > yuqori o'ngdagi uch nuqta >
     "Export JSON". Fayl yuklab olinadi.
  2. python3 tools/route_from_export.py yuklangan-fayl.json assets/route.json
  3. Ilovani qayta yig'ing.

Dastur nima qiladi:
  - tracks ichidan Quva va Farg'ona orasidagi eng to'liq bitta reysni topadi
    va uni har ~150 metrda bitta nuqta qilib yo'l chizig'iga aylantiradi;
  - haydovchilar belgilagan bekatlarni (stopMarks) bir-biriga 200 metrdan
    yaqinlarini bitta bekat qilib birlashtiradi va Quvadan Farg'onaga
    tartiblaydi;
  - Quva va Farg'ona chetidagi bekatlar bo'lmasa, yo'lning boshi va oxirini
    bekat qilib qo'shadi.
"""
import json
import math
import sys

QUVA = (40.52472, 72.07000)
FARGONA = (40.38639, 71.78639)
END_RADIUS_M = 4000     # reys shahar markazidan shuncha masofada boshlanishi/tugashi kerak
TRIP_GAP_MS = 20 * 60 * 1000
STEP_M = 150
MERGE_M = 200


def dist(a, b):
    r = 6371000.0
    la1, lo1, la2, lo2 = map(math.radians, (a[0], a[1], b[0], b[1]))
    h = math.sin((la2 - la1) / 2) ** 2 + math.cos(la1) * math.cos(la2) * math.sin((lo2 - lo1) / 2) ** 2
    return 2 * r * math.asin(min(1.0, math.sqrt(h)))


def split_trips(points):
    trips, cur = [], []
    for p in points:
        if cur and p["t"] - cur[-1]["t"] > TRIP_GAP_MS:
            trips.append(cur)
            cur = []
        cur.append(p)
    if cur:
        trips.append(cur)
    return trips


def best_trip(tracks):
    """Quvadan Farg'onaga (yoki teskari) to'liq borgan eng ko'p nuqtali reys."""
    best = None
    for days in (tracks or {}).values():
        for day in (days or {}).values():
            pts = sorted((v for v in (day or {}).values() if isinstance(v, dict) and "la" in v),
                         key=lambda v: v["t"])
            for trip in split_trips(pts):
                a = (trip[0]["la"], trip[0]["lo"])
                b = (trip[-1]["la"], trip[-1]["lo"])
                forward = dist(a, QUVA) < END_RADIUS_M and dist(b, FARGONA) < END_RADIUS_M
                backward = dist(a, FARGONA) < END_RADIUS_M and dist(b, QUVA) < END_RADIUS_M
                if not (forward or backward):
                    continue
                coords = [(p["la"], p["lo"]) for p in trip]
                if backward:
                    coords.reverse()
                if best is None or len(coords) > len(best):
                    best = coords
    return best


def thin(coords):
    out = [coords[0]]
    for c in coords[1:]:
        if dist(out[-1], c) >= STEP_M:
            out.append(c)
    if out[-1] != coords[-1]:
        out.append(coords[-1])
    return out


def along(path, p):
    """Yo'l boshidan nuqtaning eng yaqin yo'l nuqtasigacha masofa (taxminiy)."""
    best_i = min(range(len(path)), key=lambda i: dist(path[i], p))
    return sum(dist(path[i], path[i + 1]) for i in range(best_i))


def merge_stops(marks):
    groups = []
    for m in marks:
        p = (m["la"], m["lo"])
        for g in groups:
            if dist(g["c"], p) < MERGE_M:
                g["pts"].append(p)
                g["names"].append(m.get("name") or "Bekat")
                n = len(g["pts"])
                g["c"] = (sum(x[0] for x in g["pts"]) / n, sum(x[1] for x in g["pts"]) / n)
                break
        else:
            groups.append({"c": p, "pts": [p], "names": [m.get("name") or "Bekat"]})
    out = []
    for g in groups:
        named = [n for n in g["names"] if n != "Bekat"]
        name = max(set(named), key=named.count) if named else "Bekat"
        out.append({"name": name, "lat": round(g["c"][0], 6), "lng": round(g["c"][1], 6)})
    return out


def build(export, old_route):
    path = best_trip(export.get("tracks"))
    if path is None:
        raise SystemExit("Quvadan Farg'onagacha to'liq reys topilmadi. Avval bitta to'liq sinov reysi qiling.")
    path = thin(path)
    marks = [m for days in (export.get("stopMarks") or {}).values()
             for m in (days or {}).values() if isinstance(m, dict) and "la" in m]
    stops = merge_stops(marks)
    # Yo'ldan 500 metrdan uzoq belgilarni tashlaymiz (adashib bosilgan bo'lishi mumkin).
    stops = [s for s in stops if min(dist((s["lat"], s["lng"]), c) for c in path) < 500]
    stops.sort(key=lambda s: along(path, (s["lat"], s["lng"])))
    if not stops or dist((stops[0]["lat"], stops[0]["lng"]), path[0]) > 500:
        stops.insert(0, {"name": "Quva", "lat": round(path[0][0], 6), "lng": round(path[0][1], 6)})
    if dist((stops[-1]["lat"], stops[-1]["lng"]), path[-1]) > 500:
        stops.append({"name": "Farg'ona", "lat": round(path[-1][0], 6), "lng": round(path[-1][1], 6)})
    return {
        "_izoh": "Bu fayl tools/route_from_export.py yordamida haqiqiy reys va haydovchi belgilagan bekatlardan yaratildi. Bekat nomlarini shu yerda to'g'rilash mumkin.",
        "name": old_route.get("name", "Quva – Farg'ona"),
        "stops": stops,
        "path": [[round(a, 6), round(b, 6)] for a, b in path],
    }


def main():
    if len(sys.argv) != 3:
        print(__doc__)
        raise SystemExit(1)
    with open(sys.argv[1], encoding="utf-8") as f:
        export = json.load(f)
    try:
        with open(sys.argv[2], encoding="utf-8") as f:
            old = json.load(f)
    except FileNotFoundError:
        old = {}
    route = build(export, old)
    with open(sys.argv[2], "w", encoding="utf-8") as f:
        json.dump(route, f, ensure_ascii=False, indent=2)
        f.write("\n")
    km = sum(dist(route["path"][i], route["path"][i + 1]) for i in range(len(route["path"]) - 1)) / 1000
    print(f"Tayyor: {len(route['stops'])} ta bekat, yo'l {km:.1f} km, {len(route['path'])} ta nuqta.")


if __name__ == "__main__":
    main()
