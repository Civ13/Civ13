#!/usr/bin/env python3
"""Canonical DM -> JSON design schema exporter for Civ13 planners.

Parses DM planner tables, defines, part books, design marks, and modular
blueprint/component definitions across all 14 ship_draught planner kinds plus
C13GUN/1 gun blueprints, modular furniture, and modular computers.

Outputs a deterministic JSON schema (tools/design_schemas.json by default) so
TGUI DesignPlanner, tools/room-planner, tools/design-planner, and
tools/discord_activity stay synced with DM.

Usage:
    py -3 tools/export_design_schemas.py              # generate tools/design_schemas.json
    py -3 tools/export_design_schemas.py --check      # verify committed JSON matches DM
"""
from __future__ import annotations

import argparse
import difflib
import json
import re
import sys
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_OUTPUT = ROOT / "tools" / "design_schemas.json"

VIEWPORT_BY_KIND = {
    "SHIP": "grid",
    "SUB": "grid",
    "CAR": "grid",
    "AIR": "grid",
    "RAIL": "grid",
    "HOUSE": "grid",
    "STATION": "grid",
    "CRAFT": "grid",
    "SEABASE": "grid",
    "TRAIN": "consist",
    "ROCKET": "stack",
    "MECH": "graph",
    "WATER": "route",
    "HARBOR": "route",
    "GUN": "slots",
    "FURNITURE": "slots",
    "COMPUTER": "slots",
}


def read_text(rel: str, root: Path = ROOT) -> str:
    return (root / rel).read_text(encoding="utf-8", errors="replace")


def strip_dm_comments(text: str) -> str:
    """Strip // line comments while preserving string literals."""
    out_lines: list[str] = []
    for line in text.splitlines():
        in_str = False
        escaped = False
        cut = len(line)
        i = 0
        while i < len(line):
            ch = line[i]
            if in_str:
                if escaped:
                    escaped = False
                elif ch == "\\":
                    escaped = True
                elif ch == '"':
                    in_str = False
            else:
                if ch == '"':
                    in_str = True
                elif ch == "/" and i + 1 < len(line) and line[i + 1] == "/":
                    cut = i
                    break
            i += 1
        out_lines.append(line[:cut])
    return "\n".join(out_lines)


def load_defines(root: Path = ROOT) -> dict[str, Any]:
    """Load #define constants from code/__defines and planner sources."""
    define_files = [
        "code/__defines/design_checks.dm",
        "code/__defines/naval.dm",
        "code/__defines/space.dm",
        "code/__defines/house_plans.dm",
        "code/__defines/contraption_plans.dm",
        "code/__defines/waterworks_plans.dm",
        "code/__defines/trains.dm",
        "code/__defines/computers.dm",
        "code/modules/naval/ship_draught.dm",
        "code/modules/naval/sub_draught.dm",
        "code/modules/craft/vehicle_draught.dm",
        "code/modules/naval/air_draught.dm",
        "code/modules/1713/train_draught.dm",
        "code/modules/1713/rail_plan.dm",
        "code/modules/naval/harbor_planner.dm",
        "code/game/objects/house_plan.dm",
        "code/modules/1713/contraption_plan.dm",
        "code/modules/1713/waterworks_plan.dm",
        "code/modules/space/rocket_plan.dm",
        "code/modules/space/station_plan.dm",
        "code/modules/space/spacecraft_plan.dm",
        "code/modules/space/seabase_plan.dm",
        "code/modules/1713/gunsmithing/gun_design_code.dm",
    ]
    # Also scan code/__defines/building* or structures if present for BUILDING_TIER_*
    for extra in sorted((root / "code" / "__defines").glob("*.dm")):
        rel = extra.relative_to(root).as_posix()
        if rel not in define_files:
            define_files.append(rel)

    raw_defs: dict[str, str] = {}
    define_re = re.compile(r"^#define\s+([A-Z][A-Z0-9_]*)\s+(.+?)\s*$")
    for rel in define_files:
        path = root / rel
        if not path.is_file():
            continue
        cleaned = strip_dm_comments(path.read_text(encoding="utf-8", errors="replace"))
        for line in cleaned.splitlines():
            m = define_re.match(line.strip())
            if m and not line.strip().startswith("#define " + m.group(1) + "("):
                raw_defs[m.group(1)] = m.group(2).strip()

    resolved: dict[str, Any] = {
        "TRUE": True,
        "FALSE": False,
        "null": None,
        "NORTH": 1,
        "SOUTH": 2,
        "EAST": 4,
        "WEST": 8,
    }
    for _ in range(4):
        for name, expr in raw_defs.items():
            if name in resolved:
                continue
            val = parse_scalar(expr, resolved)
            if val is not _UNRESOLVED:
                resolved[name] = val
    return resolved


_UNRESOLVED = object()


def parse_scalar(expr: str, defines: dict[str, Any]) -> Any:
    text = expr.strip()
    if not text:
        return None
    if len(text) >= 2 and text[0] == '"' and text[-1] == '"':
        return _unescape_dm_string(text[1:-1], defines)
    if len(text) >= 2 and text[0] == "'" and text[-1] == "'":
        return text[1:-1]
    if text in defines:
        return defines[text]
    if text.startswith("/"):
        return text
    if re.fullmatch(r"-?\d+", text):
        return int(text)
    if re.fullmatch(r"-?\d+\.\d+", text):
        return float(text)
    return _UNRESOLVED


def _unescape_dm_string(raw: str, defines: dict[str, Any]) -> str:
    def repl(match: re.Match[str]) -> str:
        name = match.group(1)
        val = defines.get(name)
        return str(val) if val is not None else match.group(0)

    text = re.sub(r"\[([A-Z][A-Z0-9_]*)\]", repl, raw)
    return text.replace(r"\"", '"').replace(r"\\", "\\")


class _DmListParser:
    """Minimal recursive-descent parser for DM list(...) literal expressions."""

    def __init__(self, text: str, defines: dict[str, Any]):
        self.text = text
        self.n = len(text)
        self.pos = 0
        self.defines = defines

    def skip_ws(self) -> None:
        while self.pos < self.n and self.text[self.pos] in " \t\r\n":
            self.pos += 1

    def peek(self) -> str:
        self.skip_ws()
        return self.text[self.pos] if self.pos < self.n else ""

    def parse_value(self) -> Any:
        self.skip_ws()
        if self.pos >= self.n:
            return None
        ch = self.text[self.pos]
        if ch == '"':
            return self.parse_string()
        if ch == "'":
            return self.parse_file_ref()
        if self.text.startswith("list(", self.pos):
            return self.parse_list()
        if ch == "/":
            return self.parse_path()
        return self.parse_atom()

    def parse_string(self) -> str:
        self.pos += 1  # skip opening "
        buf: list[str] = []
        while self.pos < self.n:
            ch = self.text[self.pos]
            if ch == "\\" and self.pos + 1 < self.n:
                nxt = self.text[self.pos + 1]
                buf.append('"' if nxt == '"' else "\\" if nxt == "\\" else nxt)
                self.pos += 2
                continue
            if ch == '"':
                self.pos += 1
                break
            buf.append(ch)
            self.pos += 1
        return _unescape_dm_string("".join(buf), self.defines)

    def parse_file_ref(self) -> str:
        self.pos += 1
        start = self.pos
        while self.pos < self.n and self.text[self.pos] != "'":
            self.pos += 1
        val = self.text[start : self.pos]
        if self.pos < self.n:
            self.pos += 1
        return val

    def parse_path(self) -> str:
        start = self.pos
        while self.pos < self.n and (self.text[self.pos].isalnum() or self.text[self.pos] in "/_"):
            self.pos += 1
        return self.text[start : self.pos]

    def parse_atom(self) -> Any:
        start = self.pos
        depth = 0
        while self.pos < self.n:
            ch = self.text[self.pos]
            if ch == "(":
                depth += 1
            elif ch == ")":
                if depth == 0:
                    break
                depth -= 1
            elif depth == 0 and ch in ",=":
                break
            self.pos += 1
        token = self.text[start : self.pos].strip()
        val = parse_scalar(token, self.defines)
        return token if val is _UNRESOLVED else val

    def parse_list(self) -> Any:
        assert self.text.startswith("list(", self.pos)
        self.pos += 5
        entries: list[tuple[bool, Any, Any]] = []
        while True:
            self.skip_ws()
            if self.pos >= self.n:
                break
            if self.text[self.pos] == ")":
                self.pos += 1
                break
            if self.text[self.pos] == ",":
                self.pos += 1
                continue
            item = self.parse_value()
            self.skip_ws()
            if self.pos < self.n and self.text[self.pos] == "=":
                self.pos += 1
                val = self.parse_value()
                entries.append((True, item, val))
            else:
                entries.append((False, None, item))
            self.skip_ws()
            if self.pos < self.n and self.text[self.pos] == ",":
                self.pos += 1
        if any(is_kv for is_kv, _, _ in entries):
            out: dict[str, Any] = {}
            for is_kv, k, v in entries:
                if is_kv:
                    out[str(k)] = v
                else:
                    out[str(v)] = True
            return out
        return [v for _, _, v in entries]


def extract_list_after(source: str, anchor: str, defines: dict[str, Any]) -> Any:
    """Find the first `list(...)` after `anchor` in `source` and parse it."""
    cleaned = strip_dm_comments(source)
    idx = cleaned.find(anchor)
    if idx < 0:
        raise ValueError(f"Anchor not found: {anchor}")
    start = cleaned.find("list(", idx + len(anchor))
    if start < 0:
        raise ValueError(f"list( not found after: {anchor}")
    parser = _DmListParser(cleaned[start:], defines)
    return parser.parse_list()


def extract_proc_body(source: str, proc_header: str) -> str:
    """Return indented body of a DM proc starting at proc_header."""
    idx = source.find(proc_header)
    if idx < 0:
        return ""
    rest = source[idx + len(proc_header) :]
    lines: list[str] = []
    for line in rest.splitlines()[1:]:
        if line and not line[0].isspace() and not line.startswith("//"):
            break
        lines.append(line)
    return "\n".join(lines)


def extract_part_book(source: str, kind: str, defines: dict[str, Any]) -> dict[str, dict[str, str]]:
    header = f"/datum/design_part_book/{kind}/entries()"
    body = extract_proc_body(source, header)
    if not body:
        return {}
    cleaned = strip_dm_comments(body)
    start = cleaned.find("list(")
    if start < 0:
        return {}
    parsed = _DmListParser(cleaned[start:], defines).parse_list()
    if not isinstance(parsed, dict):
        return {}
    out: dict[str, dict[str, str]] = {}
    for key, val in parsed.items():
        if isinstance(val, dict) and any(k in val for k in ("what", "use", "how")):
            out[str(key)] = {
                "what": str(val.get("what", "")),
                "use": str(val.get("use", "")),
                "how": str(val.get("how", "")),
            }
    return out


def extract_design_marks(root: Path = ROOT) -> list[dict[str, Any]]:
    source = strip_dm_comments(read_text("code/modules/craft/design_marks.dm", root))
    defines = load_defines(root)
    marks: list[dict[str, Any]] = []
    block_re = re.compile(r"^/datum/design_mark/(\w+)\s*$", re.M)
    matches = list(block_re.finditer(source))
    for i, m in enumerate(matches):
        start = m.end()
        end = matches[i + 1].start() if i + 1 < len(matches) else len(source)
        body = source[start:end]
        mark_id = re.search(r'^\tid\s*=\s*"([^"]+)"', body, re.M)
        mark_name = re.search(r'^\tname\s*=\s*"([^"]+)"', body, re.M)
        mark_order = re.search(r"^\torder\s*=\s*(\d+)", body, re.M)
        if mark_id:
            marks.append(
                {
                    "id": mark_id.group(1),
                    "name": mark_name.group(1) if mark_name else mark_id.group(1),
                    "order": int(mark_order.group(1)) if mark_order else 50,
                }
            )
    marks.sort(key=lambda item: (item["order"], item["id"]))
    return marks


def extract_example_names(source: str, proc_name: str) -> list[str]:
    body = extract_proc_body(source, f"/proc/{proc_name}()")
    if not body:
        return []
    names: list[str] = []
    for pattern in (
        r'\.name\s*=\s*"([^"]+)"',
        r'_from_rows\(\s*"([^"]+)"',
        r'_from_decks\(\s*"([^"]+)"',
        r'_from_layout\([^,]+,\s*"([^"]+)"',
        r'_make\(\s*"([^"]+)"',
        r'list\(\s*"name"\s*=\s*"([^"]+)"',
        r'_example\(\s*"([^"]+)"',
    ):
        for found in re.findall(pattern, body):
            if found not in names:
                names.append(found)
    return names


def extract_subtypes(sources: list[str], base_path: str, defines: dict[str, Any]) -> list[dict[str, Any]]:
    """Extract DM type definitions inheriting from base_path with simple scalar/list vars."""
    header_re = re.compile(rf"^({re.escape(base_path)}(?:/[\w]+)*)\s*$", re.M)
    by_path: dict[str, dict[str, Any]] = {}
    order: list[str] = []

    for raw in sources:
        cleaned = strip_dm_comments(raw)
        lines = cleaned.splitlines()
        cur_path: str | None = None
        for line in lines:
            if line and not line[0].isspace():
                m = header_re.match(line.strip())
                if m and "/proc/" not in line and "/var/" not in line:
                    cur_path = m.group(1)
                    if cur_path not in by_path:
                        by_path[cur_path] = {"path": cur_path}
                        order.append(cur_path)
                else:
                    cur_path = None
                continue
            if cur_path and line.startswith("\t") and not line.startswith("\t\t"):
                stripped = line.strip()
                if stripped.startswith("var/"):
                    stripped = re.sub(r"^var/(?:tmp/)?(?:list/)?", "", stripped)
                if "=" in stripped and not stripped.startswith(("if ", "for ", "return", "switch")):
                    k, v_expr = stripped.split("=", 1)
                    key = k.strip()
                    if not re.fullmatch(r"[a-zA-Z_]\w*", key):
                        continue
                    v_expr = v_expr.strip()
                    if v_expr.startswith("list("):
                        val = _DmListParser(v_expr, defines).parse_list()
                    else:
                        parsed = parse_scalar(v_expr, defines)
                        val = None if parsed is _UNRESOLVED else parsed
                    if val is not None:
                        by_path[cur_path][key] = val

    # Inherit properties down the path hierarchy
    resolved: list[dict[str, Any]] = []
    for path in order:
        merged: dict[str, Any] = {}
        parts = path.split("/")[1:]
        for depth in range(1, len(parts) + 1):
            ancestor = "/" + "/".join(parts[:depth])
            if ancestor in by_path:
                merged.update(by_path[ancestor])
        merged["path"] = path
        resolved.append(merged)
    return resolved


def build_gun_domain(root: Path, defines: dict[str, Any]) -> dict[str, Any]:
    gunsmith = read_text("code/modules/1713/gunsmithing/gunsmith.dm", root)
    blueprint_src = read_text("code/modules/1713/blueprint.dm", root)
    opts_body = strip_dm_comments(extract_proc_body(gunsmith, "/obj/structure/gunbench/proc/design_options(stage, band)"))

    # Extract stock, receiver, feeding, and barrel options across bands 5..7
    stocks: list[dict[str, Any]] = []
    for key, label in re.findall(r'"([^"]+)"\]?\s*=\s*"([^"]*\(\d+\s+(?:wood|steel)\))"', opts_body):
        if "Barrel" in key:
            continue
        cost_m = re.search(r"\((\d+)\s+(wood|steel)\)", label)
        entry = {"key": key, "name": key, "slot": "stock"}
        if cost_m:
            entry["cost"] = {cost_m.group(2): int(cost_m.group(1))}
        if entry not in stocks:
            stocks.append(entry)

    barrels: list[dict[str, Any]] = []
    for key, label in re.findall(r'"([^"]+Barrel)"\]?\s*=\s*"([^"]+)"', opts_body):
        cost_m = re.search(r"\((\d+)\s+(wood|steel)\)", label)
        entry = {"key": key, "name": key, "slot": "barrel"}
        if cost_m:
            entry["cost"] = {cost_m.group(2): int(cost_m.group(1))}
        if entry not in barrels:
            barrels.append(entry)

    receivers: list[str] = []
    for m in re.finditer(r"receivers\s*=\s*list\(", opts_body):
        parsed = _DmListParser(opts_body[m.start() + m.group(0).index("list(") :], defines).parse_list()
        if isinstance(parsed, list):
            for item in parsed:
                if isinstance(item, str) and item not in receivers:
                    receivers.append(item)

    feedings: list[str] = []
    for m in re.finditer(r"feeding_opts\s*=\s*list\(", opts_body):
        parsed = _DmListParser(opts_body[m.start() + m.group(0).index("list(") :], defines).parse_list()
        if isinstance(parsed, list):
            for item in parsed:
                if isinstance(item, str) and item not in feedings:
                    feedings.append(item)

    presets_raw = extract_subtypes([blueprint_src], "/obj/item/blueprint/gun", defines)
    examples = [
        {
            "id": p["path"].rsplit("/", 1)[-1],
            "name": p.get("custom_name") or p.get("name"),
            "stock": p.get("stock_type"),
            "receiver": p.get("receiver_type"),
            "feeding": p.get("feeding_type"),
            "barrel": p.get("barrel_type"),
            "caliber": p.get("caliber"),
            "look": p.get("override_sprite"),
            "cost": {"wood": p.get("cost_wood", 0), "steel": p.get("cost_steel", 0)},
        }
        for p in presets_raw
        if p["path"] != "/obj/item/blueprint/gun"
    ]

    return {
        "kind": "GUN",
        "name": "gun blueprint",
        "title": "Gun blueprint",
        "viewport": "slots",
        "code_prefix": "C13GUN/1",
        "code_max": defines.get("GUN_CODE_MAX", 240),
        "constraints": {
            "field_max": defines.get("GUN_CODE_FIELD_MAX", 40),
            "tech_bands": [5, 6, 7],
            "required_slots": ["stock", "receiver", "feeding", "barrel", "caliber"],
        },
        "catalog": {
            "slots": [
                {"id": "stock", "label": "Stock", "slot_type": "stock", "required": True},
                {"id": "receiver", "label": "Receiver", "slot_type": "receiver", "required": True},
                {"id": "feeding", "label": "Feeding system", "slot_type": "feeding", "required": True},
                {"id": "barrel", "label": "Barrel", "slot_type": "barrel", "required": True},
                {"id": "caliber", "label": "Caliber", "slot_type": "caliber", "required": True},
                {"id": "look", "label": "Look / Appearance", "slot_type": "look", "required": False},
            ],
            "stocks": stocks,
            "receivers": [{"key": r, "name": r, "slot": "receiver"} for r in receivers],
            "feedings": [{"key": f, "name": f, "slot": "feeding"} for f in feedings],
            "barrels": barrels,
        },
        "help": {},
        "examples": examples,
    }


def build_furniture_domain(root: Path, defines: dict[str, Any]) -> dict[str, Any]:
    src = strip_dm_comments(read_text("code/modules/1713/modular_furniture.dm", root))
    shapes = [
        {"key": shape, "name": shape, "path": path, "slot": "frame"}
        for shape, path in re.findall(r'if\s*\("([^"]+)"\)\s*return\s*(/[\w/]+)', extract_proc_body(src, "/proc/furniture_project_body(shape)"))
    ]
    finishes = [
        {"id": finish, "name": finish, "color": color}
        for finish, color in re.findall(r'if\s*\("([^"]+)"\)\s*return\s*"(#[0-9a-fA-F]+)"', extract_proc_body(src, "/proc/furniture_finish_color(finish)"))
    ]
    return {
        "kind": "FURNITURE",
        "name": "modular furniture",
        "title": "Furniture project",
        "viewport": "slots",
        "code_prefix": "C13FURN/1",
        "code_max": 240,
        "constraints": {
            "research_node": "basic_furniture",
            "upholstery_materials": ["cloth", "woolcloth", "leather"],
        },
        "catalog": {
            "slots": [
                {"id": "frame", "label": "Frame", "slot_type": "frame", "required": True},
                {"id": "finish", "label": "Wood finish", "slot_type": "finish", "required": True},
                {"id": "upholstery_a", "label": "Primary upholstery", "slot_type": "upholstery", "required": False},
                {"id": "upholstery_b", "label": "Secondary upholstery", "slot_type": "upholstery", "required": False},
            ],
            "shapes": shapes,
            "finishes": finishes,
        },
        "help": {},
        "examples": [s["name"] for s in shapes],
    }


def build_computer_domain(root: Path, defines: dict[str, Any]) -> dict[str, Any]:
    comp_dir = root / "code" / "modules" / "1713" / "computers" / "modular"
    sources = [p.read_text(encoding="utf-8", errors="replace") for p in sorted(comp_dir.glob("*.dm"))]

    chassis_src = read_text("code/modules/1713/computers/modular/chassis.dm", root)
    label_body = strip_dm_comments(extract_proc_body(chassis_src, "/obj/structure/modular_computer/proc/slot_label(slot)"))
    slot_labels: dict[str, str] = {}
    for sym, label in re.findall(r'if\s*\((COMPUTER_SLOT_\w+)\)\s*\n\s*return\s*"([^"]+)"', label_body):
        slot_id = str(defines.get(sym, sym))
        slot_labels[slot_id] = label

    slot_defs = []
    for sym in sorted(k for k in defines if k.startswith("COMPUTER_SLOT_")):
        slot_id = str(defines[sym])
        slot_defs.append(
            {
                "id": slot_id,
                "label": slot_labels.get(slot_id, slot_id.title()),
                "slot_type": slot_id,
                "required": slot_id == "cpu",
            }
        )

    modules_raw = extract_subtypes(sources, "/obj/item/computer_module", defines)
    modules = []
    for mod in modules_raw:
        if mod["path"] == "/obj/item/computer_module":
            continue
        modules.append(
            {
                "key": mod["path"].rsplit("/", 1)[-1],
                "path": mod["path"],
                "name": mod.get("name", ""),
                "desc": mod.get("desc", ""),
                "slot": mod.get("slot"),
                "tier": mod.get("tier", 1),
                "age": mod.get("module_age", 7),
                "capabilities": mod.get("capabilities") or [],
                "capacity_kb": mod.get("capacity_kb", 0),
            }
        )

    chassis_raw = extract_subtypes(sources, "/obj/structure/modular_computer", defines)
    chassis_list = [
        {
            "key": c["path"].rsplit("/", 1)[-1],
            "path": c["path"],
            "name": c.get("name", ""),
            "os_id": c.get("os_id", ""),
            "age": c.get("chassis_age", 7),
            "portable": bool(c.get("portable", False)),
            "power_needed": c.get("powerneeded", 0),
        }
        for c in chassis_raw
    ]

    return {
        "kind": "COMPUTER",
        "name": "modular computer",
        "title": "Modular computer",
        "viewport": "slots",
        "code_prefix": "C13COMP/1",
        "code_max": 512,
        "constraints": {
            "capabilities": sorted(str(defines[k]) for k in defines if k.startswith("COMPUTER_CAP_")),
            "file_max_chars": defines.get("COMPUTER_FILE_MAX_CHARS", 2500),
            "files_per_medium": defines.get("COMPUTER_FILES_PER_MEDIUM", 40),
        },
        "catalog": {
            "slots": slot_defs,
            "chassis": chassis_list,
            "modules": modules,
        },
        "help": {},
        "examples": [c["name"] for c in chassis_list if c["name"]],
    }


def export_schemas(root: Path = ROOT) -> dict[str, Any]:
    defines = load_defines(root)
    marks = extract_design_marks(root)

    kinds_src = read_text("code/modules/naval/draught_kinds.dm", root)
    kinds_table = extract_list_after(kinds_src, "/proc/draught_kinds_list()", defines)

    # Read DM planner sources once
    ship_src = read_text("code/modules/naval/ship_draught.dm", root)
    ship_designer_src = read_text("code/modules/naval/ship_designer.dm", root)
    ship_help_src = read_text("code/modules/naval/draught_part_help.dm", root)
    sub_src = read_text("code/modules/naval/sub_draught.dm", root)
    car_src = read_text("code/modules/craft/vehicle_draught.dm", root)
    car_checks_src = read_text("code/modules/craft/vehicle_draught_checks.dm", root)
    air_src = read_text("code/modules/naval/air_draught.dm", root)
    air_checks_src = read_text("code/modules/naval/air_draught_checks.dm", root)
    train_src = read_text("code/modules/1713/train_draught.dm", root)
    train_checks_src = read_text("code/modules/1713/train_draught_checks.dm", root)
    rail_src = read_text("code/modules/1713/rail_plan.dm", root)
    harbor_src = read_text("code/modules/naval/harbor_planner.dm", root)
    house_src = read_text("code/game/objects/house_plan.dm", root)
    house_checks_src = read_text("code/game/objects/house_plan_checks.dm", root)
    mech_src = read_text("code/modules/1713/contraption_plan.dm", root)
    water_src = read_text("code/modules/1713/waterworks_plan.dm", root)
    rocket_src = read_text("code/modules/space/rocket_plan.dm", root)
    craft_src = read_text("code/modules/space/spacecraft_plan.dm", root)
    craft_checks_src = read_text("code/modules/space/spacecraft_plan_checks.dm", root)
    station_src = read_text("code/modules/space/station_plan.dm", root)
    station_checks_src = read_text("code/modules/space/station_plan_checks.dm", root)
    seabase_src = read_text("code/modules/space/seabase_plan.dm", root)
    seabase_checks_src = read_text("code/modules/space/seabase_plan_checks.dm", root)

    vehicle_engines = extract_list_after(car_src, "/proc/vehicle_draught_engines_table()", defines)

    # Annotate house pieces & furniture with canonical design_marks (solid -> ["blocks"])
    house_pieces = extract_list_after(house_src, "/proc/house_plan_pieces()", defines)
    for row in house_pieces.values():
        if isinstance(row, dict):
            row["marks"] = ["blocks"] if row.get("solid") else []
    house_furniture = extract_list_after(house_src, "/proc/house_plan_furniture()", defines)
    for row in house_furniture.values():
        if isinstance(row, dict):
            row["marks"] = ["blocks"] if row.get("solid") else []

    train_floors = extract_list_after(train_src, "/proc/train_draught_floors()", defines)
    train_roofs = extract_list_after(train_src, "/proc/train_draught_roofs()", defines)
    train_edges = extract_list_after(train_src, "/proc/train_draught_edges()", defines)
    train_fittings = extract_list_after(train_src, "/proc/train_draught_fittings()", defines)
    train_help: dict[str, dict[str, str]] = {
        "custom": {
            "what": "A car drawn on the sheet: three tiles wide and four (four-wheel) or eight (bogie) long.",
            "use": "Any car the stock kinds do not cover: lay its floor, put a roof over it, draw sides, ends and fittings.",
            "how": "The rail works builds it for its frame (12 iron, or 22 for a bogie car) and what is drawn on it.",
        },
        "x": {
            "what": "The eraser.",
            "use": "Clears a side, an end or a fitting off a drawn car.",
            "how": "Click what to clear.",
        },
    }
    for prefix, tbl in (("floor_", train_floors), ("roof_", train_roofs), ("edge_", train_edges), ("fit_", train_fittings)):
        for k, row in tbl.items():
            if isinstance(row, dict):
                train_help[f"{prefix}{k}"] = {
                    "what": f"{str(row.get('name', k)).capitalize()}.",
                    "use": str(row.get("use", "")),
                    "how": str(row.get("how", "")),
                }

    rocket_pieces = extract_list_after(rocket_src, "/proc/rocket_plan_pieces()", defines)
    rocket_help: dict[str, dict[str, str]] = {}
    for k, row in rocket_pieces.items():
        if isinstance(row, dict):
            rocket_help[k] = {
                "what": f"The {row.get('name', k)} ({row.get('dry', 0)} t dry).",
                "use": str(row.get("what", "")),
                "how": "One section of the stack." if row.get("height") else "A fitting: it takes no section.",
            }
    rocket_help["B"] = {
        "what": "Strap-on solid boosters, in pairs up to six.",
        "use": "They burn beside the first stage and drop when empty.",
        "how": f"Set the count on the sheet. Built for {defines.get('ROCKET_BOOSTER_STEEL', 15)} steel each.",
    }
    rocket_help["x"] = {
        "what": "The eraser.",
        "use": "Removes a piece from the stack.",
        "how": "Click a piece. Undo brings it back.",
    }

    domain_builders: dict[str, dict[str, Any]] = {
        "SHIP": {
            "constraints": {
                "side": defines.get("SHIP_DRAUGHT_SIDE", 40),
                "max_tiles": defines.get("SHIP_DRAUGHT_MAX_TILES", 200),
                "max_deck": defines.get("SHIP_DRAUGHT_MAX_DECK", 300),
                "burden_per_tile": defines.get("DRAUGHT_BURDEN_PER_TILE", 0.5),
                "ballast_per_mast": defines.get("DRAUGHT_BALLAST_PER_MAST", 0.05),
            },
            "catalog": {
                "floors": extract_list_after(ship_src, "/proc/ship_draught_floors()", defines),
                "pieces": extract_list_after(ship_src, "/proc/ship_draught_pieces()", defines),
                "decks": extract_list_after(ship_src, "/proc/ship_draught_decks_table()", defines),
            },
            "help": extract_part_book(ship_help_src, "ship", defines),
            "examples": extract_example_names(ship_designer_src, "ship_draught_examples"),
        },
        "SUB": {
            "constraints": {
                "beam": defines.get("SUB_DRAUGHT_BEAM", 3),
                "min_length": defines.get("SUB_DRAUGHT_MIN_LENGTH", 4),
                "max_length": defines.get("SUB_DRAUGHT_MAX_LENGTH", 7),
                "section_steel": defines.get("SUB_DRAUGHT_SECTION_STEEL", 6),
                "fixed_cost": extract_list_after(sub_src, "var/global/list/sub_draught_fixed_cost =", defines),
            },
            "catalog": {
                "frames": extract_list_after(sub_src, "var/global/list/sub_draught_frames =", defines),
                "fittings": extract_list_after(sub_src, "/proc/sub_draught_fittings_table()", defines),
                "walls": extract_list_after(sub_src, "var/global/list/sub_draught_walls =", defines),
            },
            "help": extract_part_book(ship_help_src, "sub", defines),
            "examples": extract_example_names(sub_src, "sub_draught_examples"),
        },
        "CAR": {
            "constraints": {
                "min_size": defines.get("VEHICLE_DRAUGHT_MIN", 2),
                "max_size": defines.get("VEHICLE_DRAUGHT_MAX", 5),
                "crew_weight": defines.get("VEHICLE_DRAUGHT_CREW_WEIGHT", 40),
            },
            "catalog": {
                "axes": extract_list_after(car_src, "/proc/vehicle_draught_axes_table()", defines),
                "frames": extract_list_after(car_src, "/proc/vehicle_draught_frames_table()", defines),
                "movers": extract_list_after(car_src, "/proc/vehicle_draught_movers_table()", defines),
                "parts": extract_list_after(car_src, "/proc/vehicle_draught_parts_table()", defines),
                "engines": vehicle_engines,
            },
            "help": extract_part_book(car_checks_src, "vehicle_sheet", defines),
            "examples": extract_example_names(car_src, "vehicle_draught_examples"),
        },
        "AIR": {
            "constraints": {
                "min_size": defines.get("AIR_DRAUGHT_MIN", 2),
                "max_size": defines.get("AIR_DRAUGHT_MAX", 12),
                "max_deck": defines.get("AIR_DRAUGHT_MAX_DECK", 60),
                "cell_gas": defines.get("AIR_DRAUGHT_CELL_GAS", 60),
            },
            "catalog": {
                "decks": extract_list_after(air_src, "/proc/air_draught_decks()", defines),
                "cells": extract_list_after(air_src, "/proc/air_draught_cells()", defines),
                "parts": extract_list_after(air_src, "/proc/air_draught_parts()", defines),
                "engines": vehicle_engines,
            },
            "help": extract_part_book(air_checks_src, "air_sheet", defines),
            "examples": extract_example_names(air_src, "air_draught_examples"),
        },
        "TRAIN": {
            "constraints": {
                "max_cars": defines.get("TRAIN_DRAUGHT_MAX_CARS", 16),
                "max_tiles": defines.get("TRAIN_DRAUGHT_MAX_TILES", 120),
                "custom_width": 3,
                "custom_lengths": [4, 8],
            },
            "catalog": {
                "stock": extract_list_after(train_src, "/proc/train_draught_stock()", defines),
                "floors": train_floors,
                "roofs": train_roofs,
                "edges": train_edges,
                "fittings": train_fittings,
            },
            "help": train_help,
            "examples": extract_example_names(train_src, "train_draught_examples"),
        },
        "RAIL": {
            "constraints": {
                "side": defines.get("RAIL_PLAN_SIDE", 40),
                "arc_radii": [4, 8],
            },
            "catalog": {
                "tools": {
                    "track": {"name": "rail track", "role": "track"},
                    "curve_4": {"name": "radius 4 curve", "role": "curve", "radius": 4},
                    "curve_8": {"name": "radius 8 curve", "role": "curve", "radius": 8},
                },
            },
            "help": {},
            "examples": [],
        },
        "HARBOR": {
            "constraints": {
                "pier_length_range": [1, 12],
                "dock_length_range": [4, 24],
                "dock_widths": [3, 5, 7, 9, 11],
                "boathouse_size": [7, 7],
                "hulls": ["schooner", "freighter"],
            },
            "catalog": {
                "parts": extract_list_after(harbor_src, "/proc/harbor_parts()", defines),
            },
            "help": extract_part_book(harbor_src, "harbor", defines),
            "examples": [],
        },
        "HOUSE": {
            "constraints": {
                "side": defines.get("HOUSE_PLAN_SIDE", 20),
                "storeys": defines.get("HOUSE_PLAN_STOREYS", 6),
                "notes_max": defines.get("HOUSE_PLAN_NOTES_MAX", 12),
                "note_length": defines.get("HOUSE_PLAN_NOTE_LENGTH", 80),
                "soft_storeys": defines.get("HOUSE_PLAN_SOFT_STOREYS", 2),
            },
            "catalog": {
                "pieces": house_pieces,
                "floors": extract_list_after(house_src, "/proc/house_plan_floors()", defines),
                "roofs": extract_list_after(house_src, "/proc/house_plan_roofs()", defines),
                "furniture": house_furniture,
            },
            "help": extract_part_book(house_checks_src, "house_plan", defines),
            "examples": extract_example_names(house_src, "house_plan_examples"),
        },
        "MECH": {
            "constraints": {
                "side": defines.get("CONTRAPTION_PLAN_SIDE", 12),
                "max_parts": defines.get("CONTRAPTION_PLAN_PARTS", 24),
                "max_cords": defines.get("CONTRAPTION_PLAN_CORDS", 32),
                "cord_reach": defines.get("CONTRAPTION_CORD_REACH", 7),
                "trigger_cords": defines.get("CONTRAPTION_TRIGGER_CORDS", 4),
                "winch_reach": defines.get("CONTRAPTION_WINCH_REACH", 2),
            },
            "catalog": {
                "parts": extract_list_after(mech_src, "/proc/contraption_plan_parts_table()", defines),
            },
            "help": {
                k: {"what": v.get("name", ""), "use": v.get("role", ""), "how": v.get("how", "")}
                for k, v in extract_list_after(mech_src, "/proc/contraption_plan_parts_table()", defines).items()
            },
            "examples": [],
        },
        "WATER": {
            "constraints": {
                "side": defines.get("WATERWORKS_SIDE", 7),
                "limit": defines.get("WATERWORKS_LIMIT", 24),
                "modes": {"A": "Aqueduct", "S": "Sewer"},
            },
            "catalog": {
                "parts": extract_list_after(water_src, "/proc/waterworks_plan_parts_table()", defines),
            },
            "help": {
                k: {
                    "what": v.get("name", ""),
                    "use": v.get("use", ""),
                    "how": f"{v.get('units', 0)} {v.get('stock', '')} ({v.get('research', '')}).",
                }
                for k, v in extract_list_after(water_src, "/proc/waterworks_plan_parts_table()", defines).items()
            },
            "examples": [],
        },
        "ROCKET": {
            "constraints": {
                "max_pieces": defines.get("ROCKET_PLAN_MAX_PIECES", 20),
                "max_sections": defines.get("ROCKET_PLAN_MAX_SECTIONS", 16),
                "storey_sections": defines.get("ROCKET_STOREY_SECTIONS", 4),
                "booster_options": [0, 2, 4, 6],
                "gravity": defines.get("ROCKET_G", 9.81),
                "liftoff_twr": defines.get("ROCKET_LIFTOFF_TWR", 1.2),
                "upper_twr": defines.get("ROCKET_UPPER_TWR", 0.3),
                "flyback_age": defines.get("ROCKET_FLYBACK_AGE", 8),
            },
            "catalog": {
                "pieces": rocket_pieces,
                "frames": extract_list_after(rocket_src, "/proc/rocket_plan_frames()", defines),
                "legs": extract_list_after(rocket_src, "/proc/rocket_plan_leg_table()", defines),
            },
            "help": rocket_help,
            "examples": extract_example_names(rocket_src, "rocket_plan_examples"),
        },
        "CRAFT": {
            "constraints": {
                "side": defines.get("SPACECRAFT_PLAN_SIDE", 5),
                "max_decks": defines.get("SPACECRAFT_MAX_DECKS", 4),
                "max_modules_per_deck": defines.get("SPACECRAFT_MAX_MODULES", 5),
                "max_total_modules": defines.get("SPACECRAFT_MAX_TOTAL_MODULES", 12),
            },
            "catalog": {
                "pieces": extract_list_after(craft_src, "/proc/spacecraft_plan_pieces()", defines),
            },
            "help": extract_part_book(craft_checks_src, "spacecraft_plan", defines),
            "examples": extract_example_names(craft_src, "spacecraft_plan_examples"),
        },
        "STATION": {
            "constraints": {
                "side": defines.get("STATION_PLAN_SIDE", 7),
                "max_modules": defines.get("STATION_PLAN_MAX_MODULES", 12),
                "base_steel": defines.get("STATION_PLAN_BASE_STEEL", 180),
                "extra_steel": defines.get("STATION_PLAN_EXTRA_STEEL", 60),
            },
            "catalog": {
                "pieces": extract_list_after(station_src, "/proc/station_plan_pieces()", defines),
            },
            "help": extract_part_book(station_checks_src, "station_plan", defines),
            "examples": extract_example_names(station_src, "station_plan_examples"),
        },
        "SEABASE": {
            "constraints": {
                "side": defines.get("STATION_PLAN_SIDE", 7),
                "max_modules": defines.get("STATION_PLAN_MAX_MODULES", 12),
                "base_steel": defines.get("SEABASE_PLAN_BASE_STEEL", 160),
                "extra_steel": defines.get("SEABASE_PLAN_EXTRA_STEEL", 60),
                "depth_steel": defines.get("SEABASE_PLAN_DEPTH_STEEL", 20),
                "allowance": defines.get("SEABASE_PLAN_ALLOWANCE", 4),
            },
            "catalog": {
                "pieces": extract_list_after(seabase_src, "/proc/seabase_plan_pieces()", defines),
            },
            "help": extract_part_book(seabase_checks_src, "seabase_plan", defines),
            "examples": extract_example_names(seabase_src, "seabase_plan_examples"),
        },
    }

    domains: dict[str, Any] = {}
    for kind, row in kinds_table.items():
        if not isinstance(row, dict):
            continue
        extra = domain_builders.get(kind, {})
        entry: dict[str, Any] = {
            "kind": kind,
            "name": row.get("name", kind.lower()),
            "title": row.get("title", kind),
            "viewport": VIEWPORT_BY_KIND.get(kind, "grid"),
            "code_prefix": f"C13{kind}/1",
            "code_max": row.get("max", 0),
            "window": row.get("window", ""),
            "constraints": extra.get("constraints", {}),
            "catalog": extra.get("catalog", {}),
            "help": extra.get("help", {}),
            "examples": extra.get("examples", []),
        }
        if row.get("age") is not None:
            entry["min_age"] = row["age"]
        domains[kind] = entry

    domains["GUN"] = build_gun_domain(root, defines)
    domains["FURNITURE"] = build_furniture_domain(root, defines)
    domains["COMPUTER"] = build_computer_domain(root, defines)

    return {
        "schema_version": 1,
        "source": "Civ13 DM canonical planner definitions",
        "draught_kinds": list(kinds_table.keys()),
        "marks": marks,
        "domains": domains,
    }


def format_schema_json(schema: dict[str, Any]) -> str:
    return json.dumps(schema, indent=2, sort_keys=True, ensure_ascii=False) + "\n"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Export canonical Civ13 planner schemas from DM to JSON.")
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT, help="Target JSON path (default: tools/design_schemas.json)")
    parser.add_argument("--check", action="store_true", help="Exit 0 if output file matches DM, 1 if missing or drifted")
    args = parser.parse_args(argv)

    rendered = format_schema_json(export_schemas(ROOT))

    if args.check:
        if not args.output.is_file():
            sys.stderr.write(f"Schema file missing: {args.output}\nRun: py -3 tools/export_design_schemas.py\n")
            return 1
        current = args.output.read_text(encoding="utf-8")
        if current == rendered:
            print(f"OK: {args.output.relative_to(ROOT) if args.output.is_relative_to(ROOT) else args.output} matches DM ({len(rendered)} bytes)")
            return 0
        diff = list(
            difflib.unified_diff(
                current.splitlines(keepends=True),
                rendered.splitlines(keepends=True),
                fromfile=str(args.output),
                tofile="generated",
                n=2,
            )
        )
        sys.stderr.write("Schema drift detected:\n")
        sys.stderr.writelines(diff[:120])
        if len(diff) > 120:
            sys.stderr.write(f"... ({len(diff) - 120} more diff lines)\n")
        return 1

    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(rendered, encoding="utf-8", newline="\n")
    print(f"Wrote {args.output} ({len(rendered)} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
