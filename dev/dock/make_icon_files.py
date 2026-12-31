"""The game's icon numbers and names, for the MilkSuite Log app: WoW gives macro, pet and some action bar
icons only as a file number, and the app needs the icon's name to get its picture.
Reads the game's ManifestInterfaceData table (from wago.tools as csv) and writes "number name" lines, gzipped.
  python3 -I dev/dock/make_icon_files.py ManifestInterfaceData.csv app/src/icon-files.txt.gz
"""
import csv, gzip, re, sys

def main(src, out):
    ok = re.compile(r"^[a-z0-9_]{1,60}$")
    rows = {}
    with open(src, encoding="utf-8", newline="") as f:
        for r in csv.DictReader(f):
            path = (r.get("FilePath") or "").replace("/", "\\").lower()
            if path != "interface\\icons\\":
                continue
            name = re.sub(r"\.(blp|tga|png)$", "", (r.get("FileName") or "").lower())
            if ok.match(name) and r["ID"].isdigit():
                rows[int(r["ID"])] = name
    text = "".join(f"{k} {v}\n" for k, v in sorted(rows.items()))
    with open(out, "wb") as f:
        with gzip.GzipFile(fileobj=f, mode="wb", mtime=0, filename="") as g:
            g.write(text.encode("ascii"))
    print(f"wrote {len(rows)} icons to {out}")

if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
