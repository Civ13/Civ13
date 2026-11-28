#!/usr/bin/env python3
"""Render the era-medicine treatment matrix as Markdown for the wiki.

The doctor's handbook reads code/modules/medicine/treatment_matrix.json in
game; this prints the same table for civ13-wiki's Medical guide, so the two
never drift apart (docs/era-medicine.md).

    python3 scripts/medicine_matrix.py            # print Markdown
    python3 scripts/medicine_matrix.py --check    # exit 1 if the table is inconsistent
"""
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
MATRIX = ROOT / "code/modules/medicine/treatment_matrix.json"
NODES = ROOT / "code/modules/research_tree/research_node.dm"
KINDS = {"care", "renewable", "found"}


def load():
    return json.loads(MATRIX.read_text(encoding="utf-8"))


def research_nodes():
    text = NODES.read_text(encoding="utf-8")
    found = {}
    for m in re.finditer(r'new /datum/research_node\("([a-z_]+)", "([^"]+)", "[^"]*", \d+, \d+, [A-Z_]+, (?:list\([^)]*\)|null), (\d+)', text):
        found[m.group(1)] = (m.group(2), int(m.group(3)))
    return found


AGES = ["5000 B.C.", "313 B.C.", "1013", "1713", "1873", "1903", "1943", "1969", "2013", "2026"]


def problems(data, nodes):
    out = []
    remedies = data.get("remedies", {})
    for rid, r in remedies.items():
        if r.get("kind") not in KINDS:
            out.append(f"remedy {rid}: kind {r.get('kind')!r}")
        if r.get("node") and r["node"] not in nodes:
            out.append(f"remedy {rid}: unknown research node {r['node']}")
        if r.get("kind") == "found" and r.get("node"):
            out.append(f"remedy {rid}: found-only remedies take no node")
    seen = set()
    for a in data.get("ailments", []):
        if a["id"] in seen:
            out.append(f"ailment {a['id']}: duplicate")
        seen.add(a["id"])
        for key in ("name", "group", "signs", "first_aid"):
            if not a.get(key):
                out.append(f"ailment {a['id']}: missing {key}")
        if not a.get("remedies"):
            out.append(f"ailment {a['id']}: no remedies")
        for pair in a.get("remedies", []):
            if pair[0] not in remedies:
                out.append(f"ailment {a['id']}: unknown remedy {pair[0]}")
    return out


def epoch(remedy, nodes):
    node = remedy.get("node")
    if remedy.get("kind") == "found":
        return "found or traded"
    if not node:
        return "from the start"
    name, tier = nodes[node]
    return f"{name} ({AGES[min(tier, len(AGES) - 1)]})"


def markdown(data, nodes):
    remedies = data["remedies"]
    lines = []
    group = None
    for a in data["ailments"]:
        if a["group"] != group:
            group = a["group"]
            lines += ["", f"### {group}", ""]
        lines += [f"#### {a['name']}", "", f"- **Signs:** {a['signs']}", f"- **First aid:** {a['first_aid']}"]
        if a.get("limits"):
            lines.append(f"- **Limits:** {a['limits']}")
        lines += ["", "| Treatment | What it does | Available |", "| --- | --- | --- |"]
        for pair in a["remedies"]:
            r = remedies[pair[0]]
            effect = pair[1] if len(pair) > 1 else ""
            lines.append(f"| {r['name'][0].upper() + r['name'][1:]} | {effect} | {epoch(r, nodes)} |")
        lines.append("")
    return "\n".join(lines).strip() + "\n"


def main(argv):
    data = load()
    nodes = research_nodes()
    bad = problems(data, nodes)
    if bad:
        print("\n".join(bad), file=sys.stderr)
        return 1
    if "--check" not in argv:
        sys.stdout.write(markdown(data, nodes))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
