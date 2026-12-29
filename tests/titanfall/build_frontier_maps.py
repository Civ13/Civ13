"""Deterministic multi-z generator for Frontier Angel City and Forwardbase Kodai maps."""
from pathlib import Path

SIZE = 64


def _key(i: int) -> str:
    return chr(97 + (i // (26 * 26))) + chr(97 + ((i // 26) % 26)) + chr(97 + (i % 26))


def build_frontier_map(kind: str) -> str:
    defs: dict[str, str] = {}

    def tile(*atoms: str) -> str:
        val = "(" + ",".join(atoms) + ")"
        if val not in defs:
            defs[val] = _key(len(defs))
        return defs[val]

    floor = "/turf/floor/plating/dark"
    roof = "/turf/floor/plating"
    wall = "/obj/covers/generic_wall"
    area = "/area/caribbean/void"

    z1 = [[tile(floor, area) for _ in range(SIZE)] for _ in range(SIZE)]
    z2 = [[tile(roof, area) for _ in range(SIZE)] for _ in range(SIZE)]

    def put(layer, x: int, y: int, *objs: str, turf: str = floor) -> None:
        layer[y - 1][x - 1] = tile(*objs, turf, area)

    for n in range(1, SIZE + 1):
        for x, y in ((n, 1), (n, SIZE), (1, n), (SIZE, n)):
            put(z1, x, y, wall)
            put(z2, x, y, wall, turf=roof)

    # Multi-building wallrun lanes and Titan combat avenues
    blocks = [(10, 10, 16, 16), (38, 10, 16, 16), (10, 38, 16, 16), (38, 38, 16, 16)]
    for lx, by, w, h in blocks:
        for y in range(by, by + h + 1):
            for x in range(lx, lx + w + 1):
                if (x in (lx, lx + w) or y in (by, by + h)) and x != lx + w // 2 and y != by + h // 2:
                    put(z1, x, y, wall)

    # Drop-pod spawn points and Titan bay customizer terminals
    put(16, 32, "/obj/structure/frontier_drop_pod", turf=floor) if False else None
    put(z1, 16, 32, '/obj/structure/frontier_drop_pod{squad_kind = "grunt"}')
    put(z1, 48, 32, '/obj/structure/frontier_drop_pod{squad_kind = "spectre"}')
    put(z1, 32, 48, '/obj/structure/frontier_drop_pod{squad_kind = "stalker"}')
    put(z1, 32, 16, '/obj/structure/dagger_terminal/titan_bay')
    put(z2, 32, 32, '/obj/structure/frontier_dropship', turf=roof)

    meta = "/obj/map_metadata/train_raid/angel_city" if kind == "angel_city" else "/obj/map_metadata/train_raid/kodai"
    put(z1, 2, 2, meta)

    out = [f'"{k}" = {v}' for v, k in defs.items()]
    for z, layer in enumerate((z1, z2), 1):
        out += ["", f'(1,1,{z}) = {{"', *("".join(row) for row in reversed(layer)), '"}']
    return "\n".join(out) + "\n"


def main() -> None:
    out_dir = Path(__file__).resolve().parents[2] / "maps" / "EFT"
    out_dir.mkdir(parents=True, exist_ok=True)
    for kind, fname in (("angel_city", "frontier_angel_city.dmm"), ("kodai", "frontier_kodai.dmm")):
        (out_dir / fname).write_text(build_frontier_map(kind), encoding="utf-8")
        print(f"Generated {out_dir / fname}")


if __name__ == "__main__":
    main()
