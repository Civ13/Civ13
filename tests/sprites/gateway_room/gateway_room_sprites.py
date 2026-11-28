#!/usr/bin/env python3
"""Draw the gateway's lobby scene, "the cartographer's room".

Writes icons/lobby/gateway_room.dmi (480x480, 15x15 tiles) and
icons/lobby/gateway_room_wide.dmi (672x480, 21x15 tiles: the same room with
the identical 15x15 core centred and three more tiles on each side). States:

  lobby           the still room
  hover_atlas     soft outline round the chart table
  hover_desk      soft outline round the desk
  hover_door      soft outline round the door
  hover_painting  soft outline round the painting

Nothing straddles wall and floor: the back wall is the one row of brick, the
painting hangs wholly on it, and the atlas is a chart lying on a table that
stands wholly on the floor.

It also writes code/modules/persistence/region_gateway_room_painting.dm: the
painting of Gaia's volcano as ordinary wall-canvas data (64x64, 16 colours,
packed as painting_pack() in code/modules/paintings/painting_codec.dm packs
it). The room shows it as the game shows a hung /obj/item/canvas: shrunk to
32x32 the way painting_shrink() shrinks it, under the "frame_wall" frame.

Hotspots, in tiles counted from the bottom-left tile of the 480 picture
(the wide picture adds 3 to x):

  painting  x 7,     y 13      (one wall tile)
  atlas     x 7..12, y 9..11   (the chart table)
  desk      x 1..3,  y 6..8
  door      x 6..8,  y 0..1

Everything is composed from existing Civ13 art with Pillow; nothing is random,
so a rerun writes the same pictures. Sources (file: states):

  icons/lobby/gaia_volcano.dmi: lobby (the painting: its middle 384x384
      shrunk to 64x64 and reduced to 16 colours)
  icons/obj/paintings.dmi: frame_wall (the painting's frame)
  icons/turf/walls.dmi: b_stone_wall (outer wall), new_brick12 (back wall),
      stone_brick (door jambs)
  icons/turf/flooring/wood.dmi: wood (floor)
  icons/turf/flooring/carpet.dmi: turcarpet (carpet)
  icons/obj/structures.dmi: woodtable (desk and chart table, nine-sliced),
      globe, potted_plant (dirs 0 and 4)
  icons/obj/library.dmi: book-5, book-3, book-0, books-4 (bookcases), book1,
      scroll1, scrolls4 (the quill and ink on the chart table)
  icons/obj/lighting.dmi: torch-on (the wall torches)
  icons/obj/candle.dmi: candle2_lit
  icons/obj/scholar_tools.dmi: drafting_set
  icons/obj/flora/filled_plantpots.dmi: plant-05h, plant-05e
  icons/obj/doors/material_doors.dmi: wood (the door, tinted and doubled)

The chart is scripted pixel drawing from the LAND rows below, which
trace the schematic of docs/prototypes/persistence-lobby/world-overview.png.

  python3 tests/sprites/gateway_room/gateway_room_sprites.py                  write the sheets and the .dm
  python3 tests/sprites/gateway_room/gateway_room_sprites.py --check          verify the committed files
  python3 tests/sprites/gateway_room/gateway_room_sprites.py --preview <png>  also write a review sheet
"""
import re
import sys
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFilter
from PIL.PngImagePlugin import PngInfo

ROOT = Path(__file__).resolve().parents[3]
T = 32
ROWS = 15
VOLCANO_CROP = (48, 48, 432, 432)  # the crater and its glow: a sixth of this is the canvas
CANVAS = 64  # the painting's side: /obj/item/canvas canvas_w and canvas_h
ART = 32  # its side on the wall: /obj/item/canvas art_w and art_h
PAINTING_DM = ROOT / 'code/modules/persistence/region_gateway_room_painting.dm'
LITERAL = 1900  # characters of packed pixels per DM string literal
HOVERS = ('hover_atlas', 'hover_desk', 'hover_door', 'hover_painting')

# Hotspots in core tiles: x1, y1, x2, y2 from the bottom-left tile, inclusive.
PAINTING = (7, 13, 7, 13)
ATLAS = (7, 9, 12, 11)
DESK = (1, 6, 3, 8)
DOOR = (6, 0, 8, 1)

# The chart, one character per 2x2 pixels: # land, G Gaia.
LAND = (
	'....................................................................................',
	'....................................................................................',
	'.......#######.....######....................................#####..................',
	'.......#######....######.........................#######.....#####..................',
	'...################.####.........................########################...........',
	'..#################.........................#############################...........',
	'..###################....................###################################........',
	'..####################..................####################################........',
	'...###################................#########################################.....',
	'.....###############..................#..######################################.....',
	'.....###############........................################################........',
	'........############..........GG............################################........',
	'..........#######...........GGGGG...........###......###################............',
	'...........######...........GGGG.........#####.......###################............',
	'...........#####............GGG.........#######..........######..###................',
	'............####......................###########........#####...###................',
	'.............##.......................###########...........##......................',
	'.............####.....................##########............##......................',
	'.............#######...................#########....................................',
	'.............########...................########.....................###............',
	'.............#########..................######...................##########.........',
	'.............#########....................####...................###########........',
	'...............#######....................####.....................#########........',
	'...............######.......................##....................##########........',
	'...............#####..................................................####..........',
	'...............#####................................................................',
	'.................##.................................................................',
	'....................................................................................',
)
SEA = (24, 44, 46)
SEA_GRID = (33, 58, 58)
LAND_FILL = (84, 108, 78)
LAND_EDGE = (136, 158, 118)
GAIA_FILL = (201, 162, 92)
GAIA_EDGE = (255, 217, 133)
PAPER = (214, 196, 150)
PAPER_EDGE = (150, 128, 88)
GLOW = (255, 222, 150)


def load(path):
	"""Return a getter (state, dir, frame) -> RGBA image for a .dmi."""
	sheet = Image.open(ROOT / path)
	text = sheet.info.get('Description', '')
	sheet = sheet.convert('RGBA')
	width = int(re.search(r'width = (\d+)', text).group(1))
	height = int(re.search(r'height = (\d+)', text).group(1))
	index = 0
	states = {}
	for match in re.finditer(r'state = "(.*?)"\n((?:\t.*\n)*)', text):
		dirs = int(re.search(r'dirs = (\d+)', match.group(2)).group(1))
		frames = int(re.search(r'frames = (\d+)', match.group(2)).group(1))
		states.setdefault(match.group(1), (index, dirs))
		index += dirs * frames
	columns = sheet.width // width

	def get(state, direction=0, frame=0):
		first, dirs = states[state]
		cell = first + frame * dirs + direction
		x, y = (cell % columns) * width, (cell // columns) * height
		return sheet.crop((x, y, x + width, y + height))
	return get


def tile_box(rect, shift):
	"""Pixel box (left, top, right, bottom) of a tile rect in a picture shifted by shift tiles."""
	x1, y1, x2, y2 = rect
	return ((x1 + shift) * T, (ROWS - 1 - y2) * T, (x2 + shift + 1) * T, (ROWS - y1) * T)


def nine_slice(src, box, size, left, top, right, bottom):
	"""Stretch the opaque part of a sprite to size by repeating its middle."""
	src = src.crop(box)
	width, height = size
	out = Image.new('RGBA', size, (0, 0, 0, 0))
	xs = [(0, left, 0, left), (left, src.width - right, left, width - right), (src.width - right, src.width, width - right, width)]
	ys = [(0, top, 0, top), (top, src.height - bottom, top, height - bottom), (src.height - bottom, src.height, height - bottom, height)]
	for sx1, sx2, dx1, dx2 in xs:
		for sy1, sy2, dy1, dy2 in ys:
			part = src.crop((sx1, sy1, sx2, sy2))
			for dx in range(dx1, dx2, part.width):
				for dy in range(dy1, dy2, part.height):
					out.paste(part.crop((0, 0, min(part.width, dx2 - dx), min(part.height, dy2 - dy))), (dx, dy))
	return out


def chart(size):
	"""The atlas's chart: a gridded sea, the lands, Gaia picked out in gold."""
	width, height = size
	out = Image.new('RGBA', size, SEA + (255,))
	draw = ImageDraw.Draw(out)
	for x in range(7, width, 16):
		draw.line((x, 0, x, height), fill=SEA_GRID)
	for y in range(7, height, 16):
		draw.line((0, y, width, y), fill=SEA_GRID)
	ox = (width - 2 * len(LAND[0])) // 2
	oy = (height - 2 * len(LAND)) // 2

	def cell(x, y):
		return LAND[y][x] if 0 <= y < len(LAND) and 0 <= x < len(LAND[0]) else '.'
	for y, row in enumerate(LAND):
		for x, kind in enumerate(row):
			if kind == '.':
				continue
			edge = any(cell(x + dx, y + dy) == '.' for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
			if kind == 'G':
				colour = GAIA_EDGE if edge else GAIA_FILL
			else:
				colour = LAND_EDGE if edge else LAND_FILL
			draw.rectangle((ox + 2 * x, oy + 2 * y, ox + 2 * x + 1, oy + 2 * y + 1), fill=colour)
	# a compass rose in the empty southern sea
	cx, cy = width // 2 + 28, height - 12
	draw.line((cx, cy - 7, cx, cy + 7), fill=LAND_EDGE)
	draw.line((cx - 7, cy, cx + 7, cy), fill=LAND_EDGE)
	draw.line((cx - 3, cy - 3, cx + 3, cy + 3), fill=SEA_GRID)
	draw.line((cx - 3, cy + 3, cx + 3, cy - 3), fill=SEA_GRID)
	draw.point((cx, cy - 8), fill=GAIA_EDGE)
	draw.point((cx, cy), fill=GAIA_EDGE)
	draw.rectangle((0, 0, width - 1, height - 1), outline=(14, 26, 28))
	return out


def shade(layer, box, alpha, side):
	"""A soft shadow inside box, darkest at the named side."""
	left, top, right, bottom = box
	draw = ImageDraw.Draw(layer)
	steps = (right - left) if side in ('left', 'right') else (bottom - top)
	for step in range(steps):
		a = alpha * (steps - step) // steps
		if side == 'left':
			draw.line((left + step, top, left + step, bottom - 1), fill=(0, 0, 0, a))
		elif side == 'right':
			draw.line((right - 1 - step, top, right - 1 - step, bottom - 1), fill=(0, 0, 0, a))
		elif side == 'top':
			draw.line((left, top + step, right - 1, top + step), fill=(0, 0, 0, a))
		else:
			draw.line((left, bottom - 1 - step, right - 1, bottom - 1 - step), fill=(0, 0, 0, a))


def drop_shadow(room, sprite, position):
	"""Paste a sprite with a faint shadow under it, so furniture sits on the floor."""
	alpha = sprite.split()[3].point(lambda a: 70 if a else 0)
	shadow = Image.new('RGBA', sprite.size, (0, 0, 0, 0))
	shadow.putalpha(alpha)
	room.alpha_composite(shadow, (position[0] + 1, position[1] + 2))
	room.alpha_composite(sprite, position)


def painting():
	"""Gaia's volcano as a wall canvas: (palette of 16 rgb, 64x64 list of palette indexes)."""
	source = load('icons/lobby/gaia_volcano.dmi')('lobby').convert('RGB')
	small = source.crop(VOLCANO_CROP).resize((CANVAS, CANVAS), Image.LANCZOS)
	reduced = small.quantize(16, method=Image.MEDIANCUT, kmeans=3, dither=Image.FLOYDSTEINBERG)
	flat = reduced.getpalette()[:48]
	colours = [tuple(flat[i:i + 3]) for i in range(0, 48, 3)]
	# darkest first, so the palette reads in order and a rerun keeps it
	order = sorted(range(16), key=lambda i: (sum(colours[i]), colours[i]))
	place = {old: new for new, old in enumerate(order)}
	return [colours[i] for i in order], [place[i] for i in reduced.tobytes()]


def painting_image(palette, pixels):
	out = Image.new('RGB', (CANVAS, CANVAS))
	out.putdata([palette[i] for i in pixels])
	return out


def linear(c):
	v = c / 255
	return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4


def srgb(v):
	v = min(max(v, 0.0), 1.0)
	v = v * 12.92 if v <= 0.0031308 else 1.055 * v ** (1 / 2.4) - 0.055
	return min(max(int(v * 255), 0), 255)


def painting_on_wall(palette, pixels):
	"""The painting as the game hangs it: /proc/painting_shrink to 32x32 (linear-light
	box average, four bits a channel), then the frame_wall frame over it."""
	lin = [tuple(linear(c) for c in colour) for colour in palette]
	out = Image.new('RGBA', (ART, ART))
	for sy in range(ART):
		y0 = sy * CANVAS // ART
		y1 = max(y0 + 1, (sy + 1) * CANVAS // ART)
		for sx in range(ART):
			x0 = sx * CANVAS // ART
			x1 = max(x0 + 1, (sx + 1) * CANVAS // ART)
			block = [lin[pixels[y * CANVAS + x]] for y in range(y0, y1) for x in range(x0, x1)]
			out.putpixel((sx, sy), tuple(min((srgb(sum(c[k] for c in block) / len(block)) + 8) // 17, 15) * 17 for k in range(3)) + (255,))
	out.alpha_composite(load('icons/obj/paintings.dmi')('frame_wall'))
	return out


def trimmed(sprite):
	return sprite.crop(sprite.getbbox())


def painting_pack(pixels):
	"""The same packing as /proc/painting_pack: runs of four or more become c~N."""
	plain = ''.join('%x' % i for i in pixels)
	out = []
	i = 0
	while i < len(plain):
		j = i + 1
		while j < len(plain) and plain[j] == plain[i]:
			j += 1
		out.append('%s~%d.' % (plain[i], j - i) if j - i >= 4 else plain[i] * (j - i))
		i = j
	return ''.join(out)


def painting_dm(palette, pixels):
	packed = painting_pack(pixels)
	lines = [
		'// The painting on the wall of the cartographer\'s room: Gaia\'s volcano as',
		'// ordinary 64x64 wall canvas data, so the room can hang it as a real painting',
		'// and the lobby picture can show it as the game would. Generated by',
		'// tests/sprites/gateway_room/gateway_room_sprites.py from the "lobby" state',
		'// of icons/lobby/gaia_volcano.dmi; edit the generator, not this file.',
		'// Returns list(width, height, palette, pixels packed as painting_pack() packs).',
		'/proc/region_gateway_room_painting_data()',
		'\tvar/packed = "%s"' % packed[:LITERAL],
	]
	for start in range(LITERAL, len(packed), LITERAL):
		lines.append('\tpacked += "%s"' % packed[start:start + LITERAL])
	lines.append('\treturn list(%d, %d, "%s", packed)' % (CANVAS, CANVAS, ','.join('#%02x%02x%02x' % c for c in palette)))
	return '\n'.join(lines) + '\n'


def build(columns):
	"""Return (room, {hover name: image}) for a picture columns tiles wide."""
	shift = (columns - 15) // 2
	size = (columns * T, ROWS * T)
	walls = load('icons/turf/walls.dmi')
	wood = load('icons/turf/flooring/wood.dmi')
	carpet = load('icons/turf/flooring/carpet.dmi')
	structures = load('icons/obj/structures.dmi')
	library = load('icons/obj/library.dmi')
	pots = load('icons/obj/flora/filled_plantpots.dmi')

	room = Image.new('RGBA', size, (0, 0, 0, 255))

	def at(tx, ty):
		"""Top-left pixel of a tile given from the picture's own bottom-left tile."""
		return (tx * T, (ROWS - 1 - ty) * T)

	# floor, outer wall, brick back wall
	stone, plank, brick = walls('b_stone_wall'), wood('wood'), walls('new_brick12')
	for tx in range(columns):
		for ty in range(ROWS):
			outer = tx in (0, columns - 1) or ty in (0, ROWS - 1)
			room.paste(stone if outer else (brick if ty == ROWS - 2 else plank), at(tx, ty))
	inside = (T, 2 * T, size[0] - T, size[1] - T)  # the floor
	shadow = Image.new('RGBA', size, (0, 0, 0, 0))
	shade(shadow, (inside[0], inside[1], inside[2], inside[1] + 10), 120, 'top')
	shade(shadow, (inside[0], inside[1], inside[0] + 20, inside[3]), 70, 'left')
	shade(shadow, (inside[2] - 20, inside[1], inside[2], inside[3]), 70, 'right')
	shade(shadow, (inside[0], inside[3] - 14, inside[2], inside[3]), 60, 'bottom')
	room.alpha_composite(shadow)

	# carpet, with a plain gold binding
	rug = (5 + shift, 3, 9 + shift, 8)
	rug_box = tile_box((5, 3, 9, 8), shift)
	weave = carpet('turcarpet')
	for tx in range(rug[0], rug[2] + 1):
		for ty in range(rug[1], rug[3] + 1):
			room.paste(weave, at(tx, ty))
	draw = ImageDraw.Draw(room)
	draw.rectangle((rug_box[0] - 2, rug_box[1] - 2, rug_box[2] + 1, rug_box[3] + 1), outline=(96, 72, 30, 255))
	draw.rectangle((rug_box[0] - 1, rug_box[1] - 1, rug_box[2], rug_box[3]), outline=(190, 150, 80, 255))

	hot = {}  # hover name -> opaque mask of the object

	# the painting of the volcano: one tile of the back wall, between two torches
	art_box = tile_box(PAINTING, shift)
	room.alpha_composite(painting_on_wall(*painting()), art_box[:2])
	hot['painting'] = Image.new('L', size, 0)
	ImageDraw.Draw(hot['painting']).rectangle((art_box[0], art_box[1], art_box[2] - 1, art_box[3] - 1), fill=255)
	torch = load('icons/obj/lighting.dmi')('torch-on')
	for tx in (PAINTING[0] - 2, PAINTING[0] + 2):
		drop_shadow(room, torch, at(tx + shift, PAINTING[1]))

	# the atlas: a chart table on the floor, the chart lying on it under quill and candle
	atlas_layer = Image.new('RGBA', size, (0, 0, 0, 0))
	atlas_box = tile_box(ATLAS, shift)
	table = structures('woodtable')
	table = nine_slice(table, table.getbbox(), (atlas_box[2] - atlas_box[0] - 4, atlas_box[3] - atlas_box[1] - 10), 8, 8, 8, 12)
	top = (atlas_box[0] + 2, atlas_box[1] + 8)
	atlas_layer.alpha_composite(table, top)
	sheet = chart((2 * len(LAND[0]) + 4, 2 * len(LAND) + 4))
	paper = (top[0] + (table.width - sheet.width) // 2 - 2, top[1] + 4)
	paper_draw = ImageDraw.Draw(atlas_layer)
	paper_draw.rectangle((paper[0] + 1, paper[1] + 2, paper[0] + sheet.width + 4, paper[1] + sheet.height + 5), fill=(0, 0, 0, 70))
	paper_draw.rectangle((paper[0], paper[1], paper[0] + sheet.width + 3, paper[1] + sheet.height + 3), fill=PAPER + (255,), outline=PAPER_EDGE + (255,))
	atlas_layer.alpha_composite(sheet, (paper[0] + 2, paper[1] + 2))
	quill = trimmed(library('scrolls4'))
	atlas_layer.alpha_composite(quill, (paper[0] - 2, paper[1] + sheet.height + 6 - quill.height))
	candle = trimmed(load('icons/obj/candle.dmi')('candle2_lit'))
	atlas_layer.alpha_composite(candle, (paper[0] + sheet.width + 2 - candle.width, paper[1] - 6))
	hot['atlas'] = atlas_layer.split()[3].point(lambda a: 255 if a else 0)
	drop_shadow(room, atlas_layer, (0, 0))

	# desk: bookcases and a globe behind, the table with book, chart and candle
	desk_layer = Image.new('RGBA', size, (0, 0, 0, 0))
	desk_box = tile_box(DESK, shift)
	desk_layer.alpha_composite(library('book-5'), (desk_box[0], desk_box[1]))
	desk_layer.alpha_composite(library('books-4'), (desk_box[0] + T, desk_box[1]))
	desk_layer.alpha_composite(structures('globe'), (desk_box[0] + 2 * T, desk_box[1] + 2))
	table = structures('woodtable')
	table = nine_slice(table, table.getbbox(), (92, 54), 8, 8, 8, 12)
	desk_layer.alpha_composite(table, (desk_box[0] + 2, desk_box[1] + T + 6))
	top = (desk_box[0] + 2, desk_box[1] + T + 6)
	desk_layer.alpha_composite(library('book1'), (top[0] + 4, top[1] + 4))
	desk_layer.alpha_composite(library('scroll1'), (top[0] + 32, top[1] + 4))
	desk_layer.alpha_composite(load('icons/obj/scholar_tools.dmi')('drafting_set'), (top[0] + 30, top[1] + 12))
	desk_layer.alpha_composite(load('icons/obj/candle.dmi')('candle2_lit'), (top[0] + 60, top[1] - 2))
	hot['desk'] = desk_layer.split()[3].point(lambda a: 255 if a else 0)
	drop_shadow(room, desk_layer, (0, 0))

	# the rest of the furniture, in core tiles
	plain = [
		(library('book-3'), 13, 8), (library('book-5'), 13, 7),
		(library('books-4'), 1, 2), (library('book-0'), 1, 1),
		(library('book-3'), 12, 1), (library('book-5'), 13, 1),
		(pots('plant-05h'), 1, 4), (pots('plant-05e'), 13, 3), (structures('potted_plant', 4), 13, 5),
		# the back wall's shelves stand on the floor's top row, clear below the painting
		(library('books-4'), 1, 12), (library('book-5'), 2, 12), (library('book-3'), 3, 12), (structures('potted_plant', 0), 4, 12),
		(library('book-3'), 5, 12), (library('books-4'), 6, 12), (library('book-5'), 8, 12), (library('book-3'), 9, 12),
		(library('book-0'), 10, 12), (library('books-4'), 11, 12), (library('book-5'), 12, 12), (structures('potted_plant', 4), 13, 12),
	]
	for sprite, tx, ty in plain:
		drop_shadow(room, sprite, at(tx + shift, ty))
	# the wide room carries the back wall's shelves on into the extra tiles
	if shift:
		for step in range(shift):
			drop_shadow(room, library(('book-5', 'books-4', 'book-3')[step]), at(1 + step, 12))
			drop_shadow(room, library(('book-3', 'books-4', 'book-5')[step]), at(columns - 2 - step, 12))
		for sprite, tx, ty in ((pots('plant-05e'), 1, 8), (library('book-0'), 1, 5), (pots('plant-05h'), columns - 2, 9), (library('books-4'), columns - 2, 4), (structures('potted_plant', 0), 2, 1), (structures('potted_plant', 4), columns - 3, 1)):
			drop_shadow(room, sprite, at(tx, ty))

	# double door, between stone jambs, under a stone lintel
	door_box = tile_box(DOOR, shift)
	leaf = load('icons/obj/doors/material_doors.dmi')('wood')
	tint = Image.new('RGBA', leaf.size, (176, 122, 70, 255))
	leaf = ImageChops.multiply(leaf, tint).resize((2 * T, 2 * T - 6), Image.NEAREST)
	jamb = walls('stone_brick')
	for y in range(door_box[1], door_box[3], T):
		room.paste(jamb.crop((0, 0, 16, T)), (door_box[0], y))
		room.paste(jamb.crop((16, 0, T, T)), (door_box[2] - 16, y))
	for x in range(door_box[0] + 16, door_box[2] - 16, T):
		room.paste(jamb.crop((0, 0, T, 6)), (x, door_box[1]))
	room.alpha_composite(leaf, (door_box[0] + 16, door_box[1] + 6))
	draw.rectangle((door_box[0], door_box[1], door_box[2] - 1, door_box[3] - 1), outline=(38, 36, 34, 255))
	draw.line((door_box[0] + 16, door_box[1] + 6, door_box[2] - 17, door_box[1] + 6), fill=(38, 36, 34, 255))
	draw.line((door_box[0] + 15, door_box[1] + 6, door_box[0] + 15, door_box[3] - 1), fill=(38, 36, 34, 255))
	draw.line((door_box[2] - 16, door_box[1] + 6, door_box[2] - 16, door_box[3] - 1), fill=(38, 36, 34, 255))
	hot['door'] = Image.new('L', size, 0)
	ImageDraw.Draw(hot['door']).rectangle((door_box[0], door_box[1], door_box[2] - 1, door_box[3] - 1), fill=255)

	hovers = {name: hover(mask) for name, mask in hot.items()}
	return room, hovers


def hover(mask):
	"""A soft warm outline round an object's mask, with a faint wash over it."""
	wide = mask.filter(ImageFilter.MaxFilter(5))
	ring = ImageChops.subtract(wide, mask)
	halo = ImageChops.subtract(mask.filter(ImageFilter.MaxFilter(13)).filter(ImageFilter.GaussianBlur(3)), wide)
	alpha = ImageChops.lighter(ring.point(lambda a: a * 235 // 255), halo.point(lambda a: a * 150 // 255))
	alpha = ImageChops.lighter(alpha, mask.point(lambda a: a * 20 // 255))
	out = Image.new('RGBA', mask.size, GLOW + (0,))
	out.putalpha(alpha)
	# fully transparent pixels carry no colour, so the sheet compresses well
	return Image.composite(out, Image.new('RGBA', mask.size, (0, 0, 0, 0)), alpha.point(lambda a: 255 if a else 0))


def sheet_for(columns):
	room, hovers = build(columns)
	frames = [room] + [hovers[name[6:]] for name in HOVERS]
	width, height = room.size
	sheet = Image.new('RGBA', (len(frames) * width, height), (0, 0, 0, 0))
	for index, frame in enumerate(frames):
		sheet.paste(frame, (index * width, 0))
	text = '# BEGIN DMI\nversion = 4.0\n\twidth = %d\n\theight = %d\n' % (width, height)
	for name in ('lobby',) + HOVERS:
		text += 'state = "%s"\n\tdirs = 1\n\tframes = 1\n' % name
	text += '# END DMI\n'
	return sheet, text, (room, hovers)


def preview(path, parts):
	"""Both rooms and each hover state at 2x, the 64x64 painting at 4x and as hung at 8x."""
	(room, hovers), (wide_room, _wide_hovers) = parts
	gap = 16
	rooms = [room.convert('RGB'), wide_room.convert('RGB')]
	crops = [painting_image(*painting()).resize((CANVAS * 4, CANVAS * 4), Image.NEAREST), painting_on_wall(*painting()).convert('RGB').resize((ART * 8, ART * 8), Image.NEAREST)]
	for name, rect in (('painting', PAINTING), ('atlas', ATLAS), ('desk', DESK), ('door', DOOR)):
		box = tile_box(rect, 0)
		box = (max(0, box[0] - T), max(0, box[1] - T), min(room.width, box[2] + T), min(room.height, box[3] + T))
		crop = Image.alpha_composite(room, hovers[name]).crop(box).convert('RGB')
		crops.append(crop.resize((crop.width * 2, crop.height * 2), Image.NEAREST))
	width = max(2 * sum(r.width for r in rooms) + gap * 3, sum(c.width for c in crops) + gap * (len(crops) + 1))
	height = 2 * ROWS * T + max(c.height for c in crops) + gap * 3
	out = Image.new('RGB', (width, height), (33, 28, 22))
	x = gap
	for picture in rooms:
		out.paste(picture.resize((picture.width * 2, picture.height * 2), Image.NEAREST), (x, gap))
		x += picture.width * 2 + gap
	x = gap
	for picture in crops:
		out.paste(picture, (x, gap * 2 + ROWS * T * 2))
		x += picture.width + gap
	out.save(path, optimize=True)


def main(argv):
	check = '--check' in argv
	parts = []
	bad = 0
	source = painting_dm(*painting())
	if check:
		same = PAINTING_DM.read_text() == source
		print('%s: %s' % (PAINTING_DM.name, 'ok' if same else 'differs from the generator'))
		bad += not same
	else:
		PAINTING_DM.write_text(source)
		print('wrote %s (%d bytes)' % (PAINTING_DM.relative_to(ROOT), len(source)))
	for columns, name in ((15, 'gateway_room.dmi'), (21, 'gateway_room_wide.dmi')):
		sheet, text, part = sheet_for(columns)
		parts.append(part)
		target = ROOT / 'icons/lobby' / name
		if check:
			old = Image.open(target)
			same = old.info.get('Description') == text and old.size == sheet.size and ImageChops.difference(old.convert('RGBA'), sheet).getbbox() is None
			print('%s: %s' % (name, 'ok' if same else 'differs from the generator'))
			bad += not same
			continue
		info = PngInfo()
		info.add_text('Description', text, zip=True)
		sheet.save(target, 'PNG', pnginfo=info, optimize=True)
		print('wrote %s (%d bytes)' % (target.relative_to(ROOT), target.stat().st_size))
	if '--preview' in argv:
		preview(argv[argv.index('--preview') + 1], parts)
	return 1 if bad else 0


if __name__ == '__main__':
	sys.exit(main(sys.argv[1:]))
