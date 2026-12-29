"""Deterministic multi-z generator for Frontier Angel City and Forwardbase Kodai maps."""
from pathlib import Path
import re

SIZE = 64
BOOL_LITERAL_RE = re.compile(r"=\s*(TRUE|FALSE)\b")


def _key(i: int) -> str:
    return chr(97 + (i // (26 * 26))) + chr(97 + ((i // 26) % 26)) + chr(97 + (i % 26))


def build_frontier_map(kind: str) -> str:
    floor = "/turf/floor/plating/dark"
    roof = "/turf/floor/plating"
    wall = "/obj/covers/generic_wall"
    choke = "/obj/effect/frontier_titan_choke"
    area = "/area/caribbean/void"

    z1_turf = [[floor for _ in range(SIZE)] for _ in range(SIZE)]
    z2_turf = [[roof for _ in range(SIZE)] for _ in range(SIZE)]
    z1_objs: list[list[list[str]]] = [[[] for _ in range(SIZE)] for _ in range(SIZE)]
    z2_objs: list[list[list[str]]] = [[[] for _ in range(SIZE)] for _ in range(SIZE)]

    def add(objs_grid, turf_grid, x: int, y: int, *atoms: str, turf: str | None = None) -> None:
        if turf is not None:
            turf_grid[y - 1][x - 1] = turf
        cell = objs_grid[y - 1][x - 1]
        for atom in atoms:
            if atom not in cell:
                cell.append(atom)

    def add1(x: int, y: int, *atoms: str, turf: str | None = None) -> None:
        add(z1_objs, z1_turf, x, y, *atoms, turf=turf)

    def add2(x: int, y: int, *atoms: str, turf: str = roof) -> None:
        add(z2_objs, z2_turf, x, y, *atoms, turf=turf)

    # Outer perimeter walls on z1 and z2
    for n in range(1, SIZE + 1):
        for x, y in ((n, 1), (n, SIZE), (1, n), (SIZE, n)):
            add1(x, y, wall)
            add2(x, y, wall)

    # Four district buildings separated by wide 11-tile central Titan combat avenues
    # (x=27..37, y=27..37) and 8-9 tile outer flank lanes (2..9, 55..63).
    blocks = [(10, 10, 16, 16), (38, 10, 16, 16), (10, 38, 16, 16), (38, 38, 16, 16)]
    for lx, by, w, h in blocks:
        cx = lx + w // 2
        cy = by + h // 2
        # Outer walls with 1-tile infantry doorways on all four sides
        for y in range(by, by + h + 1):
            for x in range(lx, lx + w + 1):
                is_border = x in (lx, lx + w) or y in (by, by + h)
                is_door = x == cx or y == cy
                if is_border and not is_door:
                    add1(x, y, wall)
                elif is_border and is_door:
                    add1(x, y, choke)

        # Interior partition walls forming tight 1-tile Scav/Pilot stealth corridors
        # and corner vault rooms that Titans physically cannot enter.
        for dx in (4, 12):
            for dy in range(1, h):
                if dy in (2, 8, 14):
                    add1(lx + dx, by + dy, choke)
                elif dy not in (4, 12):
                    add1(lx + dx, by + dy, wall)
        for dy in (4, 12):
            for dx in range(1, w):
                if dx in (2, 8, 14):
                    add1(lx + dx, by + dy, choke)
                elif dx not in (4, 12):
                    add1(lx + dx, by + dy, wall)

        # Mark doorway thresholds just inside outer entrances as Titan-restricted too
        for tx, ty in ((lx + 1, cy), (lx + w - 1, cy), (cx, by + 1), (cx, by + h - 1)):
            add1(tx, ty, choke)

    # Destructible XCOM tactical cover barricades along wide Titan avenues
    for x in (28, 30, 34, 36):
        add1(x, 24, "/obj/structure/frontier_barricade")
        add1(x, 40, "/obj/structure/frontier_barricade/full")
    for y in (28, 36):
        add1(24, y, "/obj/structure/frontier_barricade")
        add1(40, y, "/obj/structure/frontier_barricade/full")

    if kind == "kodai":
        # Forwardbase Kodai adds fortified bunker approach baffles and rooftop sniper cover
        for x in (28, 36):
            add1(x, 18, "/obj/structure/frontier_barricade/full")
            add1(x, 46, "/obj/structure/frontier_barricade/full")
        for y in (28, 36):
            add2(22, y, "/obj/structure/frontier_barricade")
            add2(42, y, "/obj/structure/frontier_barricade")
        for x in (28, 36):
            add2(x, 22, "/obj/structure/frontier_barricade/full")
            add2(x, 42, "/obj/structure/frontier_barricade/full")
    else:
        # Angel City adds street-level urban harbor barricades framing the crossroad plaza
        for x in (29, 35):
            add1(x, 29, "/obj/structure/frontier_barricade")
            add1(x, 35, "/obj/structure/frontier_barricade")

    # Contextual Republic Commando maneuver spots (on open floor adjacent to building walls)
    add1(27, 20, "/obj/effect/frontier_maneuver_spot/breach")
    add1(37, 20, "/obj/effect/frontier_maneuver_spot/slice")
    add1(27, 44, "/obj/effect/frontier_maneuver_spot/demo")
    add2(20, 20, "/obj/effect/frontier_maneuver_spot/sniper")

    # Wall-mounted restorative field med dispensers (inside stealth interiors)
    add1(18, 12, "/obj/structure/frontier_med_dispenser", choke)
    add1(46, 52, "/obj/structure/frontier_med_dispenser", choke)

    # Structured mission objectives (conduits, intel terminals, and VIP rescue target)
    add1(18, 46, "/obj/structure/frontier_objective/conduit", choke)
    add1(46, 18, "/obj/structure/frontier_objective/conduit", choke)
    add1(18, 18, "/obj/structure/frontier_objective/intel_terminal", choke)
    add1(46, 46, "/obj/structure/frontier_objective/intel_terminal", choke)
    add1(48, 48, "/mob/living/simple_animal/hostile/human/frontier/vip", choke)

    # Opposing multi-faction orbital drop-pods in open warzone avenues (6 total, bounded cap)
    if kind == "angel_city":
        pods = (
            (16, 32, "officer_squad", "imc"),
            (48, 32, "spectre", "imc"),
            (32, 48, "grunt", "militia"),
            (32, 22, "stalker", "militia"),
            (6, 32, "stalker", "scav_raider"),
            (58, 32, "grunt", "scav_raider"),
        )
    else:
        pods = (
            (16, 32, "officer_squad", "imc"),
            (48, 32, "reaper", "imc"),
            (32, 48, "spectre", "militia"),
            (32, 22, "grunt", "militia"),
            (6, 32, "grunt", "scav_raider"),
            (58, 32, "stalker", "scav_raider"),
        )
    for px, py, squad_kind, warzone_faction in pods:
        add1(
            px,
            py,
            f'/obj/structure/frontier_drop_pod{{squad_kind = "{squad_kind}"; warzone_faction = "{warzone_faction}"; auto_deploy = 1}}',
        )

    # High-value battlefield salvage caches in the contested open Titan avenues
    add1(31, 32, "/obj/item/weapon/titan_battery")
    add1(33, 32, "/obj/item/extraction_salvage")
    add1(32, 31, "/obj/item/extraction_valuable/processor")
    add1(32, 33, "/obj/item/extraction_valuable/frontier_intel")
    add1(28, 30, "/obj/item/extraction_salvage")
    add1(36, 34, "/obj/item/weapon/titan_battery")
    add1(29, 44, "/obj/item/extraction_valuable/battery")
    add1(35, 20, "/obj/item/extraction_valuable/graphics_card")
    # Contested exterior lootable caches along crossroad cover shoulders
    add1(30, 34, '/obj/effect/extraction_loot_marker{container_id = 9; pool_kind = "armory"}')
    add1(34, 30, '/obj/effect/extraction_loot_marker{container_id = 10; pool_kind = "valuables"}')

    # Scav/Pilot-only sewer manhole exits tucked inside Titan-proof corner vaults
    if kind == "angel_city":
        scav_exits = (
            (12, 12, "Harbor Storm Drain"),
            (52, 52, "Foundry Sewer Hatch"),
        )
        manholes = (
            (12, 52, "Dockside Manhole"),
            (52, 12, "Transit Drain"),
        )
    else:
        scav_exits = (
            (12, 12, "Bunker Sump Drain"),
            (52, 52, "North Culvert Hatch"),
        )
        manholes = (
            (12, 52, "Relay Access Manhole"),
            (52, 12, "Cooling Trench Drain"),
        )
    for ex, ey, label in scav_exits:
        add1(ex, ey, f'/obj/structure/frontier_scav_exit{{exit_label = "{label}"}}', choke)
    for mx, my, label in manholes:
        add1(mx, my, f'/obj/effect/extraction_exit/manhole{{name = "{label}"}}', choke)

    # Scav/Pilot-only lootable extraction containers inside Titan-proof corner vaults
    interior_loot = (
        (24, 12, 1, "workshop"),
        (12, 24, 2, "medical"),
        (40, 12, 3, "ammunition"),
        (52, 24, 4, "supplies"),
        (24, 52, 5, "valuables"),
        (12, 40, 6, "food"),
        (40, 52, 7, "armory"),
        (52, 40, 8, "workshop"),
    )
    for lx, ly, cid, pool in interior_loot:
        add1(lx, ly, f'/obj/effect/extraction_loot_marker{{container_id = {cid}; pool_kind = "{pool}"}}', choke)

    # Titan bay terminal and z2 dropship evacuation point
    add1(32, 16, "/obj/structure/dagger_terminal/titan_bay")
    add2(32, 32, "/obj/structure/frontier_dropship")

    meta = "/obj/map_metadata/train_raid/angel_city" if kind == "angel_city" else "/obj/map_metadata/train_raid/kodai"
    add1(2, 2, meta)

    # Serialize deterministic tile dictionary
    defs: dict[str, str] = {}

    def tile_key(objs: list[str], turf: str) -> str:
        atoms = (*objs, turf, area)
        val = "(" + ",".join(atoms) + ")"
        if val not in defs:
            defs[val] = _key(len(defs))
        return defs[val]

    z1_keys = [[tile_key(z1_objs[y][x], z1_turf[y][x]) for x in range(SIZE)] for y in range(SIZE)]
    z2_keys = [[tile_key(z2_objs[y][x], z2_turf[y][x]) for x in range(SIZE)] for y in range(SIZE)]

    out = [f'"{k}" = {v}' for v, k in defs.items()]
    for z, layer in enumerate((z1_keys, z2_keys), 1):
        out += ["", f'(1,1,{z}) = {{"', *("".join(row) for row in reversed(layer)), '"}']
    dmm = "\n".join(out) + "\n"
    if BOOL_LITERAL_RE.search(dmm):
        raise ValueError(f"Generated DMM for {kind} contains TRUE/FALSE boolean literal instead of 0/1")
    return dmm


def main() -> None:
    out_dir = Path(__file__).resolve().parents[2] / "maps" / "EFT"
    out_dir.mkdir(parents=True, exist_ok=True)
    for kind, fname in (("angel_city", "frontier_angel_city.dmm"), ("kodai", "frontier_kodai.dmm")):
        (out_dir / fname).write_text(build_frontier_map(kind), encoding="utf-8")
        print(f"Generated {out_dir / fname}")


if __name__ == "__main__":
    main()
