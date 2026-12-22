// Wild forage and a fuller forest floor.
//
// Forage patches are wild food plants that grow where their environment
// suits them: wild garlic and fiddleheads in shady woods, chanterelles deep
// among trees, acorns fallen under trees in autumn, nettles by water or
// woods, cattails beside fresh water, and fire morels only on ground a fire
// burned recently. Pick a handful by hand (help intent). Raw they give a
// little; roasted on a fire or in an oven (the ordinary roasting rule, five
// times the nourishment) they make a proper meal. A patch regrows a portion
// every 20 minutes while in season; fire morels never regrow.
//
// The forest floor fills in: on ecology worlds the flora regrowth worker
// adds ferns, tall grass, bushes and forage patches to unseen open ground
// among trees, a few at a time, until each spot holds a little undergrowth.
// Saved worlds green up gradually; nothing ever scans the world.

#define FORAGE_PORTIONS 3
#define FORAGE_REGROW (20 MINUTES)
#define FORAGE_VIEW_MARGIN 12
#define FORAGE_BURN_MEMORY (6 HOURS) // fire morels can come up this long after a fire
#define FORAGE_BURN_SITES_MAX 200
#define FOREST_FLOOR_SAMPLES 150 // turf samples per cycle
#define FOREST_FLOOR_TREES 5 // trees within 3 tiles that make a spot forest
#define FOREST_FLOOR_FULL 3 // undergrowth in a 3x3 that counts as full
#define FOREST_GROVE_CELL 14 // tiles per grove noise cell
#define FOREST_GROVE_CORE 0.62
#define FOREST_GROVE_EDGE 0.45

/obj/map_metadata
	var/forest_floor_per_cycle = 12 // undergrowth placed per minute at most
	var/wild_forage_cap = 400 // forage patches on the map at most

var/global/list/wild_forage_list = null // placed forage patches, built when the first one grows
var/global/list/forage_burn_sites = null // turf -> world.time, recent grass fires
var/global/list/forage_prototypes = null // path -> unplaced patch used to judge sites

/////////////////////////////// Forage patches ///////////////////////////////

/obj/structure/wild/forage
	name = "wild forage"
	desc = "Something edible growing wild."
	icon = 'icons/obj/flora/wild_forage.dmi'
	icon_state = "wild_garlic"
	opacity = FALSE
	density = FALSE
	health = 10
	maxhealth = 10
	var/base_state = "wild_garlic"
	var/portions = FORAGE_PORTIONS
	var/yield_type = null
	var/list/climates = list("temperate")
	var/list/seasons = list(SEASON_SPRING, SEASON_SUMMER)
	var/seed_weight = 3 // relative chance among the patches that fit a spot
	var/regrows = TRUE
	var/forage_hint = "Eat it raw for a little, or roast it for a proper meal."
	var/tmp/regrow_pending = FALSE
	var/tmp/pick_busy = FALSE

/obj/structure/wild/forage/New()
	..()
	if (!isturf(loc))
		return // a prototype judging sites, never placed
	LAZYINITLIST(wild_forage_list)
	wild_forage_list |= src
	update_icon()
	schedule_regrowth()

/obj/structure/wild/forage/after_load()
	. = ..()
	LAZYINITLIST(wild_forage_list)
	wild_forage_list |= src
	update_icon()
	schedule_regrowth()

/obj/structure/wild/forage/Destroy()
	LAZYREMOVE(wild_forage_list, src)
	return ..()

/obj/structure/wild/forage/Del()
	LAZYREMOVE(wild_forage_list, src)
	..()

/obj/structure/wild/forage/get_saved_vars()
	. = ..()
	// Wild objects save an allowlist; the portions left are part of the patch.
	. |= "portions"

/obj/structure/wild/forage/persistence_runtime_var(key)
	return key == "regrow_pending" || key == "pick_busy" || ..()

/// Returns TRUE when the patch is out of season and offers nothing.
/obj/structure/wild/forage/proc/forage_dormant()
	return !(season in seasons) || radiation >= 15

/obj/structure/wild/forage/update_icon()
	icon_state = (portions > 0 && !forage_dormant()) ? base_state : "[base_state]_bare"

/// Schedules one portion to regrow, unless one is already pending or the patch is full.
/obj/structure/wild/forage/proc/schedule_regrowth()
	if (!regrows || regrow_pending || portions >= FORAGE_PORTIONS)
		return
	regrow_pending = TRUE
	addtimer(CALLBACK(src, PROC_REF(regrow_portion)), FORAGE_REGROW)

/// Timer callback: regrows one portion in season and schedules the next.
/obj/structure/wild/forage/proc/regrow_portion()
	if (QDELETED(src))
		return
	regrow_pending = FALSE
	if (!isnum(portions) || portions < 0)
		portions = 0
	if (!forage_dormant() && portions < FORAGE_PORTIONS)
		portions++
	update_icon()
	schedule_regrowth()

/obj/structure/wild/forage/examine(mob/user, distance = -1)
	..()
	if (forage_dormant())
		to_chat(user, SPAN_NOTICE("It is out of season; there is nothing worth picking."))
	else if (portions > 0)
		to_chat(user, SPAN_NOTICE("You could pick some by hand. [forage_hint]"))
	else if (regrows)
		to_chat(user, SPAN_NOTICE("It has been picked bare and is growing back."))
	else
		to_chat(user, SPAN_NOTICE("It has been picked bare."))

/obj/structure/wild/forage/attack_hand(mob/user)
	if (!user || user.a_intent != I_HELP || !ishuman(user))
		return ..()
	pick_forage(user)
	return TRUE

/// Has user start picking a portion. Returns the food picked, or FALSE.
/obj/structure/wild/forage/proc/pick_forage(mob/user)
	user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
	if (pick_busy || QDELETED(src) || !isturf(loc) || !user.Adjacent(src) || user.stat != CONSCIOUS || user.incapacitated())
		return FALSE
	if (forage_dormant())
		to_chat(user, SPAN_NOTICE("\The [src] is out of season; there is nothing worth picking."))
		return FALSE
	if (portions <= 0)
		to_chat(user, SPAN_NOTICE("\The [src] has been picked bare."))
		return FALSE
	pick_busy = TRUE
	user.visible_message(SPAN_NOTICE("[user] starts gathering \the [src]."), SPAN_NOTICE("You start gathering \the [src]."))
	var/completed = do_after(user, 25, src)
	if (QDELETED(src))
		return FALSE
	pick_busy = FALSE
	if (!completed || QDELETED(user) || !user.Adjacent(src))
		return FALSE
	return finish_pick(user)

/// Gives user one portion after the wait. Returns the food, or FALSE.
/obj/structure/wild/forage/proc/finish_pick(mob/user)
	if (QDELETED(src) || !user || portions <= 0 || forage_dormant() || !ispath(yield_type))
		return FALSE
	if (persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required)
		to_chat(user, SPAN_WARNING("You cannot gather food during persistence operations."))
		return FALSE
	portions--
	var/obj/item/F = new yield_type(get_turf(user))
	user.put_in_hands(F)
	to_chat(user, SPAN_NOTICE("You gather [F]."))
	if (portions <= 0 && !regrows)
		qdel(src)
		return F
	update_icon()
	schedule_regrowth()
	return F

/// Returns TRUE when T suits this patch type in climate (not season or occupancy).
/obj/structure/wild/forage/proc/site_fits(turf/T, climate)
	return (climate in climates)

/obj/structure/wild/forage/wild_garlic
	name = "wild garlic"
	desc = "Broad green leaves and starry white flowers that smell strongly of garlic. It carpets shady woods in spring."
	base_state = "wild_garlic"
	yield_type = /obj/item/weapon/reagent_containers/food/snacks/grown/wild_forage/wild_garlic

/obj/structure/wild/forage/wild_garlic/site_fits(turf/T, climate)
	return ..() && forage_trees_near(T, 2) >= 2

/obj/structure/wild/forage/nettle
	name = "stinging nettles"
	desc = "A clump of stinging nettles. The young tops are good to eat once cooked; raw, they sting."
	base_state = "nettle"
	climates = list("temperate", "taiga")
	seasons = list(SEASON_SPRING, SEASON_SUMMER, SEASON_FALL)
	yield_type = /obj/item/weapon/reagent_containers/food/snacks/grown/wild_forage/nettle

/obj/structure/wild/forage/nettle/site_fits(turf/T, climate)
	return ..() && (forage_water_near(T, 3) || forage_trees_near(T, 2) >= 1)

/obj/structure/wild/forage/chanterelle
	name = "chanterelles"
	desc = "Golden funnel-shaped mushrooms in the leaf litter. They only grow deep among trees."
	base_state = "chanterelle"
	climates = list("temperate", "taiga", "jungle")
	seasons = list(SEASON_SUMMER, SEASON_FALL, SEASON_WET)
	yield_type = /obj/item/weapon/reagent_containers/food/snacks/grown/wild_forage/chanterelles

/obj/structure/wild/forage/chanterelle/site_fits(turf/T, climate)
	return ..() && forage_trees_near(T, 2) >= 3

/obj/structure/wild/forage/fire_morel
	name = "fire morels"
	desc = "Honeycomb-capped morels pushing up through ash. They only come up where a fire has burned, and only for a while."
	base_state = "fire_morel"
	climates = list("temperate", "taiga")
	seasons = list(SEASON_SPRING, SEASON_SUMMER, SEASON_FALL)
	portions = 2
	regrows = FALSE
	seed_weight = 0 // only the burn-site pass grows them
	forage_hint = "Raw morels upset the stomach; roast them first."
	yield_type = /obj/item/weapon/reagent_containers/food/snacks/grown/wild_forage/morels

/obj/structure/wild/forage/fire_morel/site_fits(turf/T, climate)
	return ..() && (locate(/turf/floor/dirt/burned) in range(1, T))

/obj/structure/wild/forage/acorns
	name = "fallen acorns"
	desc = "Acorns scattered in the leaf litter under a tree. Bitter raw; roasted, they are rich and filling."
	base_state = "acorns"
	seasons = list(SEASON_FALL)
	forage_hint = "Raw acorns are bitter; roast them."
	yield_type = /obj/item/weapon/reagent_containers/food/snacks/grown/wild_forage/acorns

/obj/structure/wild/forage/acorns/site_fits(turf/T, climate)
	return ..() && forage_trees_near(T, 1) >= 1

/obj/structure/wild/forage/cattail
	name = "cattails"
	desc = "Tall cattails at the water's edge. Their starchy roots are edible, best roasted."
	base_state = "cattail"
	climates = list("temperate", "taiga", "jungle", "savanna", "semiarid")
	seasons = list(SEASON_SPRING, SEASON_SUMMER, SEASON_FALL, SEASON_WET, SEASON_DRY)
	yield_type = /obj/item/weapon/reagent_containers/food/snacks/grown/wild_forage/cattail_root

/obj/structure/wild/forage/cattail/site_fits(turf/T, climate)
	return ..() && forage_water_near(T, 1)

/obj/structure/wild/forage/fiddlehead
	name = "fiddlehead ferns"
	desc = "Young ferns with tightly curled heads, found on the forest floor in spring."
	base_state = "fiddlehead"
	climates = list("temperate", "taiga", "jungle")
	seasons = list(SEASON_SPRING, SEASON_WET)
	forage_hint = "Raw fiddleheads are bitter; roast them."
	yield_type = /obj/item/weapon/reagent_containers/food/snacks/grown/wild_forage/fiddleheads

/obj/structure/wild/forage/fiddlehead/site_fits(turf/T, climate)
	return ..() && forage_trees_near(T, 2) >= 2

/////////////////////////////// Forest floor scenery ///////////////////////////////

/obj/structure/wild/fern
	name = "ferns"
	desc = "Lush ferns covering the forest floor."
	icon = 'icons/obj/flora/wild_forage.dmi'
	icon_state = "fern1"
	opacity = FALSE
	density = FALSE
	health = 15
	maxhealth = 15

/obj/structure/wild/fern/New()
	..()
	if (!restoring)
		icon_state = "fern[rand(1,3)]"

/obj/structure/wild/fern/get_saved_vars()
	. = ..()
	. |= "icon_state"

/////////////////////////////// Food ///////////////////////////////

/obj/item/weapon/reagent_containers/food/snacks/grown/wild_forage
	name = "wild greens"
	icon = 'icons/obj/food/wild_forage.dmi'
	icon_state = "wild_garlic"
	roasted_icon = 'icons/obj/food/wild_forage.dmi'
	nutriment_amt = 1
	nutriment_desc = list("greens" = 1)
	satisfaction = 1
	decay = 20*600

/obj/item/weapon/reagent_containers/food/snacks/grown/wild_forage/wild_garlic
	name = "wild garlic"
	desc = "A handful of wild garlic leaves. Fine raw, better wilted over a fire."
	icon_state = "wild_garlic"
	roasted_icon_state = "wild_garlic_roasted"
	nutriment_desc = list("garlic" = 1)

/obj/item/weapon/reagent_containers/food/snacks/grown/wild_forage/nettle
	name = "nettle tops"
	desc = "Young nettle tops. They sting raw; cooked, the sting is gone."
	icon_state = "nettle_leaves"
	roasted_icon_state = "nettle_leaves_roasted"
	satisfaction = -2
	nutriment_desc = list("stinging greens" = 1)

/obj/item/weapon/reagent_containers/food/snacks/grown/wild_forage/chanterelles
	name = "chanterelles"
	desc = "A handful of golden chanterelle mushrooms. Better seared."
	icon_state = "chanterelles"
	roasted_icon_state = "chanterelles_roasted"
	nutriment_desc = list("mushroom" = 1)

/obj/item/weapon/reagent_containers/food/snacks/grown/wild_forage/morels
	name = "morels"
	desc = "Honeycomb-capped morels. Raw they upset the stomach; roast them first."
	icon_state = "morels"
	roasted_icon_state = "morels_roasted"
	satisfaction = 2
	nutriment_desc = list("earthy mushroom" = 1)

/obj/item/weapon/reagent_containers/food/snacks/grown/wild_forage/morels/New()
	..()
	// Raw morels are mildly toxic. Roasting clears food poisoning.
	if (!restoring)
		reagents.add_reagent("food_poisoning", 2)

/obj/item/weapon/reagent_containers/food/snacks/grown/wild_forage/acorns
	name = "acorns"
	desc = "A handful of acorns. Bitter with tannin raw; roasted, they are rich and filling."
	icon_state = "acorns"
	roasted_icon_state = "acorns_roasted"
	nutriment_amt = 2
	satisfaction = -4
	nutriment_desc = list("bitter nut" = 1)
	decay = 90*600

/obj/item/weapon/reagent_containers/food/snacks/grown/wild_forage/cattail_root
	name = "cattail root"
	desc = "A pale, fibrous cattail rhizome full of starch. Chewy raw; roasted, it is soft and filling."
	icon_state = "cattail_root"
	roasted_icon_state = "cattail_root_roasted"
	nutriment_amt = 2
	satisfaction = -1
	nutriment_desc = list("starchy root" = 1)
	decay = 40*600

/obj/item/weapon/reagent_containers/food/snacks/grown/wild_forage/fiddleheads
	name = "fiddleheads"
	desc = "Curled young fern shoots. Bitter raw; roast them."
	icon_state = "fiddleheads"
	roasted_icon_state = "fiddleheads_roasted"
	satisfaction = -2
	nutriment_desc = list("bitter greens" = 1)

/////////////////////////////// Environment ///////////////////////////////

/// Returns how many trees stand within r tiles of T.
/proc/forage_trees_near(turf/T, r)
	. = 0
	for (var/obj/structure/wild/W in range(r, T))
		if (tree_clearance_type(W.type))
			.++

/// Returns TRUE when fresh, shallow water lies within r tiles of T.
/proc/forage_water_near(turf/T, r)
	for (var/turf/W in range(r, T))
		if (ecology_ground(W) == ECO_WATER)
			return TRUE
	return FALSE

/// Returns how much non-tree wild growth (bushes, grass, ferns, patches) is within r tiles of T.
/proc/forest_floor_clutter(turf/T, r = 1)
	. = 0
	for (var/obj/structure/wild/W in range(r, T))
		if (!tree_clearance_type(W.type) && !W.density)
			.++

/// Records a grass fire at T, where fire morels may later come up.
/proc/forage_note_burn(turf/T)
	if (!T)
		return
	if (!forage_burn_sites)
		forage_burn_sites = list()
	if (!(T in forage_burn_sites) && forage_burn_sites.len >= FORAGE_BURN_SITES_MAX)
		forage_burn_sites.Cut(1, 2)
	forage_burn_sites[T] = world.time

/// Returns the reason T cannot take new undergrowth, or null when it can.
/proc/forest_floor_site_error(turf/T)
	if (!(flora_ground(T) & (ECO_GRASS | ECO_DIRT)))
		return "ground"
	var/climate = ecology_outdoor_climate(T)
	if (!(climate in list("temperate", "taiga", "jungle", "tundra")))
		return "habitat"
	if (!istype(T, /turf/floor))
		return "ground"
	var/turf/floor/F = T
	if (!F.isemptyfloor() || (locate(/mob/living) in T) || (locate(/obj/item) in T) || (locate(/obj/roof) in T)) // any storey: nothing wild grows under a building
		return "occupied"
	if (ecology_visible_to_players(T, FORAGE_VIEW_MARGIN))
		return "seen"
	if (flora_near_settlement(T))
		return "settled"
	return null

/// Returns the forage patch types that fit T now (climate, season, surroundings), weighted.
/proc/forage_types_for(turf/T, climate)
	. = list()
	for (var/path in subtypesof(/obj/structure/wild/forage))
		var/obj/structure/wild/forage/P = forage_prototype(path)
		if (P.seed_weight > 0 && forage_fits(path, T, climate))
			.[path] = P.seed_weight

/// Returns the unplaced patch of type path used to judge sites, made once.
/proc/forage_prototype(path)
	if (!forage_prototypes)
		forage_prototypes = list()
	var/obj/structure/wild/forage/P = forage_prototypes[path]
	if (!P)
		P = new path(null)
		forage_prototypes[path] = P
	return P

/// Returns TRUE when a patch of type path would grow on T now (climate, season, surroundings).
/proc/forage_fits(path, turf/T, climate)
	var/obj/structure/wild/forage/P = forage_prototype(path)
	return (season in P.seasons) && P.site_fits(T, climate)

/// Grows one forest-floor plant on T, a forage patch now and then. Returns it or null.
/proc/forest_floor_grow(turf/T)
	var/climate = ecology_outdoor_climate(T)
	if (prob(15) && LAZYLEN(wild_forage_list) < (map ? map.wild_forage_cap : 400))
		var/list/fits = forage_types_for(T, climate)
		if (fits.len)
			var/path = pickweight(fits)
			return new path(T)
	var/list/pool
	switch (climate)
		if ("temperate")
			pool = list(/obj/structure/wild/fern = 4, /obj/structure/wild/tallgrass = 3, /obj/structure/wild/smallbush = 2, /obj/structure/wild/flowers = 1)
		if ("taiga")
			pool = list(/obj/structure/wild/fern = 3, /obj/structure/wild/smallbush = 3, /obj/structure/wild/tallgrass = 1)
		if ("jungle")
			pool = list(/obj/structure/wild/fern = 3, /obj/structure/wild/junglebush = 3, /obj/structure/wild/tallgrass = 2)
		if ("tundra")
			pool = list(/obj/structure/wild/smallbush = 1)
	if (!pool)
		return null
	var/path = pickweight(pool)
	return new path(T)

/// Grows fire morels by recent grass fires, outside winter. Returns how many grew.
/proc/forage_burn_cycle()
	if (!forage_burn_sites || !forage_burn_sites.len)
		return 0
	. = 0
	for (var/turf/T in forage_burn_sites.Copy())
		if (world.time - forage_burn_sites[T] > FORAGE_BURN_MEMORY)
			forage_burn_sites -= T
			continue
		// Not straight away: the ground has to cool and the rain come.
		if (world.time - forage_burn_sites[T] < 20 MINUTES || !prob(5))
			continue
		var/turf/site = locate(T.x + rand(-1, 1), T.y + rand(-1, 1), T.z)
		if (!site || forest_floor_site_error(site) || (locate(/obj/structure/wild/forage/fire_morel) in range(2, site)))
			continue
		if (!forage_fits(/obj/structure/wild/forage/fire_morel, site, ecology_outdoor_climate(site)))
			continue
		new /obj/structure/wild/forage/fire_morel(site)
		forage_burn_sites -= T
		.++

/// Out of season, unseen forage patches die back a few at a time. Returns how many went.
/proc/forage_wither_cycle()
	. = 0
	var/remaining = min(LAZYLEN(wild_forage_list), 32)
	while (remaining-- > 0 && LAZYLEN(wild_forage_list) && . < 8)
		var/obj/structure/wild/forage/P = wild_forage_list[1]
		wild_forage_list.Cut(1, 2)
		if (QDELETED(P))
			continue
		var/turf/T = get_turf(P)
		if (!P.forage_dormant() || !T || ecology_visible_to_players(T, FORAGE_VIEW_MARGIN))
			wild_forage_list += P
			continue
		qdel(P)
		.++

/// Adds undergrowth to unseen open ground among trees. Returns how many plants grew.
/proc/forest_floor_cycle(list/levels)
	. = 0
	var/budget = map ? map.forest_floor_per_cycle : 12
	if (budget <= 0 || !levels || !levels.len)
		return 0
	for (var/i = 1, i <= FOREST_FLOOR_SAMPLES && . < budget, i++)
		var/turf/T = locate(rand(1, world.maxx), rand(1, world.maxy), pick(levels))
		if (forest_floor_site_error(T))
			continue
		// Only forest: enough trees close by. The jungle grows thick with fewer.
		var/needed = ecology_outdoor_climate(T) == "jungle" ? FOREST_FLOOR_TREES - 2 : FOREST_FLOOR_TREES
		if (forage_trees_near(T, 3) < needed)
			continue
		if (forest_floor_clutter(T, 1) >= FOREST_FLOOR_FULL)
			continue
		if (forest_floor_grow(T))
			.++
	. += forage_burn_cycle()
	forage_wither_cycle()

/////////////////////////////// Groves on freshly seeded maps ///////////////////////////////
// Seeding a fresh map (seed_the_map) used to scatter trees evenly. Trees now
// gather in groves: a smooth value noise over the map marks grove cores,
// where trees grow thick with undergrowth beneath, edges, and open land
// where a tree is rare. The average number of trees stays about the same.

var/global/list/forest_grove_cells = null // "z" -> random value per noise cell, built when first needed

/// Returns the random 0-1 value of grove noise cell (cx, cy) on level z.
/proc/forest_grove_cell(cx, cy, z)
	if (!forest_grove_cells)
		forest_grove_cells = list()
	var/width = round(world.maxx / FOREST_GROVE_CELL) + 2
	var/list/cells = forest_grove_cells["[z]"]
	if (!cells)
		cells = list()
		for (var/i in 1 to width * (round(world.maxy / FOREST_GROVE_CELL) + 2))
			cells += rand()
		forest_grove_cells["[z]"] = cells
	var/index = clamp(cy, 0, round(world.maxy / FOREST_GROVE_CELL) + 1) * width + clamp(cx, 0, width - 1) + 1
	return cells[index]

/// Returns the grove noise at T, 0 (open land) to 1 (grove core).
/proc/forest_grove_value(turf/T)
	var/fx = T.x / FOREST_GROVE_CELL
	var/fy = T.y / FOREST_GROVE_CELL
	var/cx = round(fx)
	var/cy = round(fy)
	var/tx = fx - cx
	var/ty = fy - cy
	tx = tx * tx * (3 - 2 * tx)
	ty = ty * ty * (3 - 2 * ty)
	var/a = forest_grove_cell(cx, cy, T.z)
	var/b = forest_grove_cell(cx + 1, cy, T.z)
	var/c = forest_grove_cell(cx, cy + 1, T.z)
	var/d = forest_grove_cell(cx + 1, cy + 1, T.z)
	return (a + (b - a) * tx) + ((c + (d - c) * tx) - (a + (b - a) * tx)) * ty

/// Returns how much more (or less) likely a tree is at T than the climate's plain chance.
/proc/forest_grove_tree_factor(turf/T)
	var/g = forest_grove_value(T)
	if (g >= FOREST_GROVE_CORE)
		return 2.2
	if (g >= FOREST_GROVE_EDGE)
		return 1
	return 0.2

/// On a fresh map, adds undergrowth or a forage patch to an empty grove-core floor.
/proc/forest_grove_undergrowth(turf/floor/F)
	if (!istype(F) || forest_grove_value(F) < FOREST_GROVE_CORE || !prob(30))
		return null
	if (!F.isemptyfloor())
		return null
	return forest_floor_grow(F)

#undef FORAGE_PORTIONS
#undef FORAGE_REGROW
#undef FORAGE_VIEW_MARGIN
#undef FORAGE_BURN_MEMORY
#undef FORAGE_BURN_SITES_MAX
#undef FOREST_FLOOR_SAMPLES
#undef FOREST_FLOOR_TREES
#undef FOREST_FLOOR_FULL
#undef FOREST_GROVE_CELL
#undef FOREST_GROVE_CORE
#undef FOREST_GROVE_EDGE
