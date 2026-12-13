# washu-dining

Personal dining app for WashU (Washington University in St. Louis). One user,
internal TestFlight only. Not affiliated with WashU or Sodexo. Same overall
shape as ~/Developer/quincy-dining (the Harvard app): archiver on a GitHub
Actions cron -> static JSON -> SwiftUI app.

## Repo

Public (github.com/jsbraune/washu-dining), app included, by the user's
choice (2026-12-13). The app reads `data/normalized/` from
raw.githubusercontent.com without credentials, so the repo must stay public.
Never commit secrets: the Sodexo key is read at run time only.

## Stack

- Archiver: Python 3.9 (macOS system python), **stdlib only**. Avoid 3.10+
  syntax (no `match`, no `X | Y` unions).
- App: SwiftUI, iOS 17+ (not started yet).

## Data source (verified 2026-12-12)

WashU dining has been run by Sodexo since May 2023. `diningservices.wustl.edu`
redirects to `washudining.sodexomyway.com`.

- **Locations, hours, menu ids**: server-rendered JSON in
  `window.__PRELOADED_STATE__` on `/en-us/locations` (~286KB page, 45 places).
- **Daily menus**: `GET {API_URL}data/menu/{locationId}/{menuId}?date=YYYY-MM-DD`
  with header `API-Key`. `API_URL` and `API_KEY` sit in the `Production:{...}`
  block of the site's `main.*.js`. The archiver rereads them every run; never
  hardcode or commit the key.
- Only 3 halls have daily menus: Bear's Den, DUC Dining, Village House.
  The ~20 "stations" (Bistro Grille, Kalamata, ...) live inside those menus.
  Vendor cafés have PDFs at most -> hand-curated in `data/curated/cafes/`.

## Traps

1. **No menu = `[]` with HTTP 200, and it does NOT mean closed.** Menus and
   hours disagree both ways (first live run, 2026-12-13): DUC had menus
   posted for Dec 24-25 while its hours said "Winter Break" closed, and
   Bear's Den had no menus for Dec 17-23 while its hours said open 10-5.
   Day files say `"posted": false`, never "closed"; the app decides open or
   closed from hours only, and shows "no menu posted" separately. Empty days
   past +13 are just "not published". HTTP errors are failures.
1b. **The API is slow** (~4-5 s per request); a full run of ~70 requests
   takes ~5-6 minutes. Fine for cron; don't fetch on-device. It served 2 days
   back, and past +13 only one stray day (DUC Dec 28), so the usable window
   is about the site's own: yesterday..+13.
2. **`menuItemId` is always 0.** Item ids are derived from name + portion.
3. **Nutrition strings mix units**: `"1g"`, `"3"`, `"32mg"`, `""`. Each field
   has one fixed unit; parse the number only.
4. **Station names are generic** (Sizzle, Slices, Savory, Grown, Spoonful,
   Stacked, Twists, Showcase). Only Kalamata and Simple Servings match real
   signage. Map in `data/curated/stations.json` only once confirmed in person.
5. **No halal/kosher flags.** Halal comes from the Kalamata station tag.
6. **Hours**: an entry without `startTime` is a closure; its label is the
   reason ("Winter Break"). Special-hours `from`/`to` are read as plain dates
   (their `to` is 23:59Z = 5:59 PM Central). Labels also carry ordering
   channel (Grubhub / in-person). Upstream has AM/PM typos; the normalizer
   fixes a past-midnight span that overlaps another span and marks it
   `"fixed": "am/pm"`.
7. **The site bundle also contains unrelated secrets** (SendGrid, Auth0).
   Ignore them; only the menu `API_KEY` is used, and only in memory.

## Output contract (`data/normalized/`)

    places.json              all places: kind, area, parent, hours (minutes since midnight)
    halls/<slug>/<date>.json meals -> stations -> items (name, portion, cal, tags, allergens)
    items.json               full nutrition by item id (fetched once, cached)
    cafes/<slug>.json        curated café menus
    index.json               dates per hall, lastSuccessfulFetch, unmapped places

List rows show no calories (user preference); item detail pages do.

Hours: `close` can exceed 1440 (past midnight). A special range applies to the
weekdays it lists; other weekdays in the range fall back to weekly hours.

## Café menus (hand-curated)

`data/curated/cafes/<slug>.json`, copied to `normalized/cafes/` by the
normalizer. Sources (checked 2026-12-13):

- Six vendor cafés publish "Nutrition Information 2026-2027" PDF sheets in
  one template. `tools/cafes/pdftable.swift` slices them by column position
  (their text layer is scrambled on some pages) and
  `tools/cafes/build_sheets.py` turns that into JSON. Review by eye: LaJoy's
  sheet has rows shifted a column (iron 141 mg, protein 0); the builder keeps
  calories and drops the rest, with a `note`. All-zero rows mean "not
  analyzed", not zero.
- Ibby's (lunch + dinner PDFs) and West Campus Cafe (menu-board PNG) are
  typed by hand. Ibby's allergens come from menu icons; its legend uses
  V = vegan and VG = vegetarian, the reverse of common use, so the app
  shows "Vegan" / "Veg" in words.
- Qdoba and Subway are national-chain nutrition books: linked, not curated.
- Menu PDFs live on `images-prd.sodexomyway.net`, not the dining site
  (site + uri 404s).

## Places: blurbs, coordinates, map

- `data/curated/blurbs.json`: one food-only line per place, shown instead of
  Sodexo's marketing copy (user's call: food only, short, plain).
- Sodexo coordinates are partly wrong (West Campus Cafe had Subway's, 1.8 km
  off; Coffeestamp had Corner 17's). `places.json` overrides lat/lng where
  OpenStreetMap's building position differs by >60 m, plus Bear's Den
  (Zetcher House) so it doesn't sit on Bear Bodega's pin.
- App: walking time = straight line x 1.3 at 80 m/min (an estimate, no
  routing). Now has a list/map toggle; Apple POIs are hidden because the
  Loop has an unrelated restaurant also called Corner 17.
- Search: "My foods" (saved words, matched as substrings) shows the next
  serving; commas search several dishes; hits come from hall days, café
  menus, then café blurbs (boba is only in Corner 17's blurb).

## Meal hours

Sodexo publishes no per-meal times (checked the menu API, the hours page and
a web search 2026-12-13). The app works them out from the hall's stations'
hours: spans of 5 h or less, opening before 10:00 = breakfast, 10:00-14:00 =
lunch/brunch, 16:00-19:00 = dinner; late night = dinner end to hall close.
All-day counters and long Grubhub-only windows are excluded by the 5 h cap.
Matches what the web has: Bear Plate dinner 5-9, kosher hot lunch 11-3, older
late-night grill from 9:30 PM.

## Allergens

Sodexo's own warning: anything may contain or contact the major allergens.
The app must say "no declared allergen", never "safe".

## Design (locked 2026-12-13)

Red header bar (WashU Red #BA0C2F) with a 38pt white WashU logo and a 21pt
serif day/meal title; white grouped list below; native iOS 26 floating glass
tab bar tinted red (Now, Halls, Cafés + separate Search). App icon: white
one-color shield on red. Coral #FF6D6A replaces red as the tint in dark mode.
Mockups and the logo SVG are in `design/`.
