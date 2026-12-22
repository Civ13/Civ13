// Terracotta floor tiles: clay shaped into tiles, fired in a kiln, then laid as
// a floor. The tiles are an ordinary material stack, so the floors go through
// the same placement, storey and salvage rules as every other built floor.

/material/terracotta
	name = "terracotta"
	display_name = "terracotta"
	icon_base = "new_stonebrick"
	icon_colour = "#9a6048"
	hardness = 40
	integrity = 250
	weight = 9
	shard_type = SHARD_STONE_PIECE
	door_icon_base = "stone"
	sheet_singular_name = "tile"
	sheet_plural_name = "tiles"
	stack_type = /obj/item/stack/material/terracotta

/obj/item/stack/material/terracotta
	name = "terracotta tile"
	desc = "Kiln-fired clay floor tiles."
	icon_state = "sheet-terracotta-tile"
	default_type = "terracotta"
	value = 2

/obj/item/weapon/clay/floortiles
	name = "unfired terracotta tiles"
	desc = "Clay pressed into flat floor tiles. Fire them in a kiln."
	icon_state = "unfired_claybricks"
	result = /obj/item/stack/material/terracotta
	loose_pile_max = LOOSE_PILE_MAX

// A pile of unfired tiles fires into stacks holding the same count. They are
// made unmerged so the kiln can track each one it is handed.
/obj/item/weapon/clay/floortiles/fired_result(atom/where)
	var/left = max(1, amount)
	var/obj/item/stack/tile_type = result
	var/stack_max = initial(tile_type.max_amount)
	var/obj/item/stack/last
	while (left > 0)
		last = new result(where, min(left, stack_max), FALSE)
		left -= last.amount
	return last

// Border and corner pieces are laid facing south; this turns them into place.
/obj/covers/stone/slab/decorative/terracotta/New()
	..()
	if (!directional_border)
		verbs -= /obj/covers/stone/slab/decorative/terracotta/verb/rotate_border
	if (type != /obj/covers/stone/slab/decorative/terracotta)
		verbs -= list(/obj/covers/stone/slab/decorative/terracotta/verb/design_floor_tile, /obj/covers/stone/slab/decorative/terracotta/verb/copy_floor_design, /obj/covers/stone/slab/decorative/terracotta/verb/strip_floor_design)

/obj/covers/stone/slab/decorative/terracotta/verb/rotate_border()
	set name = "Rotate Terracotta Border"
	set category = null
	set src in oview(1)
	if (!directional_border || !isliving(usr) || usr.incapacitated() || !usr.Adjacent(src) || storey_out_of_reach(usr, src))
		return
	if (persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required)
		return
	// Diagonal construction facings use their north/south component.
	var/cardinal_dir = dir & (NORTH | SOUTH)
	if (!cardinal_dir)
		cardinal_dir = dir
	set_dir(turn(cardinal_dir, 90))

//////////////////////// Player-designed terracotta ////////////////////////

#define FLOOR_PAINT_SIZE 16
#define FLOOR_PAINT_BASE "#9a6048"
#define FLOOR_PAINT_CACHE_MAX 128

/obj/covers/stone/slab/decorative/terracotta
	var/tile_design_title = null
	var/tile_design_palette = null
	var/tile_design_pixels = null
	var/tile_design_author = null
	var/tmp/obj/item/canvas/floor_tile/tile_design_editor = null // owned

/obj/covers/stone/slab/decorative/terracotta/persistence_runtime_var(key)
	return key == "tile_design_editor" || ..()

/obj/covers/stone/slab/decorative/terracotta/after_load()
	. = ..()
	if (type == /obj/covers/stone/slab/decorative/terracotta && tile_design_pixels)
		update_icon()

/obj/covers/stone/slab/decorative/terracotta/update_icon()
	. = ..()
	if (type == /obj/covers/stone/slab/decorative/terracotta && tile_design_pixels)
		var/icon/I = floor_design_icon(tile_design_palette, tile_design_pixels)
		if (I)
			overlays += image(icon = I, layer = layer + 0.005)

/obj/covers/stone/slab/decorative/terracotta/Destroy()
	if (!QDELETED(tile_design_editor))
		qdel(tile_design_editor)
	tile_design_editor = null
	return ..()

/obj/covers/stone/slab/decorative/terracotta/examine(mob/user)
	. = ..()
	if (tile_design_title)
		to_chat(user, SPAN_NOTICE("Tile design: [html_encode(tile_design_title)]."))
	else if (type == /obj/covers/stone/slab/decorative/terracotta)
		to_chat(user, SPAN_NOTICE("Use Design Floor Tile to paint a pattern on this tile."))

// Recheck on every editor upload: do not commit remotely, during saves, or on
// a commissioned ship whose crossing record cannot carry this decoration.
/// Returns TRUE when user may open the floor design on this tile.
/obj/covers/stone/slab/decorative/terracotta/proc/floor_design_access(mob/user)
	if (QDELETED(src) || !istype(user, /mob/living/human) || user.incapacitated() || !isturf(loc) || user.z != z || !user.Adjacent(src) || storey_out_of_reach(user, src))
		return FALSE
	if (type != /obj/covers/stone/slab/decorative/terracotta || !is_floor_cover() || incomplete || afloat || user.travel_held())
		return FALSE
	if (persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required)
		return FALSE
	return !travel_hold_guarding(user, src)

// Only the artist or staff may remove a finished design. Repainting therefore
// does not let another player silently overwrite somebody else's work.
/// Returns TRUE when user, the tile's designer or an admin, may strip the floor design.
/obj/covers/stone/slab/decorative/terracotta/proc/can_strip_floor_design(mob/user)
	return (user.ckey && user.ckey == tile_design_author) || user.client?.holder

/obj/covers/stone/slab/decorative/terracotta/verb/design_floor_tile()
	set name = "Design Floor Tile"
	set category = null
	set src in view(1)
	var/mob/user = usr
	if (!user?.client || !floor_design_access(user))
		return
	if (tile_design_pixels)
		to_chat(user, SPAN_NOTICE("This design is finished. Copy its design code, or strip it before painting a new pattern."))
		return
	var/obj/item/canvas/floor_tile/C = tile_design_editor
	if (!QDELETED(C) && C.editing?.client && painting_editors[C.editing] == C)
		if (C.editing == user)
			painting_open_editor(user, C)
		else
			to_chat(user, SPAN_WARNING("Someone is already painting this floor tile."))
		return
	if (!QDELETED(C))
		qdel(C)
	C = new(null)
	SET_WEAK_ON(C, target, src)
	tile_design_editor = C
	painting_open_editor(user, C)
	if (C.editing != user)
		qdel(C)
		tile_design_editor = null

/obj/covers/stone/slab/decorative/terracotta/verb/copy_floor_design()
	set name = "Copy Floor Design"
	set category = null
	set src in view(1)
	var/mob/user = usr
	if (!user?.client || !floor_design_access(user) || !tile_design_pixels)
		return
	design_code_show(user, tile_design_title, painting_design_code(FLOOR_PAINT_SIZE, FLOOR_PAINT_SIZE, tile_design_palette, tile_design_pixels), "Open Design Floor Tile on another terracotta floor, then paste this into Import. You still need the pigments.")

/obj/covers/stone/slab/decorative/terracotta/verb/strip_floor_design()
	set name = "Strip Floor Design"
	set category = null
	set src in view(1)
	var/mob/user = usr
	if (!user?.client || !floor_design_access(user) || !tile_design_pixels)
		return
	if (!can_strip_floor_design(user))
		to_chat(user, SPAN_WARNING("Only the artist or an admin may strip this design."))
		return
	if (WWinput(user, "Strip the finished pattern from this floor? The tiles will remain.", "Strip Floor Design", "Cancel", list("Strip", "Cancel")) != "Strip")
		return
	if (!floor_design_access(user) || !tile_design_pixels || !can_strip_floor_design(user))
		return
	log_game("[key_name(user)] stripped a floor design at ([x],[y],[z]).")
	tile_design_title = null
	tile_design_palette = null
	tile_design_pixels = null
	tile_design_author = null
	update_icon()

// Transparent base, full pigment colours. Render once for identical tiles;
// retain a bounded cache so browsing or changing designs cannot fill it forever.
/// Builds, and caches, the floor icon for a painted palette and packed pixel string. Returns null if invalid.
/proc/floor_design_icon(palette, packed)
	var/static/list/cache = null
	if (!istext(palette) || length(palette) > PAINT_MAX_COLOURS * 8 || !istext(packed) || length(packed) > FLOOR_PAINT_SIZE * FLOOR_PAINT_SIZE)
		return null
	var/key = "[palette]|[packed]"
	if (cache && cache[key])
		return cache[key]
	var/list/pal = painting_palette_list(palette)
	var/plain = pal && pal[1] == FLOOR_PAINT_BASE ? painting_unpack_for_palette(packed, FLOOR_PAINT_SIZE * FLOOR_PAINT_SIZE, pal) : null
	if (!plain || !painting_max_index(plain))
		return null
	var/icon/I = icon('icons/turf/flooring/terracotta.dmi', "terracotta")
	I.Blend("#00000000", ICON_MULTIPLY)
	for (var/row = 0, row < FLOOR_PAINT_SIZE, row++)
		var/pixel_y = 32 - row * 2
		for (var/col = 0, col < FLOOR_PAINT_SIZE, col++)
			var/i = row * FLOOR_PAINT_SIZE + col + 1
			var/index = hex2num(copytext(plain, i, i + 1))
			if (index)
				I.DrawBox(pal[index + 1], col * 2 + 1, pixel_y - 1, col * 2 + 2, pixel_y)
	LAZYINITLIST(cache)
	if (length(cache) >= FLOOR_PAINT_CACHE_MAX)
		cache.Cut(1, 2)
	cache[key] = I
	return I

/obj/item/canvas/floor_tile
	name = "terracotta floor pattern"
	should_save = FALSE
	format = "floor tile"
	format_weight = 0
	needs_easel = FALSE
	canvas_w = FLOOR_PAINT_SIZE
	canvas_h = FLOOR_PAINT_SIZE
	base_colour = FLOOR_PAINT_BASE
	title = "Terracotta Pattern"
	var/tmp/obj/covers/stone/slab/decorative/terracotta/target = null

/obj/item/canvas/floor_tile/persistence_runtime_var(key)
	return key == "target" || ..()

/obj/item/canvas/floor_tile/refresh_small()
	return TRUE

/obj/item/canvas/floor_tile/update_icon()
	return

/obj/item/canvas/floor_tile/accept_painting(mob/user, packed, palette_text, finish, new_title, imported = FALSE)
	if (!target?.floor_design_access(user) || target.tile_design_editor != src || target.tile_design_pixels)
		return "You can no longer paint this tile."
	if (finish)
		var/plain = painting_unpack(packed, FLOOR_PAINT_SIZE * FLOOR_PAINT_SIZE)
		if (plain && !painting_max_index(plain))
			return "Add a pigment colour before finishing the design."
	return ..()

/obj/item/canvas/floor_tile/on_finished(mob/user)
	painting_registry -= src
	if (!QDELETED(target) && target.tile_design_editor == src)
		target.tile_design_title = title
		target.tile_design_palette = palette
		target.tile_design_pixels = paint_data
		target.tile_design_author = user.ckey
		target.tile_design_editor = null
		target.update_icon()
	qdel(src)

/obj/item/canvas/floor_tile/editor_closed()
	if (!QDELETED(target) && target.tile_design_editor == src)
		target.tile_design_editor = null
	if (!QDELETED(src))
		qdel(src)

#undef FLOOR_PAINT_SIZE
#undef FLOOR_PAINT_BASE
#undef FLOOR_PAINT_CACHE_MAX
