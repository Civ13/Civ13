// Gardens and topiary (home decoration plan, phase 4, C8; Val 2026-11-16).
// - A knife used on a bush (help intent) takes a hedge cutting; planted in
//   earth it grows into a hedge, and a knife on the hedge clips it into a
//   ball, cone, spiral, tiers or a bird. A clipped hedge grows shaggy again
//   after TOPIARY_REGROW_DAYS real days unless it is clipped once more.
// - A flower bed (a raised bed in a wood edging) takes flower seeds - rose,
//   sunflower, chamomile or dandelion - in a colour the flower can have, and
//   blooms while it is watered. Dry for FLOWER_BED_DRY_DAYS real days, it wilts
//   until watered again; rain waters a bed under open sky.
// A clipped hedge and a blooming bed count as art for mood and for a home.
// Art by Fable (icons/obj/topiary.dmi; tests/sprites/create_topiary.py).

#define TOPIARY_REGROW_DAYS 10
#define TOPIARY_CUTTING_GAP 6000 // ten minutes between cuttings from one bush
#define TOPIARY_CLIP_TIME 80
#define FLOWER_BED_DRY_DAYS 3
#define FLOWER_BED_WATER 10 // units of water a watering uses

// shape -> name shown
/// Returns the table of topiary shapes with their names.
/proc/topiary_shape_table()
	var/static/list/shapes
	if (!shapes)
		shapes = list("ball" = "ball", "cone" = "cone", "spiral" = "spiral", "tiers" = "tiered", "bird" = "bird")
	return shapes

/// Returns what the clipped topiary shape looks like, for the shape picker.
/proc/topiary_shape_desc(shape)
	switch (shape)
		if ("ball")
			return "A round, even ball of leaves."
		if ("cone")
			return "A tall cone that narrows to a point."
		if ("spiral")
			return "A spiral that winds up around the stem."
		if ("tiers")
			return "Three stacked tiers, widest at the base."
		if ("bird")
			return "A bird perched on a clipped base."
	return ""

// flower -> list(seed path, colour name -> hex)
/// Returns the table of flower bed species with their seed types and colours.
/proc/flower_bed_species()
	var/static/list/species
	if (!species)
		species = list(
			"rose" = list(/obj/item/stack/farming/seeds/rose, list("red" = "#c2253a", "pink" = "#e88aa8", "white" = "#f2efe6", "yellow" = "#f0cd3c", "orange" = "#ea8a32")),
			"sunflower" = list(/obj/item/stack/farming/seeds/sunflower, list("yellow" = "#f2c42b", "orange" = "#e5882c")),
			"chamomile" = list(/obj/item/stack/farming/seeds/chamomile, list("white" = "#f4f1e4")),
			"dandelion" = list(/obj/item/stack/farming/seeds/dandelion, list("yellow" = "#f1d531")),
		)
	return species

// Earth a hedge or bed can be dug into.
/// Returns TRUE when turf T is grass or dirt that a garden can grow on.
/proc/garden_soil(turf/T)
	return istype(T, /turf/floor/grass) || istype(T, /turf/floor/dirt)

// Room for a hedge or a bed: nothing dense and no other garden piece.
/// Returns TRUE when turf T is free of obstacles for a garden feature.
/proc/garden_clear(turf/T)
	if (!T || T.density || (storey_locate_at(/obj/structure/topiary, T, 0)) || (storey_locate_at(/obj/structure/flower_bed, T, 0)))
		return FALSE
	for (var/obj/structure/S in storey_contents_at(T, 0))
		if (S.density)
			return FALSE
	return TRUE

/// Returns how many days have passed since the real time stamp.
/proc/garden_days_since(stamp)
	return isnum(stamp) ? (world.realtime - stamp) / 864000 : 0

// --- Hedges -------------------------------------------------------------------

/obj/structure/wild/bush/var/tmp/next_cutting = 0

/obj/structure/wild/bush/attackby(obj/item/W, mob/user)
	if (!is_tool(W, TOOL_KNIFE) || user.a_intent != I_HELP)
		return ..()
	if (world.time < next_cutting)
		to_chat(user, SPAN_WARNING("This bush has had a cutting taken lately."))
		return
	next_cutting = world.time + TOPIARY_CUTTING_GAP
	user.do_attack_animation(src)
	var/obj/item/hedge_cutting/C = new(get_turf(user))
	user.put_in_hands(C)
	to_chat(user, SPAN_NOTICE("You take a cutting from \the [src]. Plant it in earth to grow a hedge."))

/obj/item/hedge_cutting
	name = "hedge cutting"
	desc = "A leafy cutting from a bush. Use it on grass or earth to plant a hedge you can clip into shape."
	icon = 'icons/obj/topiary.dmi'
	icon_state = "hedge_untrimmed"
	w_class = ITEM_SIZE_SMALL
	flammable = TRUE

/obj/item/hedge_cutting/afterattack(atom/target, mob/user, proximity_flag, params)
	if (!proximity_flag)
		return
	var/turf/T = get_turf(target)
	if (!garden_soil(T))
		to_chat(user, SPAN_WARNING("Plant it in grass or earth."))
		return
	if (!garden_clear(T))
		to_chat(user, SPAN_WARNING("There is something in the way."))
		return
	if (!do_after(user, 30, T) || QDELETED(src) || loc != user || !garden_clear(T))
		return
	new /obj/structure/topiary(T)
	user.visible_message(SPAN_NOTICE("[user] plants a hedge."), SPAN_NOTICE("You plant the hedge."))
	qdel(src)

// Only currently clipped hedges need checking; untrimmed ones never tick.
var/global/list/clipped_topiaries // lazy (GLOBALS RULE)

/proc/topiary_regrowth_step()
	if (!clipped_topiaries)
		return
	// Refreshing an expired hedge takes it out of this list.
	for (var/i = clipped_topiaries.len, i >= 1, i--)
		var/obj/structure/topiary/H = clipped_topiaries[i]
		if (!H.kept_shape())
			H.update_icon()

/obj/structure/topiary
	name = "hedge"
	desc = "A leafy hedge. A knife clips it into shape."
	icon = 'icons/obj/topiary.dmi'
	icon_state = "hedge_untrimmed"
	anchored = TRUE
	density = TRUE
	opacity = FALSE
	flammable = TRUE
	layer = 3.1
	var/shape = null // a topiary_shape_table() key once clipped
	var/clipped_at = null // world.realtime of the last clipping
	var/clipped_by = null

/obj/structure/topiary/New()
	..()
	update_icon()

/obj/structure/topiary/after_load()
	..()
	update_icon()

/obj/structure/topiary/Destroy()
	if (clipped_topiaries)
		clipped_topiaries -= src
		if (!length(clipped_topiaries))
			clipped_topiaries = null
	return ..()

// The shape while it is still kept, or null once it has grown shaggy.
/// Returns the clipped shape of the topiary, or null when it has grown out.
/obj/structure/topiary/proc/kept_shape()
	if (!(shape in topiary_shape_table()))
		return null
	if (garden_days_since(clipped_at) >= TOPIARY_REGROW_DAYS)
		return null
	return shape

/obj/structure/topiary/update_icon()
	var/kept = kept_shape()
	icon_state = kept ? "topiary_[kept]" : "hedge_untrimmed"
	name = kept ? "[topiary_shape_table()[kept]] topiary" : "hedge"
	if (kept)
		LAZYINITLIST(clipped_topiaries)
		clipped_topiaries |= src
	else
		LAZYREMOVE(clipped_topiaries, src)

/obj/structure/topiary/examine(mob/user)
	update_icon()
	..()
	if (kept_shape())
		to_chat(user, "Clipped into a [topiary_shape_table()[shape]][clipped_by ? " by [clipped_by]" : ""]. It will grow shaggy in about [max(1, round(TOPIARY_REGROW_DAYS - garden_days_since(clipped_at)))] day\s unless clipped again.")
	else if (shape)
		to_chat(user, "It has grown out of its [topiary_shape_table()[shape] || "old"] shape. A knife can clip it back.")

/obj/structure/topiary/attackby(obj/item/W, mob/user)
	if (!is_tool(W, TOOL_KNIFE))
		return ..()
	var/list/names = list()
	var/list/rows = list()
	var/kept = kept_shape()
	for (var/key in topiary_shape_table())
		var/shape_name = topiary_shape_table()[key]
		names[shape_name] = key
		rows += list(picker_option(shape_name, topiary_shape_desc(key), list(icon, "topiary_[key]"), list("About [TOPIARY_CLIP_TIME / 10] s", "Keeps for [TOPIARY_REGROW_DAYS] days") + (kept == key ? list("Its shape now") : list())))
	var/pick = pick_option(user, "Clip the hedge into which shape? It grows shaggy again unless it is clipped once more.", "Topiary", rows, kept ? topiary_shape_table()[kept] : null)
	if (!(pick in names) || QDELETED(src) || !Adjacent(user) || W.loc != user)
		return
	user.visible_message(SPAN_NOTICE("[user] starts clipping \the [src]."), SPAN_NOTICE("You start clipping \the [src]."))
	if (!do_after(user, TOPIARY_CLIP_TIME, src) || QDELETED(src) || W.loc != user)
		return
	shape = names[pick]
	clipped_at = world.realtime
	clipped_by = user.real_name
	update_icon()
	to_chat(user, SPAN_NOTICE("You clip \the [src] into a [pick] shape."))

// --- Flower beds ------------------------------------------------------------------

// Only planted beds need the existing weather tick; no scan of the map or
// dependency on someone examining the bed while a rain front passes.
var/global/list/weathered_flower_beds // lazy (GLOBALS RULE)

/proc/flower_beds_weather_step()
	for (var/obj/structure/flower_bed/B in weathered_flower_beds)
		if (B.blooming() != B.bloom_on_display)
			B.update_icon()

/obj/structure/flower_bed
	name = "flower bed"
	desc = "A raised bed of earth in a low wooden edging. Plant flower seeds in it, then keep it watered."
	icon = 'icons/obj/topiary.dmi'
	icon_state = "flowerbed_soil"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	flammable = TRUE
	layer = 2.1
	not_movable = TRUE
	var/flower = null // a flower_bed_species() key
	var/bloom = null // colour name
	var/watered_at = null // world.realtime of the last watering
	var/planted_by = null
	var/tmp/bloom_on_display = FALSE

/obj/structure/flower_bed/New()
	..()
	update_icon()

// A new bed starts watered; a restored one keeps the watering it was saved with (persistence/restore_contract.dm).
/obj/structure/flower_bed/on_runtime_spawn()
	..()
	if (!watered_at)
		watered_at = world.realtime

/obj/structure/flower_bed/after_load()
	..()
	update_icon()

/obj/structure/flower_bed/Destroy()
	if (weathered_flower_beds)
		weathered_flower_beds -= src
	return ..()

/obj/structure/flower_bed/persistence_runtime_var(key)
	return key == "overlays" || key == "bloom_on_display" || ..()

/// Returns the colour of the flower bed's current bloom, or null.
/obj/structure/flower_bed/proc/bloom_hex()
	var/list/S = flower_bed_species()[flower]
	return S ? S[2][bloom] : null

/// Returns TRUE when the bed is outdoors in wet weather.
/obj/structure/flower_bed/proc/rained_on()
	var/turf/T = get_turf(src)
	var/area/A = get_area(T)
	if (!A || A.location != AREA_OUTSIDE || A.is_void_area || (locate(/obj/roof) in T) || under_canopy(T, src) || storey_covered(src)) // a loft or balcony over it (loft_storeys.dm)
		return FALSE
	var/falling = weather_look_at(T)
	return findtext(falling, "rain") || falling == "monsoon"

/// Returns TRUE when the bed has a bloom and was watered recently enough.
/obj/structure/flower_bed/proc/blooming()
	if (!bloom_hex())
		return FALSE
	if (rained_on())
		watered_at = world.realtime
	return garden_days_since(watered_at) < FLOWER_BED_DRY_DAYS

/obj/structure/flower_bed/update_icon()
	overlays.Cut()
	if (!bloom_hex())
		LAZYREMOVE(weathered_flower_beds, src)
		bloom_on_display = FALSE
		name = "flower bed"
		return
	LAZYINITLIST(weathered_flower_beds)
	weathered_flower_beds |= src
	bloom_on_display = blooming()
	if (!bloom_on_display)
		overlays += image(icon, "flowerbed_wilted")
		name = "wilted [flower] bed"
		return
	overlays += image(icon, "flowerbed_leaves")
	var/image/B = image(icon, "flowerbed_bloom")
	B.color = bloom_hex()
	overlays += B
	name = "bed of [bloom] [flower]s"

/obj/structure/flower_bed/examine(mob/user)
	update_icon()
	..()
	if (!bloom_hex())
		to_chat(user, "Nothing is planted in it yet.")
	else if (blooming())
		to_chat(user, "It is in bloom[planted_by ? ", planted by [planted_by]" : ""]. It wants watering within [max(1, round(FLOWER_BED_DRY_DAYS - garden_days_since(watered_at)))] day\s.")
	else
		to_chat(user, SPAN_WARNING("It has dried out and wilted. Water it to bring it back."))

/obj/structure/flower_bed/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/farming/seeds))
		plant_seeds(W, user)
		return
	if (istype(W, /obj/item/weapon/reagent_containers) && W.reagents)
		if (!W.is_open_container())
			to_chat(user, SPAN_WARNING("Open \the [W] before watering the bed."))
			return
		if (!W.reagents.has_reagent("water", FLOWER_BED_WATER))
			to_chat(user, SPAN_WARNING("You need at least [FLOWER_BED_WATER] units of water to water the bed."))
			return
		W.reagents.remove_reagent("water", FLOWER_BED_WATER)
		watered_at = world.realtime
		update_icon()
		to_chat(user, SPAN_NOTICE("You water \the [src]."))
		return
	if (is_tool(W, TOOL_SHOVEL) && flower)
		flower = null
		bloom = null
		update_icon()
		to_chat(user, SPAN_NOTICE("You dig the flowers out of \the [src]."))
		return
	return ..()

/// Plants seeds S in the bed for user. Returns TRUE when they were planted.
/obj/structure/flower_bed/proc/plant_seeds(obj/item/stack/farming/seeds/S, mob/user)
	if (flower)
		to_chat(user, SPAN_WARNING("Flowers already grow here. Dig them out with a shovel first."))
		return FALSE
	var/list/species = flower_bed_species()
	var/kind = null
	for (var/name in species)
		if (istype(S, species[name][1]))
			kind = name
	if (!kind)
		to_chat(user, SPAN_WARNING("Only roses, sunflowers, chamomile and dandelions grow in a flower bed."))
		return FALSE
	var/list/colours = species[kind][2]
	var/pick = colours[1]
	if (colours.len > 1)
		var/list/rows = list()
		for (var/colour in colours)
			var/list/bloom_picture = list(list(icon, "flowerbed_soil", null), list(icon, "flowerbed_leaves", null), list(icon, "flowerbed_bloom", colours[colour]))
			rows += list(picker_option(colour, "A bed of [colour] [kind]s.", picker_layers(bloom_picture), list("1 seed", "Water every [FLOWER_BED_DRY_DAYS] days"), null, null, list(colours[colour])))
		pick = pick_option(user, "Which colour of [kind] should bloom?", "Flower bed", rows)
	if (!(pick in colours) || QDELETED(S) || S.loc != user || flower || !S.use(1))
		return FALSE
	flower = kind
	bloom = pick
	watered_at = world.realtime
	planted_by = user.real_name
	update_icon()
	to_chat(user, SPAN_NOTICE("You plant [pick] [kind]s in \the [src]."))
	return TRUE

// Kept topiary and a blooming bed count as art (mood_living.dm).
/// Returns TRUE when S is a kept topiary or a blooming flower bed.
/proc/garden_is_art(obj/S)
	if (istype(S, /obj/structure/topiary))
		var/obj/structure/topiary/T = S
		return !isnull(T.kept_shape())
	if (istype(S, /obj/structure/flower_bed))
		var/obj/structure/flower_bed/B = S
		return B.blooming()
	return FALSE

#undef TOPIARY_REGROW_DAYS
#undef TOPIARY_CUTTING_GAP
#undef TOPIARY_CLIP_TIME
#undef FLOWER_BED_DRY_DAYS
#undef FLOWER_BED_WATER
