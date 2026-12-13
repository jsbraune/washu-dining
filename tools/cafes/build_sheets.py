#!/usr/bin/env python3
"""
Turn the vendor cafés' "Nutrition Information 2026-2027" PDF sheets into
curated menus (data/curated/cafes/<slug>.json).

    swift tools/cafes/pdftable.swift <sheet.pdf> > <slug>.tsv   # per sheet
    python3 tools/cafes/build_sheets.py <tsv dir> <source-url list>

The sheets share one template (name | allergens | serving | 15 numbers).
pdftable.swift slices columns by position because the PDFs' own text layer
is scrambled on some pages. Name, allergens and serving overflow into each
other, so they arrive as one string and are split here on the allergen
vocabulary. Review the output by eye against the PDFs: the sources contain
upstream errors (see SANITY and FIXES).

Stdlib only. Python 3.9 compatible.
"""
import json
import os
import re
import sys

NUM_KEYS = ["cal", "fat", "saturatedFat", "transFat", "cholesterol", "sodium", "carbs",
            "fiber", "sugar", "addedSugar", "protein", "calcium", "iron", "potassium", "vitaminD"]

ALG = r"(?:Milk|Eggs?|Wheat|Gluten|Soy|Sesame|Fish|Shellfish(?: \(Shrimp\))?|Tree Nuts?|Peanuts?)"
SERVING = re.compile(r"(\d+(?:\.\d+)?\s*(?:fl oz|[A-Za-z]+)|Burger)\s*$")
ALLERGEN_TAIL = re.compile(r"((?:" + ALG + r"|None|0p;)(?:\s*[,.]?\s*(?:" + ALG + r"))*)\.?\s*$")

# Merged or scrambled cells that position slicing cannot recover; read off the PDFs.
FIXES = {
    ("laJoys-coffee-cafe", "Blueberry Scone"): {
        "allergens": ["milk", "egg", "soy", "wheat", "gluten"], "mayContain": ["tree nuts"]},
    ("laJoys-coffee-cafe", "Bobo's Bites"): {"allergens": [], "mayContain": ["tree nuts", "peanut"]},
    ("bytes-cafe", "Inasal Chicken Salad Sandwich"): {
        "allergens": ["egg", "soy", "gluten", "wheat"], "mayContain": ["sesame"]},
    ("bytes-cafe", "Pork Longganisa Sandwich"): {
        "allergens": ["egg", "soy", "gluten", "wheat"], "mayContain": ["sesame"]},
}


def canon_allergen(a):
    a = a.strip().lower().rstrip(".")
    a = re.sub(r"\s*\(shrimp\)", "", a)
    return {"eggs": "egg", "tree nut": "tree nuts", "peanuts": "peanut"}.get(a, a)


def parse_lead(lead, name_hint):
    m = SERVING.search(lead)
    serving = m.group(1).strip() if m else None
    rest = lead[:m.start()].strip() if m else lead.strip()
    allergens, unknown = [], False
    t = ALLERGEN_TAIL.search(rest)
    if t and len(rest[:t.start()].strip()) >= len(name_hint.rstrip("(").strip()) - 1:
        name = rest[:t.start()].strip()
        block = t.group(1)
        if block.strip() == "0p;":
            unknown = True
        elif block.strip() != "None":
            allergens = [canon_allergen(x) for x in re.findall(ALG, block)]
    else:
        name = name_hint
    name = re.sub(r"\s+CHECK\b", "", name).strip()
    if name.count("(") > name.count(")"):
        name += ")"
    return name, allergens, unknown, serving


def number(s):
    try:
        f = float(s)
        return int(f) if f.is_integer() else f
    except ValueError:
        return None


def build(slug, tsv_path, source):
    sections, cur = [], None
    for line in open(tsv_path, encoding="utf-8"):
        cells = line.rstrip("\n").split("\t")
        if len(cells) < 18:
            continue
        name_hint, lead, nums = cells[1], cells[2], cells[3:18]
        if name_hint.startswith(("2000 calories", "nutrition advice", "*")):
            continue
        values = [number(x) for x in nums]
        if all(v is None for v in values):          # section header row
            title = name_hint.strip()
            cur = {"name": {"Empandas": "Empanadas"}.get(title, title), "items": []}
            sections.append(cur)
            continue
        if cur is None:
            continue
        name, allergens, unknown, serving = parse_lead(lead, name_hint)
        item = {"name": name}
        if serving:
            item["portion"] = serving.lower()
        nut = {k: v for k, v in zip(NUM_KEYS, values) if v is not None}
        cal = nut.pop("cal", None)
        # SANITY: some source rows are shifted a column (iron 141 mg, vitamin D
        # 593 mcg, sodium 1 mg). Calories sit before the shift and are kept;
        # the rest is dropped. An all-zero row means "not analyzed", not zero.
        if all(v == 0 for v in values):
            cal, nut = None, {}
            item["note"] = "Nutrition not yet analyzed"
        elif nut.get("iron", 0) > 40 or nut.get("vitaminD", 0) > 100 or \
                (nut.get("sodium", 1) <= 5 and (cal or 0) > 300) or \
                (nut.get("protein", 1) == 0 and (cal or 0) >= 300):
            nut = {}
            item["note"] = "Detailed nutrition unreliable on the source sheet"
        if cal is not None:
            item["cal"] = cal
        if nut:
            item["nutrition"] = nut
        fix = FIXES.get((slug, name))
        if fix:
            item.update(fix)
        elif unknown:
            item["allergensUnknown"] = True
        else:
            item["allergens"] = allergens
        if "vegan" in name.lower() or (cur["name"].lower().startswith("vegan")):
            item["tags"] = ["vegan"]
        cur["items"].append(item)
    return {"slug": slug, "asOf": "2026-12-13", "source": source,
            "sourceNote": "Sodexo nutrition sheet 2026-2027. Prices not published.",
            "sections": [s for s in sections if s["items"]]}


def main():
    tsv_dir, links = sys.argv[1], sys.argv[2]
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    out = os.path.join(root, "data", "curated", "cafes")
    sources = {}
    for line in open(links):
        slug, url = line.split()
        if "Nutrition" in url and "Subway" not in url and "Qdoba" not in url:
            sources[slug] = url.replace("https://washudining.sodexomyway.com", "https://images-prd.sodexomyway.net")
    for slug, url in sorted(sources.items()):
        menu = build(slug, os.path.join(tsv_dir, slug + ".tsv"), url)
        with open(os.path.join(out, slug + ".json"), "w", encoding="utf-8") as fh:
            json.dump(menu, fh, indent=1, ensure_ascii=False)
            fh.write("\n")
        n = sum(len(s["items"]) for s in menu["sections"])
        flagged = [i["name"] for s in menu["sections"] for i in s["items"] if "note" in i or i.get("allergensUnknown")]
        print("%-32s %2d sections %3d items  flagged: %s" % (slug, len(menu["sections"]), n, flagged))


if __name__ == "__main__":
    main()
