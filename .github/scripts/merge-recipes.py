#!/usr/bin/env python3
"""Merge recipes shared from the MilkSuite Log app into Whatsit4's community list.

    merge-recipes.py <text file with the shared recipes> [<more files>...]

Reads lines like
    R 990001 | Test Draught | Alchemy | 150 | 1 | 6371x2, 990002x3
(made item id | name | profession | skill needed | how many it makes | reagents),
checks every field strictly, skips recipes the built-in list (Whatsit_Data.lua)
already has with the same reagents, and rewrites
addons/MilkSuite_Whatsit/Whatsit_Community.lua with the old and new recipes.

Prints a short summary. Exit code 0 when something was added, 3 when there was
nothing new, 2 when the input had no recipe lines at all.

The input comes from public GitHub issues, so nothing in it is trusted: ids and
counts must be plain numbers in range, names may only use letters, digits,
spaces and a few punctuation marks, and the output is written by this script,
never copied.
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
WHATSIT = os.path.join(ROOT, "addons", "MilkSuite_Whatsit")
DATA = os.path.join(WHATSIT, "Whatsit_Data.lua")
COMMUNITY = os.path.join(WHATSIT, "Whatsit_Community.lua")

PROFESSIONS = {"Alchemy", "Blacksmithing", "Cooking", "Engineering", "First Aid", "Leatherworking",
               "Mining", "Tailoring", "Enchanting", "Fishing", "Jewelcrafting", "Inscription",
               "Herbalism", "Skinning"}
NAME_OK = re.compile(r"^[A-Za-z0-9 '\-:,.()!&]{1,80}$")
LINE = re.compile(r"^\s*R\s+(\d{1,7})\s*\|(.*)$")
MAX_RECIPES = 500
MAX_REAGENTS = 12


def parse_lines(text):
    """-> (recipes {id: rec}, rejected [(line, why)])"""
    recipes, rejected = {}, []
    for raw in text.splitlines():
        m = LINE.match(raw)
        if not m:
            continue
        parts = [p.strip() for p in m.group(2).split("|")]
        if len(parts) != 5:
            rejected.append((raw, "needs 6 fields"))
            continue
        out_id = int(m.group(1))
        name, prof, skill, made, reagents = parts
        why = None
        if not (1 <= out_id <= 9999999):
            why = "bad item id"
        elif not NAME_OK.match(name):
            why = "name has characters that aren't allowed"
        elif prof not in PROFESSIONS and prof != "-":
            why = "unknown profession"
        elif skill != "-" and not (skill.isdigit() and 1 <= int(skill) <= 1000):
            why = "bad skill"
        elif made != "-" and not (made.isdigit() and 1 <= int(made) <= 1000):
            why = "bad amount made"
        rlist = []
        if not why:
            for item in [r.strip() for r in reagents.split(",") if r.strip()]:
                rm = re.match(r"^(\d{1,7})x(\d{1,4})$", item)
                if not rm or not (1 <= int(rm.group(1)) <= 9999999) or not (1 <= int(rm.group(2)) <= 1000):
                    why = "bad reagent '" + item[:20] + "'"
                    break
                rlist.append((int(rm.group(1)), int(rm.group(2))))
            if not why and not (1 <= len(rlist) <= MAX_REAGENTS):
                why = "needs 1 to %d reagents" % MAX_REAGENTS
            if not why and len({r[0] for r in rlist}) != len(rlist):
                why = "a reagent is listed twice"
        if why:
            rejected.append((raw, why))
            continue
        recipes[out_id] = {
            "n": name,
            "p": None if prof == "-" else prof,
            "s": None if skill == "-" else int(skill),
            "m": None if made == "-" else int(made),
            "r": rlist,
        }
        if len(recipes) > MAX_RECIPES:
            rejected.append(("...", "more than %d recipes; the rest were skipped" % MAX_RECIPES))
            break
    return recipes, rejected


def read_builtin():
    """-> {output id: set(reagent ids)} from Whatsit_Data.lua"""
    text = open(DATA, encoding="utf-8").read()
    start = text.index("reagents = {")
    end = text.index("outputs = {")
    by_output = {}
    for rid, outs in re.findall(r"\[(\d+)\]\s*=\s*\{([^}]*)\}", text[start:end]):
        for o in re.findall(r"\d+", outs):
            by_output.setdefault(int(o), set()).add(int(rid))
    return by_output


def read_community():
    """-> {id: rec} from the current Whatsit_Community.lua"""
    if not os.path.exists(COMMUNITY):
        return {}
    text = open(COMMUNITY, encoding="utf-8").read()
    out = {}
    pat = re.compile(r'^\s*\[(\d+)\] = \{ n = "((?:[^"\\]|\\.)*)", p = (nil|"[^"]*"), s = (nil|\d+), m = (nil|\d+), r = \{ (.*) \} \},\s*$')
    for line in text.splitlines():
        m = pat.match(line)
        if not m:
            continue
        rl = [(int(a), int(b)) for a, b in re.findall(r"\{ (\d+), (\d+) \}", m.group(6))]
        out[int(m.group(1))] = {
            "n": m.group(2).replace('\\"', '"').replace("\\\\", "\\"),
            "p": None if m.group(3) == "nil" else m.group(3).strip('"'),
            "s": None if m.group(4) == "nil" else int(m.group(4)),
            "m": None if m.group(5) == "nil" else int(m.group(5)),
            "r": rl,
        }
    return out


def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def write_community(recipes):
    lines = [
        "-- MilkSuite - Whatsit4 module: recipes players shared through GitHub.",
        "-- Written by .github/scripts/merge-recipes.py from \"Share recipes\" issues; don't edit by hand.",
        "-- Whatsit4 treats these like its built-in list.",
        "local _ = ...",
        "local Suite = MilkSuite",
        'local ns = Suite:Module("whatsit")',
        "",
        "ns.Community = {",
        "    recipes = {",
    ]
    for out_id in sorted(recipes):
        r = recipes[out_id]
        reag = ", ".join("{ %d, %d }" % x for x in r["r"])
        lines.append("        [%d] = { n = %s, p = %s, s = %s, m = %s, r = { %s } }," % (
            out_id, lua_str(r["n"]), lua_str(r["p"]) if r["p"] else "nil",
            r["s"] if r["s"] is not None else "nil", r["m"] if r["m"] is not None else "nil", reag))
    lines += ["    },", "}", ""]
    with open(COMMUNITY, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines))


def main(paths):
    text = ""
    for p in paths:
        with open(p, encoding="utf-8", errors="replace") as f:
            text += f.read() + "\n"
    shared, rejected = parse_lines(text)
    if not shared and not rejected:
        print("No recipe lines found.")
        return 2
    builtin = read_builtin()
    community = read_community()
    added, updated, skipped = [], [], []
    for out_id, rec in sorted(shared.items()):
        if builtin.get(out_id) == {r[0] for r in rec["r"]}:
            skipped.append((out_id, rec["n"], "already built in"))
            continue
        old = community.get(out_id)
        if old == rec:
            skipped.append((out_id, rec["n"], "already shared"))
            continue
        (updated if old else added).append((out_id, rec["n"], rec["p"] or "?"))
        community[out_id] = rec
    if added or updated:
        write_community(community)
    for out_id, name, prof in added:
        print("added   %d %s (%s)" % (out_id, name, prof))
    for out_id, name, prof in updated:
        print("updated %d %s (%s)" % (out_id, name, prof))
    for out_id, name, why in skipped:
        print("skipped %d %s: %s" % (out_id, name, why))
    for line, why in rejected:
        print("rejected: %s (%s)" % (why, line.strip()[:60]))
    print("SUMMARY added=%d updated=%d skipped=%d rejected=%d" % (len(added), len(updated), len(skipped), len(rejected)))
    return 0 if (added or updated) else 3


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
