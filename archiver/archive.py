#!/usr/bin/env python3
"""
WashU dining archiver.

Snapshots WashU's Sodexo dining data to disk so the app reads static files
and past menus survive.

Upstream (verified 2026-12-12):
  * Locations, hours and menu ids are server-rendered into
    window.__PRELOADED_STATE__ on https://washudining.sodexomyway.com/en-us/locations
  * Daily menus come from api-prd.sodexomyway.net/v0.2/data/menu/{locationId}/{menuId}?date=
    with an API-Key header. The key is the public one shipped in the site's
    own main.*.js bundle.
  * Only the three halls (Bear's Den, DUC, Village House) have daily menus.
  * The site's date picker offers yesterday through +13 days.
  * A closed hall returns [] with HTTP 200, not an error.

Design:
  * Nothing upstream is hardcoded: location/menu ids, hours and the API key
    are rediscovered from the site every run, so a key rotation or a new
    hall fixes itself. The key is never written to disk.
  * Past dates are FROZEN; present/future dates are refetched (menus are
    edited in-week) but only rewritten when the content actually changed,
    so a commit under data/raw/menus/ means Sodexo really edited a menu.
  * "Closed" and "failed" are different facts. [] inside the published
    window is recorded as closed; an HTTP/network error is recorded as a
    failure and writes nothing.

Stdlib only. Python 3.9 compatible.
"""

import argparse
import hashlib
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime, timedelta, timezone

try:
    from zoneinfo import ZoneInfo
    CENTRAL = ZoneInfo("America/Chicago")
except Exception:  # noqa: BLE001 - no tz database; CST is close enough for "today"
    CENTRAL = timezone(timedelta(hours=-6))

SITE = "https://washudining.sodexomyway.com"
LOCATIONS_URL = SITE + "/en-us/locations"
# Downloads (PDF menus) are served from Sodexo's media host, not the site:
# SITE + uri 404s. Verified 2026-12-13.
MEDIA = "https://images-prd.sodexomyway.net"
UA = "Mozilla/5.0 (compatible; washu-dining-archiver/0.1; personal use)"

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(ROOT, "data")
RAW = os.path.join(DATA, "raw")
MENUS_DIR = os.path.join(RAW, "menus")
META_DIR = os.path.join(DATA, "meta")

BACK_DAYS = 2        # re-check recent past in case a run was missed
WINDOW_FWD = 13      # the site's own published window: an empty day here means closed
PROBE_FWD = 20       # look further ahead; empties past the window are "not published"
PAUSE = 0.25         # seconds between menu requests


def log(msg):
    print(msg, flush=True)


def http_get(url, headers=None, tries=4):
    delay = 1.5
    last = None
    h = {"User-Agent": UA}
    h.update(headers or {})
    for attempt in range(1, tries + 1):
        try:
            req = urllib.request.Request(url, headers=h)
            with urllib.request.urlopen(req, timeout=30) as resp:
                return resp.read()
        except urllib.error.HTTPError as exc:
            last = exc
            if 400 <= exc.code < 500 and exc.code != 429:
                break  # a client error will not fix itself on retry
        except (urllib.error.URLError, TimeoutError, OSError) as exc:
            last = exc
        if attempt < tries:
            time.sleep(delay)
            delay *= 2
    raise RuntimeError("GET failed: %s (%s)" % (url.split("?")[0], last))


def canonical(obj):
    return json.dumps(obj, sort_keys=True, separators=(",", ":")).encode("utf-8")


def sha(obj):
    return hashlib.sha256(canonical(obj)).hexdigest()


def write_json(path, obj):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "wb") as fh:
        fh.write(json.dumps(obj, sort_keys=True, indent=1, ensure_ascii=False).encode("utf-8"))
        fh.write(b"\n")
    os.replace(tmp, path)


def read_sha(path, field):
    try:
        with open(path) as fh:
            return json.load(fh).get(field)
    except (OSError, ValueError):
        return None


# ---------------------------------------------------------------- discovery

def preloaded_state(html):
    marker = "window.__PRELOADED_STATE__ = "
    i = html.find(marker)
    if i < 0:
        raise RuntimeError("no __PRELOADED_STATE__ on locations page (site layout changed?)")
    obj, _ = json.JSONDecoder().raw_decode(html[i + len(marker):])
    return obj


def flatten_taxonomy(o):
    """The CMS wraps enum values (weekday names etc.) in {key, value, id, ...}."""
    if isinstance(o, dict):
        if "value" in o and "key" in o and "uniqueId" in o:
            return o["value"]
        return {k: flatten_taxonomy(v) for k, v in o.items()}
    if isinstance(o, list):
        return [flatten_taxonomy(v) for v in o]
    return o


def find_ids(o, acc):
    if isinstance(o, dict):
        if "menuId" in o and "locationId" in o:
            acc.append((str(o["locationId"]), str(o["menuId"])))
        for v in o.values():
            find_ids(v, acc)
    elif isinstance(o, list):
        for v in o:
            find_ids(v, acc)
    return acc


def find_media(o, acc):
    if isinstance(o, dict):
        main = o.get("main")
        if isinstance(main, dict) and main.get("type") == "Download" and main.get("uri"):
            acc.append(MEDIA + main["uri"])
        for v in o.values():
            find_media(v, acc)
    elif isinstance(o, list):
        for v in o:
            find_media(v, acc)
    return acc


def extract_locations(state):
    found = {}

    def walk(o):
        if isinstance(o, dict):
            if {"slug", "name", "menus", "openingHours"} <= set(o):
                found.setdefault(o["slug"], o)
            for v in o.values():
                walk(v)
        elif isinstance(o, list):
            for v in o:
                walk(v)

    walk(state)
    out = []
    for slug, loc in sorted(found.items()):
        ids = find_ids(loc.get("menus") or [], [])
        out.append({
            "slug": slug,
            "name": loc.get("name"),
            "description": loc.get("description"),
            "building": (loc.get("address") or {}).get("name"),
            "lat": (loc.get("latLong") or {}).get("latitude"),
            "lng": (loc.get("latLong") or {}).get("longitude"),
            "hours": flatten_taxonomy(loc.get("openingHours") or {}),
            "menuIds": sorted(set(ids)),
            "menuLinks": sorted(set(find_media(loc.get("menus") or [], []))),
        })
    return out


def discover_api(html):
    """Read API_URL/API_KEY from the site's own JS bundle (Production block)."""
    m = re.search(r'src="(/static/js/main\.[0-9a-f]+\.js)"', html)
    if not m:
        raise RuntimeError("main.*.js not referenced on locations page")
    js = http_get(SITE + m.group(1)).decode("utf-8", "ignore")
    i = js.find("Production:{")
    block = js[i:i + 4000] if i >= 0 else ""
    url = re.search(r'API_URL:"(https://[^"]+)"', block)
    key = re.search(r'API_KEY:"([0-9a-fA-F-]{20,})"', block)
    if not (url and key):
        raise RuntimeError("API_URL/API_KEY not found in %s" % m.group(1))
    return url.group(1), key.group(1)


def discover(now_iso):
    html = http_get(LOCATIONS_URL).decode("utf-8", "ignore")
    locations = extract_locations(preloaded_state(html))
    if len(locations) < 10:
        raise RuntimeError("only %d locations parsed; refusing to overwrite" % len(locations))
    path = os.path.join(RAW, "locations.json")
    digest = sha(locations)
    changed = read_sha(path, "sha256") != digest
    if changed:
        write_json(path, {"fetchedAt": now_iso, "source": LOCATIONS_URL,
                          "sha256": digest, "locations": locations})
    halls = [l for l in locations if l["menuIds"]]
    log("  locations: %d (%s), halls with menus: %s" % (
        len(locations), "CHANGED" if changed else "unchanged",
        ", ".join(h["slug"] for h in halls)))
    api_url, api_key = discover_api(html)
    log("  menu API: %s (key found)" % api_url)
    return locations, halls, api_url, api_key, changed


# ---------------------------------------------------------------- menus

def fetch_menu(api_url, api_key, loc_id, menu_id, iso):
    url = "%sdata/menu/%s/%s?date=%s" % (api_url, loc_id, menu_id, iso)
    body = http_get(url, {"API-Key": api_key, "Content-Type": "application/json"})
    data = json.loads(body)
    if not isinstance(data, list):
        raise RuntimeError("unexpected menu payload (%s)" % type(data).__name__)
    return data


def archive_hall(hall, api_url, api_key, now_iso, today):
    slug = hall["slug"]
    loc_id, menu_id = hall["menuIds"][0]
    res = {"written": [], "noMenu": [], "unchanged": [], "frozen": [],
           "unpublished": [], "failed": []}
    for offset in range(-BACK_DAYS, PROBE_FWD + 1):
        day = today + timedelta(days=offset)
        iso = day.isoformat()
        path = os.path.join(MENUS_DIR, slug, "%s.json" % iso)
        if day < today and os.path.exists(path):
            res["frozen"].append(iso)
            continue
        try:
            dayparts = fetch_menu(api_url, api_key, loc_id, menu_id, iso)
        except Exception as exc:  # noqa: BLE001 - one bad day must not sink the run
            res["failed"].append(iso)
            log("  %s %s FAILED: %s" % (slug, iso, exc))
            continue
        finally:
            time.sleep(PAUSE)

        items = sum(len(g.get("items") or []) for p in dayparts for g in p.get("groups") or [])
        if not items:
            if offset > WINDOW_FWD:
                res["unpublished"].append(iso)
                continue
            res["noMenu"].append(iso)
        digest = sha(dayparts)
        if read_sha(path, "sha256") == digest:
            res["unchanged"].append(iso)
            continue
        write_json(path, {
            "date": iso, "hall": slug, "locationId": loc_id, "menuId": menu_id,
            "fetchedAt": now_iso, "itemCount": items, "sha256": digest,
            "dayparts": dayparts,
        })
        res["written"].append(iso)
        log("  %s %s  %4d items  %s" % (slug, iso, items, "no menu" if not items else "CHANGED"))
    return res


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--discover-only", action="store_true",
                    help="refresh locations/hours and check the API key; fetch no menus")
    args = ap.parse_args()

    now = datetime.now(timezone.utc)
    now_iso = now.isoformat(timespec="seconds")
    today = now.astimezone(CENTRAL).date()
    log("washu-dining archiver | %s | today (Central) %s" % (now_iso, today))

    log("discovery:")
    locations, halls, api_url, api_key, loc_changed = discover(now_iso)
    entry = {"ranAt": now_iso, "today": today.isoformat(),
             "locations": len(locations), "locationsChanged": loc_changed, "halls": {}}

    if not args.discover_only:
        log("menus:")
        for hall in halls:
            entry["halls"][hall["slug"]] = archive_hall(hall, api_url, api_key, now_iso, today)

    os.makedirs(META_DIR, exist_ok=True)
    with open(os.path.join(META_DIR, "runs.jsonl"), "a") as fh:
        fh.write(json.dumps(entry, sort_keys=True) + "\n")

    failed = sum(len(r["failed"]) for r in entry["halls"].values())
    fetched = sum(len(r["failed"]) + len(r["written"]) + len(r["unchanged"]) + len(r["unpublished"])
                  for r in entry["halls"].values())
    for slug, r in entry["halls"].items():
        log("  %-22s written %2d  unchanged %2d  no menu %2d  frozen %d  unpublished %2d  failed %d" % (
            slug, len(r["written"]), len(r["unchanged"]), len(r["noMenu"]),
            len(r["frozen"]), len(r["unpublished"]), len(r["failed"])))
    if fetched and failed == fetched:
        log("ARCHIVER FAILED: every menu request failed")
        return 1
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as exc:  # noqa: BLE001 - cron wants a clear nonzero exit
        log("ARCHIVER FAILED: %s" % exc)
        sys.exit(1)
