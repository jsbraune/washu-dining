#!/usr/bin/env python3
"""
Build client-ready JSON from data/raw/ and data/curated/.

    places.json              every location: kind, area, parent hall, hours
    halls/<slug>/<date>.json one hall, one day: meals -> stations -> items
    items.json               nutrition for items in use, keyed by item id
    cafes/<slug>.json        hand-curated café menus (validated copy)
    index.json               dates per hall, freshness, unmapped places

Day files carry what a list row and the filters need (name, portion,
calories, tags, allergens). Full nutrition lives in items.json, fetched
once and cached -- the Harvard app showed inlining it costs ~2x the bytes.

Sodexo quirks handled here:
  * menuItemId is always 0, so item ids are derived from name + portion.
  * Nutrition values mix units into strings ("1g", "3", "32mg", ""); each
    field has one fixed unit and the number is parsed out.
  * No halal/kosher flag; those come from curated station tags.
  * Hours: an entry with no startTime is a closure whose label is the
    reason. Special-hours ranges are read as plain local dates (their UTC
    times are inconsistent: "to" is 23:59Z, i.e. 5:59 PM Central).

Pure local work, no network. Stdlib only, Python 3.9 compatible.
"""

import argparse
import json
import os
import re
import sys
from datetime import date, datetime, timedelta, timezone

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

DAYS = {"Monday": 1, "Tuesday": 2, "Wednesday": 3, "Thursday": 4,
        "Friday": 5, "Saturday": 6, "Sunday": 7}

# (sodexo field, output key, unit)
NUTRIENTS = (
    ("caloriesFromFat", "caloriesFromFat", "kcal"),
    ("fat", "fat", "g"), ("saturatedFat", "saturatedFat", "g"),
    ("transFat", "transFat", "g"), ("polyunsaturatedFat", "polyunsaturatedFat", "g"),
    ("cholesterol", "cholesterol", "mg"), ("sodium", "sodium", "mg"),
    ("carbohydrates", "carbs", "g"), ("dietaryFiber", "fiber", "g"),
    ("sugar", "sugar", "g"), ("addedSugar", "addedSugar", "g"),
    ("protein", "protein", "g"), ("potassium", "potassium", "mg"),
    ("iron", "iron", "mg"), ("calcium", "calcium", "mg"),
    ("vitaminA", "vitaminA", "mcg"), ("vitaminC", "vitaminC", "mg"),
    ("vitaminD", "vitaminD", "mcg"),
)
DIET_FLAGS = (("isVegan", "vegan"), ("isVegetarian", "vegetarian"),
              ("isPlantBased", "plantBased"), ("isMindful", "mindful"))
NUM = re.compile(r"^\s*([0-9]*\.?[0-9]+)")


def load(path, default=None):
    try:
        with open(path) as fh:
            return json.load(fh)
    except (OSError, ValueError):
        return default


def write_json(path, obj, compact=False):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "wb") as fh:
        if compact:
            fh.write(json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode("utf-8"))
        else:
            fh.write(json.dumps(obj, sort_keys=True, indent=1, ensure_ascii=False).encode("utf-8"))
        fh.write(b"\n")
    os.replace(tmp, path)


def slugify(s):
    return re.sub(r"[^a-z0-9]+", "-", (s or "").lower()).strip("-")


def number(v):
    if v is None:
        return None
    m = NUM.match(str(v))
    if not m:
        return None
    f = float(m.group(1))
    return int(f) if f.is_integer() else round(f, 2)


def truthy(v):
    return v is True or (isinstance(v, str) and v.lower() == "true")


# ---------------------------------------------------------------- hours

def minutes(t):
    if not isinstance(t, dict) or t.get("hour") in (None, ""):
        return None
    h, m = int(t["hour"]), int(t.get("minute") or 0)
    p = (t.get("period") or "").upper()
    if p == "AM" and h == 12:
        h = 0
    elif p == "PM" and h != 12:
        h += 12
    return h * 60 + m


def ordering(label):
    l = (label or "").lower()
    grub = "grubhub" in l
    person = "in-person" in l or "in person" in l or "dine in" in l
    if grub and person:
        return "both"
    if grub:
        return "grubhub"
    if person:
        return "inPerson"
    return None


def blocks(raw_blocks):
    """[{days, hours:[...]}] -> [{days:[1..7], spans:[{open,close,order,note}], closed?}]"""
    out = []
    for b in raw_blocks or []:
        days = sorted(DAYS[d] for d in b.get("days") or [] if d in DAYS)
        if not days:
            continue
        spans, closed_note, closed = [], None, False
        for h in b.get("hours") or []:
            label = (h.get("label") or "").strip() or None
            if truthy(h.get("allDay")):
                spans.append({"open": 0, "close": 1440})
                continue
            o, c = minutes(h.get("startTime")), minutes(h.get("finishTime"))
            if o is None or c is None:
                closed, closed_note = True, label
                continue
            if c <= o:
                c += 1440  # past midnight (11 PM - 2 AM) or "until 12:00 AM"
            span = {"open": o, "close": c}
            order = ordering(label)
            if order:
                span["order"] = order
            elif label:
                span["note"] = label
            spans.append(span)
        # Upstream AM/PM typos: "11:00 AM - 03:00 AM" next to a 5-9 PM span.
        # A past-midnight span that swallows another span in the same block
        # cannot be real, so read its close as PM instead.
        for s in spans:
            if s["close"] > 1440 and any(t is not s and s["open"] <= t["open"] < s["close"]
                                         for t in spans):
                s["close"] -= 720
                s["fixed"] = "am/pm"
        spans.sort(key=lambda s: s["open"])
        entry = {"days": days, "spans": spans}
        if closed and not spans:
            entry["closed"] = True
            if closed_note:
                entry["note"] = closed_note
        out.append(entry)
    return out


def hours(raw, today):
    weekly = blocks(raw.get("standardHours"))
    special = []
    for s in raw.get("seasonalHours") or []:
        start, end = (s.get("from") or "")[:10], (s.get("to") or "")[:10]
        if not start or not end or end < (today - timedelta(days=1)).isoformat():
            continue  # expired
        special.append({"from": start, "to": end, "blocks": blocks(s.get("openingHours"))})
    special.sort(key=lambda s: (s["from"], s["to"]))
    return {"weekly": weekly, "special": special}


# ---------------------------------------------------------------- places

def build_places(raw_locations, curated, blurbs, today):
    cur = curated.get("places", {})
    places, unmapped = [], []
    for loc in raw_locations:
        c = cur.get(loc["slug"])
        if c is None:
            unmapped.append(loc["slug"])
            c = {}
        p = {
            "slug": loc["slug"],
            "name": c.get("name") or loc["name"],
            "upstreamName": loc["name"],
            "kind": c.get("kind", "unmapped"),
            "area": c.get("area"),
            "building": loc.get("building") or None,
            "description": loc.get("description") or None,
            "lat": c.get("lat", loc.get("lat")), "lng": c.get("lng", loc.get("lng")),
            "hours": hours(loc.get("hours") or {}, today),
            "menu": "daily" if loc.get("menuIds") else "none",
        }
        if c.get("parent"):
            p["parent"] = c["parent"]
        if c.get("tags"):
            p["tags"] = c["tags"]
        if loc.get("menuLinks"):
            p["links"] = loc["menuLinks"]
        # A hand-written food-only line replaces Sodexo's marketing copy.
        b = blurbs.get(loc["slug"])
        if b:
            p["description"] = b["text"]
        places.append(p)
    return places, unmapped


# ---------------------------------------------------------------- menus

def item_id(raw):
    return slugify("%s %s" % (raw.get("formalName"), raw.get("portion") or raw.get("portionSize") or ""))


def build_day(raw_day, station_map, catalog):
    meals = []
    for part in raw_day.get("dayparts") or []:
        stations = []
        for g in part.get("groups") or []:
            name = (g.get("name") or "").strip() or "Other"
            cur = station_map.get(name, {})
            stags = cur.get("tags", [])
            items = []
            for it in g.get("items") or []:
                iid = item_id(it)
                tags = [t for f, t in DIET_FLAGS if truthy(it.get(f))]
                tags += [t for t in stags if t not in tags]
                allergens = sorted({(a.get("name") or a.get("allergen") or "").strip().lower()
                                    for a in it.get("allergens") or []
                                    if truthy(a.get("contains", True))} - {""})
                row = {"id": iid, "name": (it.get("formalName") or "").strip()}
                cal = number(it.get("calories"))
                if cal is not None:
                    row["cal"] = cal
                portion = (it.get("portion") or it.get("portionSize") or "").strip()
                if portion:
                    row["portion"] = portion.lower()
                if tags:
                    row["tags"] = tags
                if allergens:
                    row["allergens"] = allergens
                items.append(row)

                nut = {}
                for src, key, _unit in NUTRIENTS:
                    v = number(it.get(src))
                    if v is not None:
                        nut[key] = v
                detail = {"name": row["name"], "nutrition": nut}
                if cal is not None:
                    detail["cal"] = cal
                desc = (it.get("description") or "").strip()
                if desc:
                    detail["description"] = desc
                if it.get("ingredients"):
                    detail["ingredients"] = it["ingredients"]
                catalog[iid] = detail
            if items:
                st = {"name": cur.get("display") or name, "items": items}
                if cur.get("display") and cur["display"] != name:
                    st["upstream"] = name
                if stags:
                    st["tags"] = stags
                stations.append(st)
        if stations:
            meals.append({"name": part.get("name") or "Menu", "stations": stations})
    return {"date": raw_day["date"], "hall": raw_day["hall"],
            "fetchedAt": raw_day.get("fetchedAt"), "posted": bool(meals), "meals": meals}


# ---------------------------------------------------------------- cafés

def build_cafes(cafes_dir, out_dir, known_slugs):
    published, problems = [], []
    if not os.path.isdir(cafes_dir):
        return published, problems
    for fn in sorted(os.listdir(cafes_dir)):
        if not fn.endswith(".json") or fn.startswith("_"):
            continue
        slug = fn[:-5]
        menu = load(os.path.join(cafes_dir, fn))
        if not isinstance(menu, dict) or not isinstance(menu.get("sections"), list):
            problems.append("%s: missing sections" % fn)
            continue
        if slug not in known_slugs:
            problems.append("%s: no such place upstream" % fn)
        menu["slug"] = slug
        write_json(os.path.join(out_dir, "cafes", fn), menu, compact=True)
        published.append(slug)
    return published, problems


# ---------------------------------------------------------------- main

def last_success(meta_dir):
    last = None
    try:
        with open(os.path.join(meta_dir, "runs.jsonl")) as fh:
            for line in fh:
                try:
                    run = json.loads(line)
                except ValueError:
                    continue
                halls = run.get("halls") or {}
                ok = any(r.get("written") or r.get("unchanged") for r in halls.values())
                if ok:
                    last = run.get("ranAt")
    except OSError:
        pass
    return last


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", default=os.path.join(ROOT, "data"))
    args = ap.parse_args()
    raw, cur, out = (os.path.join(args.data, d) for d in ("raw", "curated", "normalized"))

    now = datetime.now(timezone.utc)
    today = (now - timedelta(hours=6)).date()

    locs = (load(os.path.join(raw, "locations.json")) or {}).get("locations") or []
    if not locs:
        print("normalize: no data/raw/locations.json; run archive.py first")
        return 1
    blurbs = (load(os.path.join(cur, "blurbs.json"), {}) or {}).get("blurbs", {})
    places, unmapped = build_places(locs, load(os.path.join(cur, "places.json"), {}), blurbs, today)
    write_json(os.path.join(out, "places.json"), {"places": places}, compact=True)

    stations = (load(os.path.join(cur, "stations.json"), {}) or {}).get("stations", {})
    catalog, index_halls = {}, {}
    menus_dir = os.path.join(raw, "menus")
    for hall in sorted(os.listdir(menus_dir)) if os.path.isdir(menus_dir) else []:
        hall_dir = os.path.join(menus_dir, hall)
        dates, no_menu = [], []
        for fn in sorted(os.listdir(hall_dir)):
            if not fn.endswith(".json"):
                continue
            raw_day = load(os.path.join(hall_dir, fn))
            if not raw_day:
                continue
            day = build_day(raw_day, stations.get(hall, {}), catalog)
            write_json(os.path.join(out, "halls", hall, fn), day, compact=True)
            (dates if day["posted"] else no_menu).append(day["date"])
        index_halls[hall] = {"dates": dates, "noMenu": no_menu}

    write_json(os.path.join(out, "items.json"), {"items": catalog}, compact=True)
    cafes, problems = build_cafes(os.path.join(cur, "cafes"), out, {p["slug"] for p in places})

    index = {
        "generatedAt": now.isoformat(timespec="seconds"),
        "lastSuccessfulFetch": last_success(os.path.join(args.data, "meta")),
        "halls": index_halls,
        "cafes": cafes,
        "unmapped": unmapped,
        "problems": problems,
    }
    write_json(os.path.join(out, "index.json"), index)

    days = sum(len(h["dates"]) for h in index_halls.values())
    print("normalize: %d places (%d unmapped), %d hall-days, %d items, %d café menus%s" % (
        len(places), len(unmapped), days, len(catalog), len(cafes),
        "; problems: " + "; ".join(problems) if problems else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main())
