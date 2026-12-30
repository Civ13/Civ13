"""Deterministic generator for Factory, Customs, Woods, Reserve, and Labs extraction maps."""
from pathlib import Path

SIZE = 96


def _key_for_index(index: int) -> str:
    """Return a 3-letter DMM key so >676 unique tile combinations never overflow."""
    a = index // (26 * 26)
    b = (index // 26) % 26
    c = index % 26
    return chr(97 + a) + chr(97 + b) + chr(97 + c)


def build_map(kind: str) -> str:
    definitions: dict[str, str] = {}

    def tile(*atoms: str) -> str:
        value = "(" + ",".join(atoms) + ")"
        if value not in definitions:
            definitions[value] = _key_for_index(len(definitions))
        return definitions[value]

    floor = "/turf/floor/plating/dark"
    grass = "/turf/floor/grass"
    wood = "/turf/floor/wood"
    district = "/area/extraction_district"
    outside = "/area/extraction_district/outside"
    wall = "/obj/covers/generic_wall"

    base_floor = grass if kind == "woods" else floor
    raid = [[tile(base_floor, outside) for _ in range(SIZE)] for _ in range(SIZE)]

    def put(x: int, y: int, *objects: str, turf: str | None = None, area: str | None = None) -> None:
        t = turf or base_floor
        a = area or outside
        raid[y - 1][x - 1] = tile(*objects, t, a)

    def build_room(left: int, bottom: int, w: int, h: int, room_floor: str = floor) -> None:
        for y in range(bottom, bottom + h + 1):
            for x in range(left, left + w + 1):
                is_edge = x in (left, left + w) or y in (bottom, bottom + h)
                door_x = x == left + w // 2
                door_y = y == bottom + h // 2
                if is_edge and not (door_x or door_y):
                    put(x, y, wall, turf=room_floor, area=district)
                else:
                    put(x, y, turf=room_floor, area=district)

    # Perimeter walls
    for n in range(1, SIZE + 1):
        for x, y in ((n, 1), (n, SIZE), (1, n), (SIZE, n)):
            put(x, y, wall)

    if kind == "factory":
        # Chemical Plant No. 16: tight CQB industrial bays, office wing, forklift yard
        bays = [(14, 16, 20, 20), (40, 16, 20, 20), (66, 16, 18, 20),
                (14, 44, 20, 22), (40, 44, 22, 22), (66, 44, 18, 22),
                (26, 72, 44, 14)]
        pools = ("armory", "workshop", "ammunition", "medical", "valuables", "supplies", "armory")
        for idx, (lx, by, w, h) in enumerate(bays):
            build_room(lx, by, w, h, floor)
            put(lx + 4, by + 4, f'/obj/effect/extraction_loot_marker{{container_id = {idx * 2 + 1}; pool_kind = "{pools[idx]}"}}', turf=floor, area=district)
            put(lx + w - 4, by + h - 4, f'/obj/effect/extraction_loot_marker{{container_id = {idx * 2 + 2}; pool_kind = "supplies"}}', turf=floor, area=district)
            put(lx + w // 2, by + h // 2, "/obj/effect/extraction_npc_marker", turf=floor, area=district)
        put(48, 54, '/obj/effect/extraction_boss_marker{boss_name = "Foreman Koval"}', turf=floor, area=district)
        put(48, 5, '/obj/effect/extraction_exit{name = "Gate 3"}')
        put(48, 91, '/obj/effect/extraction_exit/pmc{name = "Gate 0"}')
        put(5, 48, '/obj/effect/extraction_exit/scav{name = "Camera Bunker Door"}')
        put(91, 48, '/obj/effect/extraction_exit/manhole{name = "Cellars Drain"}')
        put(5, 24, '/obj/effect/extraction_exit/road{destination_map = "EXTRACTION_CUSTOMS"}')
        put(91, 24, '/obj/effect/extraction_exit/road{destination_map = "INTERCHANGE_MALL"}')
        put(2, 2, "/obj/map_metadata/extraction_survival/factory")
    elif kind == "customs":
        # Customs: dorms north, warehouses center, bridge & checkpoint corridor
        bays = [(14, 18, 18, 18), (40, 18, 22, 18), (68, 18, 16, 18),
                (14, 60, 22, 20), (44, 60, 24, 20), (72, 60, 14, 20)]
        pools = ("workshop", "armory", "supplies", "valuables", "medical", "ammunition")
        for idx, (lx, by, w, h) in enumerate(bays):
            rf = wood if by >= 60 else floor
            build_room(lx, by, w, h, rf)
            put(lx + 4, by + 4, f'/obj/effect/extraction_loot_marker{{container_id = {idx * 2 + 1}; pool_kind = "{pools[idx]}"}}', turf=rf, area=district)
            put(lx + w - 4, by + h - 4, f'/obj/effect/extraction_loot_marker{{container_id = {idx * 2 + 2}; pool_kind = "food"}}', turf=rf, area=district)
            put(lx + w // 2, by + h // 2, "/obj/effect/extraction_npc_marker", turf=rf, area=district)
        put(56, 70, '/obj/effect/extraction_boss_marker{boss_name = "Warden Orlov"}', turf=wood, area=district)
        put(5, 48, '/obj/effect/extraction_exit{name = "Crossroads"}')
        put(91, 48, '/obj/effect/extraction_exit/pmc{name = "ZB-1011"}')
        put(48, 5, '/obj/effect/extraction_exit/scav{name = "Trailer Park"}')
        put(48, 91, '/obj/effect/extraction_exit/hired_driver{name = "Dorms Vehicle Extract"; price = 500}')
        put(5, 24, '/obj/effect/extraction_exit/road{destination_map = "EXTRACTION_FACTORY"}')
        put(91, 24, '/obj/effect/extraction_exit/road{destination_map = "EXTRACTION_WOODS"}')
        put(2, 2, "/obj/map_metadata/extraction_survival/customs")
    elif kind == "woods":
        # Woods: central sawmill, cabins, forest cover
        bays = [(36, 38, 24, 20), (14, 18, 14, 14), (68, 18, 14, 14), (16, 68, 16, 14), (64, 68, 16, 14)]
        pools = ("armory", "supplies", "food", "medical", "valuables")
        for idx, (lx, by, w, h) in enumerate(bays):
            build_room(lx, by, w, h, wood)
            put(lx + 4, by + 4, f'/obj/effect/extraction_loot_marker{{container_id = {idx * 2 + 1}; pool_kind = "{pools[idx]}"}}', turf=wood, area=district)
            put(lx + w - 4, by + h - 4, f'/obj/effect/extraction_loot_marker{{container_id = {idx * 2 + 2}; pool_kind = "ammunition"}}', turf=wood, area=district)
            put(lx + w // 2, by + h // 2, "/obj/effect/extraction_npc_marker", turf=wood, area=district)
        for tx in range(10, 88, 12):
            for ty in (10, 48, 86):
                if not (34 <= tx <= 62 and 36 <= ty <= 60):
                    put(tx, ty, "/obj/structure/wild/tree", turf=grass, area=outside)
        put(48, 48, '/obj/effect/extraction_boss_marker{boss_name = "Forester Brev"}', turf=wood, area=district)
        put(5, 48, '/obj/effect/extraction_exit{name = "Outskirts"}')
        put(91, 48, '/obj/effect/extraction_exit/pmc{name = "UN Roadblock"}')
        put(48, 5, '/obj/effect/extraction_exit/scav{name = "Scav Bridge"}')
        put(48, 91, '/obj/effect/extraction_exit/hired_driver{name = "Bridge Vehicle Extract"; price = 500}')
        put(5, 24, '/obj/effect/extraction_exit/road{destination_map = "EXTRACTION_CUSTOMS"}')
        put(91, 24, '/obj/effect/extraction_exit/road{destination_map = "EXTRACTION_RESERVE"}')
        put(2, 2, "/obj/map_metadata/extraction_survival/woods")
    elif kind == "reserve":
        # Reserve: fortified barracks, bunkers, central helipad, trainyard
        bays = [(14, 16, 20, 18), (62, 16, 20, 18), (14, 62, 20, 18), (62, 62, 20, 18), (38, 66, 20, 16)]
        pools = ("armory", "ammunition", "workshop", "valuables", "medical")
        for idx, (lx, by, w, h) in enumerate(bays):
            build_room(lx, by, w, h, floor)
            put(lx + 4, by + 4, f'/obj/effect/extraction_loot_marker{{container_id = {idx * 2 + 1}; pool_kind = "{pools[idx]}"}}', turf=floor, area=district)
            put(lx + w - 4, by + h - 4, f'/obj/effect/extraction_loot_marker{{container_id = {idx * 2 + 2}; pool_kind = "armory"}}', turf=floor, area=district)
            put(lx + w // 2, by + h // 2, "/obj/effect/extraction_npc_marker", turf=floor, area=district)
        put(48, 48, '/obj/effect/extraction_boss_marker{boss_name = "Commander Dronov"}')
        put(48, 5, '/obj/effect/extraction_exit/scheduled{station_id = "train"; name = "Armored Train"}')
        put(48, 91, '/obj/effect/extraction_exit/pmc{name = "Bunker Hermetic Door"}')
        put(5, 48, '/obj/effect/extraction_exit/scav{name = "Heating Pipe"}')
        put(91, 48, '/obj/effect/extraction_exit/manhole{name = "Sewer Manhole"}')
        put(5, 24, '/obj/effect/extraction_exit/road{destination_map = "EXTRACTION_WOODS"}')
        put(91, 24, '/obj/effect/extraction_exit/road{destination_map = "EXTRACTION_LABS"}')
        put(2, 2, "/obj/map_metadata/extraction_survival/reserve")
    elif kind == "labs":
        # The Lab: sealed high-tier research facility
        bays = [(14, 16, 20, 20), (40, 16, 20, 20), (66, 16, 18, 20),
                (14, 48, 20, 22), (40, 48, 20, 22), (66, 48, 18, 22)]
        pools = ("valuables", "medical", "armory", "valuables", "ammunition", "medical")
        for idx, (lx, by, w, h) in enumerate(bays):
            build_room(lx, by, w, h, floor)
            put(lx + 4, by + 4, f'/obj/effect/extraction_loot_marker{{container_id = {idx * 2 + 1}; pool_kind = "{pools[idx]}"}}', turf=floor, area=district)
            put(lx + w - 4, by + h - 4, f'/obj/effect/extraction_loot_marker{{container_id = {idx * 2 + 2}; pool_kind = "valuables"}}', turf=floor, area=district)
            put(lx + w // 2, by + h // 2, "/obj/effect/extraction_npc_marker", turf=floor, area=district)
        put(48, 58, '/obj/effect/extraction_boss_marker{boss_name = "Raider Commander"}', turf=floor, area=district)
        put(48, 5, '/obj/effect/extraction_exit{name = "Main Elevator"}')
        put(48, 91, '/obj/effect/extraction_exit/pmc{name = "Hangar Gate"}')
        put(5, 48, '/obj/effect/extraction_exit/manhole{name = "Sewage Conduit"}')
        put(91, 48, '/obj/effect/extraction_exit/pmc{name = "Parking Gate"}')
        put(5, 24, '/obj/effect/extraction_exit/road{destination_map = "EXTRACTION_RESERVE"}')
        put(2, 2, "/obj/map_metadata/extraction_survival/labs")
    else:
        raise ValueError(f"Unknown EFT map kind: {kind}")

    # Common raid spawns, late-join landmark, and drop box
    for x, y in ((8, 8), (88, 8), (8, 88), (88, 88)):
        put(x, y, "/obj/effect/extraction_raid_marker")
    put(3, 3, '/obj/effect/landmark{name = "JoinLateExtraction"}')
    put(48, 10, "/obj/effect/extraction_drop_box")

    # z=2: 16 private safehouses
    houses = "/area/extraction_houses"
    private = "/turf/floor/plating/extraction_house"
    house = [[tile(wall, floor, houses) for _ in range(SIZE)] for _ in range(SIZE)]
    for room in range(16):
        cx, cy = 12 + (room % 4) * 22, 12 + (room // 4) * 22
        for y in range(cy - 4, cy + 5):
            for x in range(cx - 4, cx + 5):
                house[y - 1][x - 1] = tile(private, houses)
        house[cy - 1][cx - 1] = tile(f"/obj/effect/extraction_house_marker{{room = {room + 1}}}", private, houses)
        house[cy - 1][cx] = tile(f"/obj/effect/extraction_secure_crate{{room = {room + 1}}}", private, houses)
        house[cy + 2][cx + 2] = tile(f"/obj/structure/component_workbench/extraction_private{{room = {room + 1}}}", private, houses)
        house[cy - 5][cx - 5] = tile(f"/obj/structure/car_workshop/extraction_private{{room = {room + 1}}}", private, houses)

    # z=3: Shared demilitarized concourse
    hub_area = "/area/extraction_hub"
    hub = [[tile(wall, floor, hub_area) for _ in range(SIZE)] for _ in range(SIZE)]
    for y in range(28, 73):
        for x in range(22, 75):
            hub[y - 1][x - 1] = tile(floor, hub_area)
    for x in (38, 58):
        for y in range(28, 73):
            if y not in range(46, 50):
                hub[y - 1][x - 1] = tile(wall, floor, hub_area)
    for x in range(39, 58):
        if x not in range(46, 50):
            hub[59][x - 1] = tile(wall, floor, hub_area)
    hub[47][29] = tile("/obj/effect/extraction_hub_guide/lounge", floor, hub_area)
    hub[47][65] = tile("/obj/effect/extraction_hub_guide/workshop", floor, hub_area)
    hub[66][47] = tile("/obj/effect/extraction_hub_guide/operations", floor, hub_area)
    hub[47][47] = tile("/obj/effect/extraction_hub_terminal", floor, hub_area)

    layers = [raid, house, hub]
    result = [f'"{key}" = {value}' for value, key in definitions.items()]
    for z, layer in enumerate(layers, 1):
        result += ["", f'(1,1,{z}) = {{"', *("".join(row) for row in reversed(layer)), '"}']
    return "\n".join(result) + "\n"


def main() -> None:
    out_dir = Path(__file__).resolve().parents[2] / "maps" / "extraction"
    out_dir.mkdir(parents=True, exist_ok=True)
    targets = {
        "factory": "extraction_factory.dmm",
        "customs": "extraction_customs.dmm",
        "woods": "extraction_woods.dmm",
        "reserve": "extraction_reserve.dmm",
        "labs": "extraction_labs.dmm",
    }
    for kind, filename in targets.items():
        (out_dir / filename).write_text(build_map(kind), encoding="utf-8")
        print(f"Generated {out_dir / filename}")


if __name__ == "__main__":
    main()
