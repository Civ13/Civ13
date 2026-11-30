"""Original hand-placed 32px art for crafted jewellery, held and worn.

Every pixel comes from the grey ramps and the stamps in this file; there is no
external, traced or generated artwork. Metal is drawn in light greys because
the game tints it with the metal's colour, and each *_gem state holds only the
gem, in white and light greys with a facet highlight, because the game tints
it with the gem's colour and overlays it on the metal state of the same name.
Light comes from the top-left. Released under Civ13's AGPL-3.0 licence. Run
with Pillow from the repository root:

    python3 tests/sprites/create_jewellery.py [--preview sheet.png]

It writes two files, every state 32x32 and one frame:
  icons/obj/jewellery.dmi (item icons, one direction): ring, ring_gem, brooch,
      brooch_gem, circlet, circlet_gem, pendant, pendant_gem, engraved
      (a faint sparkle overlay for any engraved piece).
  icons/mob/jewellery.dmi (worn icons, four directions in BYOND's order
      SOUTH, NORTH, EAST, WEST, aligned to the body in icons/mob/human.dmi
      like icons/mob/necklaces.dmi): circlet, circlet_gem, pendant,
      pendant_gem, brooch, brooch_gem. Rings have no worn sprite. A gem that
      cannot be seen from a direction leaves that direction empty.

To change the look, edit this script and rerun it; do not hand-edit the DMIs.
"""
import re
import sys
from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin

ROOT = Path(__file__).resolve().parents[2]
OUT_OBJ = ROOT / 'icons/obj/jewellery.dmi'
OUT_MOB = ROOT / 'icons/mob/jewellery.dmi'
BODY = ROOT / 'icons/mob/human.dmi'   # read only for the review sheet
S = 32


def grey(v, a=255):
    return (v, v, v, a)


# Metal: highlight, main, shade, dark, recess. Gem: glint, body, facet, deep.
KEY = {'h': grey(252), 'm': grey(226), 's': grey(190), 'd': grey(150), 'k': grey(112),
       'w': grey(255), 'g': grey(232), 'f': grey(200), 'e': grey(164),
       'W': grey(255, 235), 'V': grey(255, 150), 'v': grey(255, 80)}

# Item stamps: name -> (left, top, rows). '.' is transparent.
ITEMS = {
    'ring': (11, 12, (
        '...shhs...',
        '...hmms...',
        '.hhmmmmss.',
        '.hm.kk.sd.',
        'hm......sd',
        'hm......sd',
        'hm......sd',
        'hm......sd',
        '.ms....sd.',
        '.dsmmmsdd.',
        '...dddd...',
    )),
    'ring_gem': (14, 9, (
        '.ww.',
        'wggf',
        'gffe',
        '.fe.',
    )),
    'brooch': (9, 10, (
        '.............s',
        '............s.',
        '....hhhhh..d..',
        '..hhmmmmmss...',
        '..hmmmmmmsd...',
        '.hmmksssmmsd..',
        '.hmmskkkhmsd..',
        '.hmmskkkhmsd..',
        '.hmmskkkhmsd..',
        '.hmmmhhhmssd..',
        '..smmmmmssd...',
        '..dsssssddd...',
        '..s.ddddd.....',
        '.s............',
        's.............',
    )),
    'brooch_gem': (14, 16, (
        'wgg',
        'ggf',
        'gfe',
    )),
    'circlet': (7, 11, (
        '.....hhhhhhhh.....',
        '..hhhssssssssmmm..',
        '.hms..........smd.',
        'hm..............sd',
        'hm......hh......sd',
        'hmm....hmms....msd',
        '.hmmm.hmkksd.mmsd.',
        '.shmmmmmkksmmmmsd.',
        '..sshmmmmmmmmssd..',
        '....dsssmmsssd....',
        '.......dddd.......',
    )),
    'circlet_gem': (14, 15, (
        '.ww.',
        'wggf',
        'gffe',
        '.fe.',
    )),
    # The chain is a fine loop like the necklaces'; the setting hangs at the bottom.
    'pendant': (8, 3, (
        '......hmms......',
        '....hm....ms....',
        '...m........s...',
        '..h..........s..',
        '..m..........s..',
        '.h............s.',
        '.m............s.',
        '.m............s.',
        '.m............d.',
        '..m..........s..',
        '..s..........d..',
        '...m........s...',
        '....s......d....',
        '.....m....s.....',
        '......s..d......',
        '.......hs.......',
        '.......mm.......',
        '......hmms......',
        '.....hmmmms.....',
        '....hmkkkksd....',
        '....hmkkkksd....',
        '....hmkkkksd....',
        '.....smkksd.....',
        '......smsd......',
        '.......dd.......',
    )),
    'pendant_gem': (14, 22, (
        'wggf',
        'ggff',
        'gffe',
        '.fe.',
    )),
    'engraved': (9, 9, (
        '..........V...',
        '..........W...',
        '........VWWWV.',
        '..........W...',
        '..........V...',
        '..............',
        '..............',
        '..............',
        '..............',
        '..v...........',
        '.vVv..........',
        '..v......v....',
    )),
}
ITEM_ORDER = ('ring', 'ring_gem', 'brooch', 'brooch_gem', 'circlet', 'circlet_gem',
              'pendant', 'pendant_gem', 'engraved')

# Worn sprites: name -> four tuples of (x, y, key) pixels for SOUTH, NORTH, EAST, WEST.
WORN = {
    'circlet': (
        ((12, 5, 's'), (13, 5, 'm'), (14, 5, 'h'), (15, 5, 'h'), (16, 5, 'm'), (17, 5, 'm'), (18, 5, 's')),
        ((12, 5, 's'), (13, 5, 'm'), (14, 5, 'm'), (15, 5, 'm'), (16, 5, 'm'), (17, 5, 's'), (18, 5, 'd')),
        ((12, 5, 'd'), (13, 5, 's'), (14, 5, 'm'), (15, 5, 'm'), (16, 5, 'h'), (17, 5, 'm'), (18, 5, 'm'), (19, 5, 's')),
        ((12, 5, 's'), (13, 5, 'm'), (14, 5, 'h'), (15, 5, 'm'), (16, 5, 'm'), (17, 5, 'm'), (18, 5, 's'), (19, 5, 'd')),
    ),
    'circlet_gem': (
        ((15, 4, 'w'), (15, 5, 'g')),
        (),
        ((19, 4, 'w'), (19, 5, 'g')),
        ((12, 4, 'w'), (12, 5, 'g')),
    ),
    'pendant': (
        ((12, 10, 'm'), (13, 11, 'h'), (14, 12, 'm'), (15, 13, 'm'), (16, 12, 's'), (17, 11, 'm'), (18, 10, 's'),
         (15, 14, 'h'), (14, 15, 'm'), (15, 15, 'k'), (16, 15, 's'), (15, 16, 'd')),
        ((13, 10, 'm'), (14, 10, 'h'), (15, 10, 'm'), (16, 10, 'm'), (17, 10, 's')),
        ((14, 9, 'm'), (15, 10, 'h'), (16, 10, 'm'), (17, 11, 'm'), (18, 11, 's'), (19, 12, 'm'),
         (19, 13, 'h'), (19, 14, 'k'), (19, 15, 'd')),
        ((17, 9, 'm'), (16, 10, 'h'), (15, 10, 'm'), (14, 11, 'm'), (13, 11, 's'), (12, 12, 'm'),
         (12, 13, 'h'), (12, 14, 'k'), (12, 15, 'd')),
    ),
    'pendant_gem': (
        ((15, 15, 'w'),),
        (),
        ((19, 14, 'w'),),
        ((12, 14, 'w'),),
    ),
    # Pinned on the wearer's left breast: full from the front and the left, a sliver from the right.
    'brooch': (
        ((18, 11, 'h'), (17, 12, 'h'), (18, 12, 'k'), (19, 12, 's'), (18, 13, 'd')),
        (),
        ((19, 12, 's'),),
        ((15, 11, 'h'), (14, 12, 'h'), (15, 12, 'k'), (16, 12, 's'), (15, 13, 'd')),
    ),
    'brooch_gem': (
        ((18, 12, 'w'),),
        (),
        (),
        ((15, 12, 'w'),),
    ),
}
WORN_ORDER = ('circlet', 'circlet_gem', 'pendant', 'pendant_gem', 'brooch', 'brooch_gem')


def px(img, x, y, colour):
    if 0 <= x < S and 0 <= y < S:
        img.putpixel((x, y), colour if len(colour) == 4 else colour + (255,))


def stamp(img, left, top, rows, key):
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch != '.':
                px(img, left + x, top + y, key[ch])


def write_dmi(path, states, cols=5):
    """states: name -> image, or name -> list of images (one per direction, S N E W)."""
    frames = []
    text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (S, S)
    for name, value in states.items():
        tiles = value if isinstance(value, list) else [value]
        frames.extend(tiles)
        text += 'state = "%s"\n\tdirs = %d\n\tframes = 1\n' % (name, len(tiles))
    text += '# END DMI\n'
    sheet = Image.new('RGBA', (S * cols, S * ((len(frames) + cols - 1) // cols)))
    for i, tile in enumerate(frames):
        sheet.paste(tile, ((i % cols) * S, (i // cols) * S))
    meta = PngImagePlugin.PngInfo()
    meta.add_text('Description', text, zip=True)
    sheet.save(path, format='PNG', pnginfo=meta, optimize=True)


def tint(img, colour):
    """What BYOND's `color` does: multiply every channel."""
    out = img.copy()
    p = out.load()
    for y in range(S):
        for x in range(S):
            r, g, b, a = p[x, y]
            p[x, y] = (r * colour[0] // 255, g * colour[1] // 255, b * colour[2] // 255, a)
    return out


def layer(*tiles):
    out = Image.new('RGBA', (S, S))
    for tile in tiles:
        out.alpha_composite(tile)
    return out


def preview(tiles, out, scale=4, per=4):
    """(label, image) tiles at 4x and 1x, each on a dark and a light ground."""
    grounds = ((34, 34, 40, 255), (196, 188, 170, 255))
    cell, label_h = S * scale, 14
    cw, ch = cell * 2 + 8, cell + label_h + S + 8
    img = Image.new('RGBA', (per * cw, ((len(tiles) + per - 1) // per) * ch), (70, 70, 76, 255))
    d = ImageDraw.Draw(img)
    for i, (name, tile) in enumerate(tiles):
        x0, y0 = (i % per) * cw, (i // per) * ch
        for j, ground in enumerate(grounds):
            d.rectangle((x0 + j * cell, y0, x0 + j * cell + cell - 1, y0 + cell + label_h + S + 3), fill=ground)
            img.alpha_composite(tile.resize((cell, cell), Image.NEAREST), (x0 + j * cell, y0))
            img.alpha_composite(tile, (x0 + j * cell + cell // 2 - S // 2, y0 + cell + label_h))
        d.text((x0 + 3, y0 + cell), name, fill=(255, 255, 255, 255))
    img.save(out)


def item(name):
    img = Image.new('RGBA', (S, S))
    left, top, rows = ITEMS[name]
    stamp(img, left, top, rows, KEY)
    return img


def worn(name):
    tiles = []
    for pixels in WORN[name]:
        img = Image.new('RGBA', (S, S))
        for x, y, ch in pixels:
            px(img, x, y, KEY[ch])
        tiles.append(img)
    return tiles


def body_dirs():
    """The four standing frames of human_m_s, for the review sheet only."""
    sheet = Image.open(BODY)
    text = sheet.info.get('Description', '')
    sheet = sheet.convert('RGBA')
    cols, index = sheet.width // S, 0
    for name, dirs, frames in re.findall(r'state = "(.*?)"\n\tdirs = (\d+)\n\tframes = (\d+)', text):
        if name == 'human_m_s':
            return [sheet.crop((((index + i) % cols) * S, ((index + i) // cols) * S,
                                ((index + i) % cols) * S + S, ((index + i) // cols) * S + S)) for i in range(4)]
        index += int(dirs) * int(frames)
    return [Image.new('RGBA', (S, S))] * 4


def main(argv):
    items = {name: item(name) for name in ITEM_ORDER}
    mobs = {name: worn(name) for name in WORN_ORDER}
    write_dmi(OUT_OBJ, items, cols=3)
    write_dmi(OUT_MOB, mobs, cols=4)
    print('wrote', OUT_OBJ.relative_to(ROOT), 'with', len(items), 'states')
    print('wrote', OUT_MOB.relative_to(ROOT), 'with', len(mobs), 'states of 4 directions')
    if '--preview' in argv:
        gold, silver, copper = (240, 200, 60), (214, 220, 228), (200, 116, 70)
        ruby, emerald, sapphire = (214, 40, 60), (40, 190, 110), (60, 110, 230)
        tiles = list(items.items())
        for label, metal, gem in (('gold + ruby', gold, ruby), ('silver + sapphire', silver, sapphire),
                                  ('copper + emerald', copper, emerald)):
            for name in ('ring', 'brooch', 'circlet', 'pendant'):
                tiles.append(('%s %s' % (label, name),
                              layer(tint(items[name], metal), tint(items[name + '_gem'], gem))))
        tiles.append(('gold ring, engraved', layer(tint(items['ring'], gold), items['engraved'])))
        tiles.append(('silver brooch, engraved', layer(tint(items['brooch'], silver), items['engraved'])))
        tiles.append(('gold circlet, engraved', layer(tint(items['circlet'], gold), items['engraved'])))
        tiles.append(('copper pendant, engraved', layer(tint(items['pendant'], copper), items['engraved'])))
        body = body_dirs()
        for name in ('circlet', 'pendant', 'brooch'):
            for i, facing in enumerate(('S', 'N', 'E', 'W')):
                tiles.append(('worn %s %s (raw)' % (name, facing), layer(mobs[name][i], mobs[name + '_gem'][i])))
            for i, facing in enumerate(('S', 'N', 'E', 'W')):
                tiles.append(('worn %s %s gold+ruby' % (name, facing),
                              layer(body[i], tint(mobs[name][i], gold), tint(mobs[name + '_gem'][i], ruby))))
        preview(tiles, argv[argv.index('--preview') + 1])


if __name__ == '__main__':
    main(sys.argv[1:])
