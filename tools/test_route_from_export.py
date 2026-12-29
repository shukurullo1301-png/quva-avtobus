"""Sun'iy reys bilan tekshiruv: python3 tools/test_route_from_export.py"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import route_from_export as r  # noqa: E402


def line(a, b, n):
    return [(a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n) for i in range(n + 1)]


def main():
    # Farg'onadan Quvaga (teskari) ketgan reys, har 15 soniyada nuqta.
    coords = line(r.FARGONA, r.QUVA, 200)
    t0 = 1_800_000_000_000
    day = {str(t0 + i * 15000): {"la": c[0], "lo": c[1], "t": t0 + i * 15000} for i, c in enumerate(coords)}
    # Boshqa kunda yarim yo'lda to'xtagan reys: tanlanmasligi kerak.
    half = line(r.QUVA, (40.46, 71.93), 50)
    day2 = {str(i): {"la": c[0], "lo": c[1], "t": i * 15000} for i, c in enumerate(half)}
    mid = coords[100]
    export = {
        "tracks": {"uid1": {"20270101": day, "20270102": day2}},
        "stopMarks": {
            "uid1": {
                "1": {"la": mid[0], "lo": mid[1], "t": 1, "name": "Yangi bozor"},
                "2": {"la": mid[0] + 0.0005, "lo": mid[1], "t": 2, "name": "Bekat"},
                "3": {"la": 41.0, "lo": 70.0, "t": 3, "name": "Adashib bosilgan"},
            },
            "uid2": {"4": {"la": coords[40][0], "lo": coords[40][1], "t": 4, "name": "Bog'"}},
        },
    }
    route = r.build(export, {"name": "Quva – Farg'ona"})
    names = [s["name"] for s in route["stops"]]
    assert names == ["Quva", "Yangi bozor", "Bog'", "Farg'ona"], names
    assert r.dist(tuple(route["path"][0]), r.QUVA) < 50, "yo'l Quvadan boshlanishi kerak"
    assert r.dist(tuple(route["path"][-1]), r.FARGONA) < 50
    steps = [r.dist(tuple(route["path"][i]), tuple(route["path"][i + 1])) for i in range(len(route["path"]) - 1)]
    assert min(steps[:-1]) >= r.STEP_M - 1, min(steps)
    try:
        r.build({"tracks": {"u": {"d": day2}}}, {})
        raise AssertionError("to'liq reys yo'q bo'lsa xato berishi kerak")
    except SystemExit:
        pass
    print("Hammasi joyida:", names, len(route["path"]), "nuqta")


if __name__ == "__main__":
    main()
