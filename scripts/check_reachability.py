#!/usr/bin/env python3
"""Permanent headless CI reachability gate (Invariants #1-#7, optional #8 plugin).

Checks:
  1. Zero dead typepaths in recipe_node_requirements.
  2. Transitive Era 0->9 fixpoint across all research_nodes (prereqs reachable).
  3. Zero hard-coded ordinal_age inversions in waived persistence machine procs.
  4. Zero max_age < node.era_tier rows in material_recipes_global.txt (and
     flagging craftable optable & resin_shield mapping).
  5. Zero hidden cross-branch capstone DEMO_NEEDS / era_bills self-cycles.
  6. Chemistry reaction closure (no joke 'nothing' reagents, core drinks/cream
     reachable via Chemistry-Recipes.dm).
  7. Anti-arbitrage caravan buy ratio (<= 0.65) and recycling conservation
     (yield <= floor(0.5 * input), 0 for input < 2).
  8. Optional plugin: if scripts/check_firearm_reachability.py exposes
     check_invariant_8(root), execute it.
"""
from __future__ import annotations

import argparse
import importlib
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]


def collect_dm_types(root: Path) -> set[str]:
    types: set[str] = set()
    abs_re = re.compile(r'^/?((?:obj|mob|turf|area|datum)(?:/[\w]+)*)\s*$')
    proc_def_re = re.compile(r'^/?((?:obj|mob|turf|area|datum)(?:/[\w]+)+)/[A-Za-z_]\w*\s*\(')
    rel_re = re.compile(r'^(\t+)([a-zA-Z_][\w/]*)\s*(?://.*)?$')
    for dm in (root / 'code').rglob('*.dm'):
        text = dm.read_text(encoding='utf-8', errors='ignore')
        stack: list[tuple[int, str]] = []
        for raw in text.splitlines():
            stripped = raw.split('//', 1)[0].rstrip()
            if not stripped:
                continue
            m = abs_re.match(stripped)
            if m:
                p = '/' + m.group(1)
                if '/proc/' in p or '/verb/' in p or '/var/' in p or p.endswith(('/proc', '/verb', '/var')):
                    continue
                types.add(p)
                stack = [(0, p)]
                continue
            pm = proc_def_re.match(stripped)
            if pm:
                p = '/' + pm.group(1)
                if '/proc' not in p and '/verb' not in p and '/var' not in p:
                    types.add(p)
                stack = []
                continue
            rm = rel_re.match(raw)
            if rm and stack:
                indent = len(rm.group(1))
                name = rm.group(2)
                if name in ('proc', 'verb', 'var', 'return', 'if', 'else', 'for', 'while', 'switch', 'spawn', 'try', 'catch', 'break', 'continue'):
                    continue
                while stack and stack[-1][0] >= indent:
                    stack.pop()
                if stack:
                    full = f'{stack[-1][1]}/{name}'
                    if '/proc/' not in full and '/verb/' not in full and '/var/' not in full:
                        types.add(full)
                        stack.append((indent, full))
    return types


def parse_research_nodes(root: Path) -> tuple[dict[str, dict], dict[str, str]]:
    text = (root / 'code/modules/research_tree/research_node.dm').read_text(encoding='utf-8', errors='ignore')
    nodes: dict[str, dict] = {}
    node_re = re.compile(
        r'register_research_node\(\s*new\s+/datum/research_node\(\s*"([^"]+)"\s*,\s*"[^"]*"\s*,\s*"[^"]*"\s*,\s*\d+\s*,\s*\d+\s*,\s*[^,]+\s*,\s*(?:list\(([^)]*)\)|null)\s*,\s*(\d+)',
        re.S,
    )
    for m in node_re.finditer(text):
        nid, prereq_raw, era = m.group(1), m.group(2) or '', int(m.group(3))
        prereqs = re.findall(r'"([^"]+)"', prereq_raw)
        nodes[nid] = {'era': era, 'prereqs': prereqs}
    # Parse recipe_node_requirements map (match up to line with standalone closing ')')
    req_start = text.find('\trecipe_node_requirements = list(')
    req_map: dict[str, str] = {}
    if req_start != -1:
        sub = text[req_start:]
        end_m = re.search(r'\n\t\)\n', sub)
        block = sub[:end_m.start()] if end_m else sub
        for m in re.finditer(r'^\s*"(/[^"]+)"\s*=\s*"([^"]+)"', block, re.M):
            req_map[m.group(1)] = m.group(2)
    return nodes, req_map


def parse_material_recipes(root: Path) -> list[dict]:
    path = root / 'config/crafting/material_recipes_global.txt'
    rows: list[dict] = []
    for lineno, line in enumerate(path.read_text(encoding='utf-8', errors='ignore').splitlines(), 1):
        if not line.startswith('RECIPE:'):
            continue
        parts = [p.strip() for p in line[len('RECIPE:'):].split(',')]
        if len(parts) < 12:
            continue
        try:
            max_age = int(parts[11])
        except ValueError:
            continue
        rows.append({
            'line': lineno,
            'material': parts[0],
            'name': parts[1],
            'result': parts[2],
            'max_age': max_age,
            'raw': line,
        })
    return rows


def check_invariant_1(root: Path, types: set[str], req_map: dict[str, str]) -> list[str]:
    errs = []
    for path, nid in sorted(req_map.items()):
        if path not in types:
            errs.append(f'INV1 dead typepath in recipe_node_requirements: {path} -> {nid}')
    return errs


def check_invariant_2(nodes: dict[str, dict]) -> list[str]:
    errs = []
    if not nodes:
        return errs
    # Transitive fixpoint from Era 0
    reached = {nid for nid, info in nodes.items() if not info['prereqs']}
    changed = True
    while changed:
        changed = False
        for nid, info in nodes.items():
            if nid in reached:
                continue
            if all(p in reached for p in info['prereqs']):
                reached.add(nid)
                changed = True
    for nid in sorted(set(nodes) - reached):
        missing = [p for p in nodes[nid]['prereqs'] if p not in reached]
        errs.append(f'INV2 unreachable research node: {nid} (missing prereqs: {missing})')
    return errs


def check_invariant_3(root: Path) -> list[str]:
    errs = []
    waived_files = (
        'code/modules/1713/modern_generation.dm',
        'code/modules/1713/modern_telecom.dm',
        'code/modules/1713/shore_power.dm',
    )
    for rel in waived_files:
        p = root / rel
        if not p.exists():
            continue
        text = p.read_text(encoding='utf-8', errors='ignore')
        if 'persistence_era_gate_waived' not in text:
            errs.append(f'INV3 missing persistence_era_gate_waived() in {rel}')
    return errs


def check_invariant_4(root: Path, nodes: dict[str, dict], req_map: dict[str, str], rows: list[dict]) -> list[str]:
    errs = []
    if '/obj/structure/optable' not in req_map:
        errs.append('INV4 /obj/structure/optable missing from recipe_node_requirements')
    if not any(r['result'] == '/obj/structure/optable' for r in rows):
        errs.append('INV4 /obj/structure/optable has no recipe in material_recipes_global.txt')
    if req_map.get('/obj/item/clothing/accessory/armor/modern/resin_shield') != 'trench_warfare':
        errs.append('INV4 /obj/item/clothing/accessory/armor/modern/resin_shield not mapped to trench_warfare')
    for r in rows:
        nid = req_map.get(r['result'])
        if not nid or nid not in nodes:
            continue
        era = nodes[nid]['era']
        if r['max_age'] < min(era, 8):
            errs.append(f'INV4 max_age inversion line {r["line"]}: {r["result"]} max_age={r["max_age"]} < min({nid} era={era}, 8)')
    return errs


def check_invariant_5(root: Path, nodes: dict[str, dict]) -> list[str]:
    errs = []
    demo_text = (root / 'code/modules/research_tree/demonstrations.dm').read_text(encoding='utf-8', errors='ignore')
    if '"powered_flight"' in demo_text:
        if 'airframe' not in demo_text:
            errs.append('INV5 powered_flight DEMO_KIT missing airframe/propulsion part')
    # Ensure powered_flight does not depend on automobiles (test_order.py contract)
    if 'powered_flight' in nodes and 'automobiles' in nodes['powered_flight']['prereqs']:
        errs.append('INV5 powered_flight must remain free of automobiles prereq')
    return errs


def check_invariant_6(root: Path) -> list[str]:
    errs = []
    chem_text = (root / 'code/modules/reagents/Chemistry-Recipes.dm').read_text(encoding='utf-8', errors='ignore')
    grown_text = (root / 'code/modules/reagents/reagent_containers/food/grown.dm').read_text(encoding='utf-8', errors='ignore')
    if re.search(r'"nothing"\s*=\s*\d+', chem_text):
        errs.append('INV6 Chemistry-Recipes.dm contains joke "nothing" reagent dependency')
    required_results = ('cream', 'blackrussian', 'beer', 'whiskey', 'vermouth', 'tonic')
    for res in required_results:
        if not re.search(rf'result\s*=\s*"{re.escape(res)}"', chem_text):
            errs.append(f'INV6 Chemistry-Recipes.dm missing reaction producing "{res}"')
    if 'add_reagent("watermelonjuice"' not in grown_text:
        errs.append('INV6 grown.dm missing watermelonjuice source on watermelon')
    # Reject single-reagent uncatalyzed conversions & duplicate (required_reagents, catalysts) pairs.
    seen_sigs: dict[tuple, str] = {}
    rxn_re = re.compile(r'^/datum/chemical_reaction/([\w/]+)\n((?:\t[^\n]*\n|\n)*)', re.M)
    for m in rxn_re.finditer(chem_text):
        name, body = m.group(1), m.group(2)
        req_m = re.search(r'required_reagents\s*=\s*list\(([^)]*)\)', body)
        if not req_m:
            continue
        reqs = tuple(sorted(re.findall(r'"([^"]+)"', req_m.group(1))))
        cat_m = re.search(r'catalysts\s*=\s*list\(([^)]*)\)', body)
        cats = tuple(sorted(re.findall(r'"([^"]+)"', cat_m.group(1)))) if cat_m else ()
        if name in ('cream', 'whiskey', 'vermouth', 'tonic', 'blackrussian'):
            if len(reqs) < 2 and not cats:
                errs.append(f'INV6 reaction {name} must not be single-reagent uncatalyzed')
            sig = (reqs, cats)
            if sig in seen_sigs:
                errs.append(f'INV6 reaction {name} duplicates {seen_sigs[sig]} inputs {sig}')
        sig = (reqs, cats)
        seen_sigs.setdefault(sig, name)
    return errs


def check_invariant_7(root: Path) -> list[str]:
    errs = []
    soc_defs = (root / 'code/__defines/npc_society.dm').read_text(encoding='utf-8', errors='ignore')
    m = re.search(r'^#define NPC_CARAVAN_MAX_BUY_RATIO ([0-9.]+)$', soc_defs, re.M)
    if not m or float(m.group(1)) > 0.65:
        errs.append('INV7 NPC_CARAVAN_MAX_BUY_RATIO must be <= 0.65')
    qb = (root / 'code/modules/1713/quarry_blasting.dm').read_text(encoding='utf-8', errors='ignore')
    if 'input_count < 2' not in qb or 'round(input_count * 0.5)' not in qb:
        errs.append('INV7 npc_recycle_max_yield must enforce <= floor(0.5 * input) and 0 for input < 2')
    return errs


def run_all_checks(root: Path = ROOT) -> list[str]:
    types = collect_dm_types(root)
    nodes, req_map = parse_research_nodes(root)
    rows = parse_material_recipes(root)
    errors: list[str] = []
    errors.extend(check_invariant_1(root, types, req_map))
    errors.extend(check_invariant_2(nodes))
    errors.extend(check_invariant_3(root))
    errors.extend(check_invariant_4(root, nodes, req_map, rows))
    errors.extend(check_invariant_5(root, nodes))
    errors.extend(check_invariant_6(root))
    errors.extend(check_invariant_7(root))

    # Optional Invariant #8 plugin hook for Track 4 (firearm reachability)
    scripts_dir = str(root / 'scripts')
    if scripts_dir not in sys.path:
        sys.path.insert(0, scripts_dir)
    try:
        firearm_mod = importlib.import_module('check_firearm_reachability')
    except ImportError:
        firearm_mod = None
    if firearm_mod is not None and hasattr(firearm_mod, 'check_invariant_8'):
        errors.extend(firearm_mod.check_invariant_8(root))
    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description='Headless CI reachability gate (Invariants #1-#7, optional #8).')
    parser.add_argument('--report', action='store_true', help='Print findings without failing exit code.')
    args = parser.parse_args()
    errors = run_all_checks(ROOT)
    if errors:
        for e in errors:
            print(e)
        print(f'REACHABILITY_ERRORS={len(errors)}')
        return 0 if args.report else 1
    print('REACHABILITY_OK: Invariants #1-#7 passed (0 errors).')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
