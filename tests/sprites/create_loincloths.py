#!/usr/bin/env python3
"""Draws the four leather loincloths and the cotton one, worn and as items.

The old ones were a speckled square whose side views left the hip and thigh
bare. Each is now a wrap of its own cut that covers the hips from all four
sides: the leather ones tied over the left hip, worn hair side out, with a flap
front and back, and patched; the cotton one wound round the waist and tucked in.

Side on, the near hand and forearm hang over the wrap, so their pixels stay
empty. In front and behind, the two middle columns are filled down to the hem,
which is where the moving limbs (core/docs/limbs.md) read a skirt's length.

Only the ten loincloth states change. Safe to run again. Run from anywhere:

    python3 tests/sprites/create_loincloths.py
"""
from pathlib import Path
import re
import struct
import zlib

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
WORN = ROOT / "icons/mob/uniform.dmi"
ITEMS = ROOT / "icons/obj/clothing/uniforms.dmi"
# Where the drawings below start: worn from the front and behind, worn side on, and the item.
FRONT_AT, SIDE_AT, ITEM_AT = (10, 18), (11, 18), (5, 11)


def palette(*shades, cord):
    """0 to 4 go from the darkest shade to the lightest, k and K are the cord, p and P the patch."""
    colours = dict(zip("01234", shades))
    colours["k"], colours["K"] = cord
    colours["p"], colours["P"] = (82, 62, 42), (108, 84, 58)
    return colours


def rows(text):
    lines = text.split()
    assert len({len(line) for line in lines}) == 1, text
    return lines


# Each look: its colours, then south, north, east and west as worn, then the item.
LOOKS = {
    # A wrap that closes over the left hip, tied there with two thongs.
    "leatherloincloth1": (
        palette((84, 64, 43), (110, 88, 60), (137, 113, 79), (160, 136, 98), (180, 157, 118),
                cord=((74, 46, 28), (118, 78, 48))),
        rows("""
            .234443332.
            .011111111.
            .123333210.
            .12343320K.
            .12333230k.
            .123322302.
            .123322302.
            .112232230.
            .00110100.."""),
        rows("""
            .234444332.
            .011111110.
            .012333321.
            .K23343321.
            .k22333221.
            .223323321.
            .223322321.
            .122132211.
            ..00101000."""),
        rows("""
            .....3432.
            .....1110.
            .....3321.
            .1..23321.
            .12233321.
            .12333221.
            .12332231.
            .11223221.
            ..001010.."""),
        rows("""
            .2343.....
            .0111.....
            .1231.....
            .1231K..1.
            .12313k21.
            .12312k21.
            .12312321.
            .12312211.
            ..10.010.."""),
        rows("""
            ....2344444433332.....
            ....0111111111110Kk...
            ....1233343332210k.K..
            ....1234443332221.K.k.
            ....1233444333210.k..K
            ....1233343332210..k..
            ....1223332223331.....
            ....1233322333221.....
            ....1123223332221.....
            .....01100111001......""")),
    # A hide worn hair side out, its top rolled over the belt.
    "leatherloincloth2": (
        palette((44, 29, 22), (63, 43, 32), (83, 58, 43), (103, 75, 56), (124, 94, 71),
                cord=((112, 84, 52), (150, 118, 78))),
        rows("""
            .334444433.
            .223332322.
            .001101100.
            .122332321.
            .123322321.
            .123232221.
            .112232211.
            .012122210.
            .0.0110.0.."""),
        rows("""
            .334444433.
            .232333222.
            .001011100.
            .123233221.
            .123223321.
            .122323321.
            .112322211.
            .012212210.
            ..0.0110.0."""),
        rows("""
            .....4433.
            .....2322.
            .....1100.
            .1..23321.
            .12323221.
            .12322321.
            .11232211.
            .01221210.
            ..0.110.0."""),
        rows("""
            .3344.....
            .2232.....
            .0011.....
            .12332..1.
            .12232321.
            .12322321.
            .11223211.
            .01212210.
            .0.011.0.."""),
        rows("""
            ....3344444444433.....
            ....2233323322322.....
            ....0010110111000.....
            ....1233233223321.....
            ....1233223323221.....
            ....1223223323321.....
            ....1232322322321.....
            ....1122322322211.....
            ....0122122112210.....
            .....0.0110.010.0.....""")),
    # A flap hung over a fibre belt, front and back, on a short wrap.
    "leatherloincloth3": (
        palette((62, 42, 27), (89, 63, 41), (115, 84, 55), (138, 105, 71), (160, 127, 90),
                cord=((128, 104, 66), (172, 146, 100))),
        rows("""
            .122222221.
            .kKKkKKkKk.
            .114444411.
            .213333201.
            .213333201.
            .213323201.
            .123323201.
            .003332200.
            ...12210..."""),
        rows("""
            .122222221.
            .kKkKKkKKk.
            .114444411.
            .102333312.
            .102333312.
            .102323312.
            .102323321.
            .002233300.
            ...01221..."""),
        rows("""
            .....2221.
            .....KkKk.
            .....2144.
            .1..22133.
            .11222133.
            .12232132.
            .12222132.
            .00111032.
            .......1.."""),
        rows("""
            .1222.....
            .kKkK.....
            .4412.....
            .33122..1.
            .33122211.
            .23123221.
            .23122221.
            .23011100.
            ..1......."""),
        rows("""
            ....1222222222221.....
            .kKKKkKKKkKKKkKKKkK...
            k...1114444444111..K..
            .k..1213333332021.k...
            ....1213333332021.....
            ....1223332332021.....
            ....1123332332021.....
            ....0013323322000.....
            .......1333321........
            ........01110.........""")),
    # Pieces sewn together with sinew, on a sinew belt with its ends hanging.
    "leatherloincloth4": (
        palette((29, 25, 18), (44, 38, 27), (60, 52, 37), (78, 68, 49), (98, 87, 64),
                cord=((112, 88, 56), (148, 120, 80))),
        rows("""
            .kKKKkKKKk.
            .11111K11K.
            .123332k1k.
            .123343221.
            .kppk33321.
            .pPPp33221.
            .pPPk23321.
            .0pp012210.
            ..0011010.."""),
        rows("""
            .kKKKkKKKk.
            .111111111.
            .122333221.
            .123343321.
            .12333kppk.
            .12223pPPp.
            .11233kPPp.
            .012220pp0.
            ..0110000.."""),
        rows("""
            .....KKkK.
            .....1111.
            .....3321.
            .1..33321.
            .123kppk1.
            .123pPPp1.
            .122pPPk1.
            .0122pp00.
            ..001010.."""),
        rows("""
            .KkKK.....
            .1111.....
            .1233.....
            .12333..1.
            .12333321.
            .12233221.
            .11223321.
            .00122210.
            ..010100.."""),
        rows("""
            .kKKKKKkKKKKKkKKKKk...
            k...1111111111111..K..
            K...1223333333221..k..
            ....1233344333221.....
            ....kppk334433321.....
            ....pPPp233333221.....
            ....pPPp223333221.....
            ....kppk222232211.....
            ....0012212221100.....
            .....0110011010.......""")),
    # Cotton, wound round the waist and tucked in, with its loose end hanging in front.
    "loincloth1": (
        palette((126, 118, 105), (156, 148, 133), (186, 179, 164), (209, 203, 189), (229, 224, 213),
                cord=((126, 118, 105), (156, 148, 133))),
        rows("""
            .344434443.
            .111424111.
            .233343322.
            .123343231.
            .123343231.
            .123343231.
            .122343221.
            .011343110.
            ...1231...."""),
        rows("""
            .344444443.
            .111111111.
            .233323332.
            .123323321.
            .123423321.
            .123423331.
            .122322321.
            .011212110.
            ...0000...."""),
        rows("""
            .....4443.
            .....1114.
            .....3324.
            .2..33234.
            .23332234.
            .12332234.
            .12232234.
            .01121124.
            ..000..12."""),
        rows("""
            .3444.....
            .4111.....
            .4233.....
            .43233..2.
            .43223332.
            .43223321.
            .43223221.
            .42112110.
            .21..000.."""),
        rows("""
            ....3444443444443.....
            ....1111142411111.....
            ....2333334333332.....
            ....1233334333321.....
            ....1233234323321.....
            ....1233234323321.....
            ....1223234323221.....
            ....0112234322110.....
            .......0123210........
            .........111..........""")),
}


def draw(lines, colours, corner):
    tile = Image.new("RGBA", (32, 32))
    for y, line in enumerate(lines):
        for x, mark in enumerate(line):
            if mark != ".":
                tile.putpixel((corner[0] + x, corner[1] + y), colours[mark] + (255,))
    return tile


def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))


def save(sheet, text, path):
    """Unfiltered rows: Pillow's own filters nearly double the size of a sprite sheet."""
    (width, height), pixels = sheet.size, sheet.tobytes()
    lines = b"".join(b"\0" + pixels[y * width * 4:(y + 1) * width * 4] for y in range(height))
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
                     + chunk(b"zTXt", b"Description\0\0" + zlib.compress(text.encode("latin-1"), 9))
                     + chunk(b"IDAT", zlib.compress(lines, 9)) + chunk(b"IEND", b""))


def replace(path, tiles):
    """Puts each state's tiles in its own cells of the sheet, and leaves the rest alone."""
    source = Image.open(path)
    text = source.info["Description"]
    sheet = source.convert("RGBA")
    columns, index, found = sheet.width // 32, 0, set()
    for name, body in re.findall(r'state = "(.*?)"\n((?:\t.*\n)*)', text):
        cells = int(re.search(r"dirs = (\d+)", body)[1]) * int(re.search(r"frames = (\d+)", body)[1])
        if name in tiles:
            assert cells == len(tiles[name]), name
            for cell, tile in enumerate(tiles[name], index):
                sheet.paste(tile, (cell % columns * 32, cell // columns * 32))
            found.add(name)
        index += cells
    assert found == set(tiles), set(tiles) - found
    save(sheet, text, path)


def main():
    worn, items = {}, {}
    for name, (colours, south, north, east, west, item) in LOOKS.items():
        worn[name] = [draw(south, colours, FRONT_AT), draw(north, colours, FRONT_AT),
                      draw(east, colours, SIDE_AT), draw(west, colours, SIDE_AT)]
        items[name] = [draw(item, colours, ITEM_AT)]
    replace(WORN, worn)
    replace(ITEMS, items)


if __name__ == "__main__":
    main()
