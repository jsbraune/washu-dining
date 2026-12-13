# washu-dining

A personal dining app for WashU (Washington University in St. Louis).
Single user, internal TestFlight only. Not affiliated with WashU or Sodexo.

## Layout

```
archiver/archive.py     discovers locations/hours/API key, snapshots hall menus to data/raw/
archiver/normalize.py   data/raw/ + data/curated/ -> data/normalized/ (client-ready, no network)
data/curated/           hand-maintained: place areas/kinds, station names, café menus
data/raw/               upstream snapshots (menus frozen once past)
data/normalized/        what the app reads
design/                 mockups and brand assets
```

Run locally:

    python3 archiver/archive.py && python3 archiver/normalize.py
