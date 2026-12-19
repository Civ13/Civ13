// ============================================================
// Encounter sites in orbit (docs/craft-core.md)
// ------------------------------------------------------------
// A site is a place on the orbit chart (orbit_chart.dm) that is built on a
// lot of the lot pool (craft/plane_pool.dm), at its own place on the map, when a spacecraft
// (spacecraft.dm) reaches it, and taken away again some minutes after the
// last ship and the last person have left. At most the pool's site_cap are
// loaded at once, and an admin can pause loading.
//
//  - A derelict is one to three dead habitat modules: breached, airless and
//    cold, with salvage in crates. Patched and aired it is a hull like any
//    other. Once it has been visited it is gone for good when it is taken
//    away, and another derelict turns up somewhere else on the chart.
//  - An asteroid field is a scatter of small asteroids to mine
//    (orbit_asteroids.dm). It stays on the chart and has fresh rock each
//    time it is loaded.
//  - A large asteroid is one body of rock with ore veins to walk on and
//    mine (orbit_large_asteroids.dm). It stays on the chart, the same shape
//    on every visit, with fresh veins each time it is loaded.
//
// A ship's sensors find a site from ORBIT_CHART_SENSOR_RANGE squares; once
// found it stays charted. Stations and the arrival beacon are always
// charted. The sites and what is loaded where are saved by the lot
// registry as one text. Nothing here stores world.time.
// ============================================================

#define ORBIT_SITE_DERELICTS 5
#define ORBIT_SITE_FIELDS 3
#define ORBIT_SITE_ROCKS 2
// A loaded site is looked at this often; two looks in a row with nobody
// there take it away.
#define ORBIT_SITE_LOOK 3000

var/global/list/orbit_derelict_names = list("Halcyon", "Tern", "Meridian", "Lodestar", "Sparrowhawk", "Calliope", "Winter Rose", "Argent", "Pilgrim", "Corvid", "Long Reach", "Ember")
var/global/list/orbit_field_names = list("the Shoals", "the Gravel Bank", "the Drift", "the Cinders", "the Scatter", "the Reef")

/obj/structure/orbit_registry
	// The sites of the orbit chart as one text (orbit_sites.dm).
	var/site_state = ""

/obj/structure/orbit_registry/before_save()
	..()
	if (orbit_chart_made && !QDELETED(orbit_chart_made))
		site_state = orbit_chart_made.state_text()

/obj/structure/orbit_registry/after_load()
	..()
	if (orbit_chart_made && !QDELETED(orbit_chart_made))
		orbit_chart_made.read_state(site_state)

// ---------------------------------------------------------------- the site

/datum/chart_token/station/site
	kind = "site"
	sensor_range = 0
	var/datum/chart_site/orbit/site

/datum/chart_token/station/site/Destroy()
	site = null
	return ..()

/datum/chart_site/orbit
	var/id = ""
	var/seed = 1
	var/level = 0                 // The lot it is built in while loaded.
	var/charted = FALSE           // Some ship has found it.
	var/visited = FALSE           // Some ship has lain off it.
	var/tmp/idle = 0
	var/tmp/look_timer = 0
	var/datum/chart_token/station/site/token

/datum/chart_site/orbit/Destroy()
	if (look_timer)
		deltimer(look_timer)
		look_timer = 0
	if (token)
		token.site = null
		qdel(token)
		token = null
	if (chart)
		chart.sites -= src
		chart = null
	return ..()

/// Returns the lot owner key for this site.
/datum/chart_site/orbit/proc/owner()
	return "site:[id]"

// Builds the site in its lot.
/// Builds the site's contents in lot. Overridden by subtypes.
/datum/chart_site/orbit/proc/build(lot)
	return

// TRUE when what is left of the site is not worth keeping on the chart.
/// Returns TRUE when the site has been used up. Overridden by subtypes.
/datum/chart_site/orbit/proc/spent()
	return FALSE

// Loads the site into the free lot at (or nearest) its place on the chart.
// Returns null when it is there, else why it is not.
/// Loads the site into a free lot near its chart place and builds it. Returns a refusal text on failure, or null on success.
/datum/chart_site/orbit/proc/load()
	if (loaded)
		return null
	var/datum/plane_pool/orbit/pool = orbit_pool()
	if (!pool)
		return "this is not orbit"
	var/refusal = pool.claim_refusal(owner())
	if (refusal)
		return refusal
	var/lot = pool.claim(owner(), orbit_chart_lot(x, y))
	if (!lot)
		return "there is no free space for it"
	level = lot
	loaded = TRUE
	build(lot)
	watch()
	return null

// A spacecraft lying off the site.
/// Returns the spacecraft helm in this site's lot, or null.
/datum/chart_site/orbit/proc/ship_here()
	for (var/obj/structure/chart_helm/orbit/H in spacecraft_helms)
		if (!QDELETED(H) && isturf(H.loc) && orbit_lot_of(H) == level)
			return H
	return null

/datum/chart_site/orbit/can_unload()
	if (!loaded || kept || ship_here())
		return FALSE
	var/datum/plane_pool/orbit/pool = orbit_pool()
	return pool && !pool.clear_refusal(level)

// Takes the site away: its lot is emptied and given back. FALSE when it
// cannot be.
/// Unloads the site and releases its lot when it can be unloaded. Returns TRUE when unloaded.
/datum/chart_site/orbit/proc/unload()
	if (!can_unload())
		return FALSE
	var/datum/plane_pool/orbit/pool = orbit_pool()
	if (!pool.release(level, TRUE))
		return FALSE
	level = 0
	loaded = FALSE
	idle = 0
	if (look_timer)
		deltimer(look_timer)
		look_timer = 0
	var/datum/chart/orbit/C = chart
	if (visited && spent() && istype(C))
		C.replace_site(src)
	return TRUE

// Keeps an eye on a loaded site until it has been taken away.
/// Starts the periodic check on a loaded site. Returns TRUE when started.
/datum/chart_site/orbit/proc/watch()
	if (!loaded || look_timer)
		return FALSE
	look_timer = addtimer(CALLBACK(src, PROC_REF(look)), ORBIT_SITE_LOOK, TIMER_STOPPABLE)
	return TRUE

/// Periodic check that unloads the site after it has been idle for two checks. Returns TRUE when unloaded.
/datum/chart_site/orbit/proc/look()
	look_timer = 0
	if (!loaded)
		return FALSE
	if (can_unload())
		idle++
		if (idle >= 2 && unload())
			return TRUE
	else
		idle = 0
	watch()
	return FALSE

/// Returns the site's state as a list for saving.
/datum/chart_site/orbit/proc/site_state()
	return list("type" = "[type]", "id" = id, "name" = name, "x" = x, "y" = y, "seed" = seed, "level" = loaded ? level : 0, "charted" = charted ? 1 : 0, "visited" = visited ? 1 : 0)

// ---- Derelicts ----

/datum/chart_site/orbit/derelict

/datum/chart_site/orbit/derelict/spent()
	return TRUE

/datum/chart_site/orbit/derelict/build(lot)
	var/datum/sea_dice/dice = new(seed)
	var/modules = dice.cast(3)
	var/turf/middle = orbit_lot_centre(lot)
	if (!middle)
		return
	var/z = middle.z
	var/cx = middle.x - (modules - 1) * round(HABITAT_MODULE_SPACING / 2)
	var/cy = middle.y
	var/list/kinds = list("quarters", "workshop", "storage", "greenhouse")
	var/list/cores = list()
	for (var/i = 0, i < modules, i++)
		var/obj/structure/habitat_core/C = habitat_unfold(locate(cx + i * HABITAT_MODULE_SPACING, cy, z), kinds[dice.cast(kinds.len)], /obj/structure/habitat_core, SOUTH, FALSE)
		if (!C)
			continue
		C.name = "dead [C.kind] core"
		cores += C
	for (var/obj/structure/habitat_core/C in cores)
		// Long dead: no air, and as cold as the dark.
		C.ledger = null
		C.air_oxygen = 0
		C.air_co2 = 0
		C.air_inert = 0
		C.air_temperature = orbit_ambient_c()
		// What the last crew left behind.
		var/list/spots = list()
		for (var/turf/T in C.interior())
			if (T != get_turf(C))
				spots += T
		for (var/n = 1 + dice.cast(2), n > 0 && spots.len, n--)
			var/turf/T = spots[dice.cast(spots.len)]
			spots -= T
			var/obj/structure/closet/crate/crate = new(T)
			crate.name = "salvage crate"
			orbit_derelict_fill(crate, dice)
		if (dice.chance(50) && spots.len)
			var/turf/T = spots[dice.cast(spots.len)]
			spots -= T
			var/list/machines = list(/obj/structure/life_support/scrubber, /obj/structure/life_support/heater, /obj/structure/life_support/electrolyser)
			var/path = machines[dice.cast(machines.len)]
			new path(T)
	// One hole in the first module's hull, clear of any shared wall.
	if (cores.len)
		var/obj/structure/habitat_core/first = cores[1]
		var/turf/hole = locate(first.x - HABITAT_MODULE_RADIUS, first.y + dice.cast(3) - 2, z)
		if (istype(hole, /turf/wall/habitat_shell))
			hole.ChangeTurf(/turf/floor/space/orbit, FALSE, FALSE)

// Salvage for one crate.
/// Fills a derelict crate with random salvage using dice.
/proc/orbit_derelict_fill(obj/structure/closet/crate/crate, datum/sea_dice/dice)
	var/list/stacks = list(/obj/item/stack/material/steel = 20, /obj/item/stack/material/glass = 10, /obj/item/stack/material/electronics = 6, /obj/item/stack/material/copper = 10)
	for (var/n = dice.cast(2), n > 0, n--)
		var/path = stacks[dice.cast(stacks.len)]
		var/obj/item/stack/S = new path(crate)
		S.amount = 2 + dice.cast(stacks[path])
	if (dice.chance(40))
		new /obj/item/habitat_sealant(crate)
	if (dice.chance(15))
		var/list/kits = list(/obj/item/habitat_kit, /obj/item/habitat_kit/storage, /obj/item/habitat_kit/workshop)
		var/kit = kits[dice.cast(kits.len)]
		new kit(crate)

// ---- Asteroid fields ----

/datum/chart_site/orbit/field

/datum/chart_site/orbit/field/build(lot)
	var/datum/sea_dice/dice = new(seed + rand(0, 999))
	var/turf/middle = orbit_lot_centre(lot)
	if (!middle)
		return
	var/z = middle.z
	var/mx = middle.x
	var/my = middle.y
	var/reach = round(orbit_lot_size() / 2) - 6
	for (var/n = 6 + dice.cast(5), n > 0, n--)
		// A ring round the middle, so a ship has room to lie among them.
		var/dx = dice.cast(reach * 2 + 1) - reach - 1
		var/dy = dice.cast(reach * 2 + 1) - reach - 1
		if (max(abs(dx), abs(dy)) < 8)
			continue
		var/turf/T = locate(mx + dx, my + dy, z)
		if (!istype(T, /turf/floor/space/orbit) || length(T.contents))
			continue
		var/obj/structure/orbit_asteroid/A = new(T)
		A.fill()
		// A field's rock keeps its place.
		A.tethered = TRUE

// ---------------------------------------------------------------- the chart

/datum/chart/orbit
	var/next_site = 1
	var/sites_ready = FALSE

/// Returns the orbit site with the given id, or null.
/proc/orbit_site(id)
	var/datum/chart/orbit/C = orbit_chart_made
	if (!C || QDELETED(C))
		return null
	for (var/datum/chart_site/orbit/S in C.sites)
		if (S.id == id)
			return S
	return null

// The token of a site, made when first asked for.
/// Returns the chart token for site S, creating or moving it as needed.
/datum/chart/orbit/proc/token_of(datum/chart_site/orbit/S)
	if (!S.token)
		S.token = new /datum/chart_token/station/site
		S.token.site = S
		S.token.owner = S.owner()
	S.token.name = S.name
	if (S.token.chart != src || S.token.x != S.x || S.token.y != S.y)
		add_token(S.token, S.x, S.y)
	return S.token

// A free spot for a new site: clear of the beacon, the stations and every
// other site. list(x, y) or null.
/// Returns a free chart spot as a list, away from the centre and other stations, or null.
/datum/chart/orbit/proc/free_spot()
	for (var/tries = 1, tries <= 200, tries++)
		var/sx = rand(ORBIT_CHART_EDGE + 1, width - ORBIT_CHART_EDGE)
		var/sy = rand(ORBIT_CHART_EDGE + 1, height - ORBIT_CHART_EDGE)
		if (chart_distance(sx, sy, width / 2, height / 2) < 10)
			continue
		var/crowded = FALSE
		for (var/datum/chart_token/station/T in tokens)
			if (chart_distance(sx, sy, T.x, T.y) < 7)
				crowded = TRUE
				break
		if (!crowded)
			return list(sx, sy)
	return null

/// Adds a site of type path called site_name at a free chart spot. Returns it, or null.
/datum/chart/orbit/proc/add_site(path, site_name)
	var/list/spot = free_spot()
	if (!spot)
		return null
	var/datum/chart_site/orbit/S = new path
	S.id = "o[next_site++]"
	S.name = site_name
	S.chart = src
	S.x = spot[1]
	S.y = spot[2]
	S.seed = rand(1, 60000)
	sites += S
	token_of(S)
	return S

/// Returns an unused site name from names with prefix.
/datum/chart/orbit/proc/unused_name(list/names, prefix, except = null)
	var/list/free = names.Copy()
	for (var/n in free.Copy())
		if (except == "[prefix][n]")
			free -= n
	for (var/datum/chart_site/orbit/S in sites)
		for (var/n in free.Copy())
			if (S.name == "[prefix][n]")
				free -= n
	return "[prefix][free.len ? pick(free) : "[pick(names)] [next_site]"]"

// A fresh orbit: derelicts, asteroid fields and large asteroids scattered
// round the beacon.
/// Creates the starting derelict, field and large asteroid sites. Returns the number of sites.
/datum/chart/orbit/proc/seed_sites()
	for (var/i = 1, i <= ORBIT_SITE_DERELICTS, i++)
		add_site(/datum/chart_site/orbit/derelict, unused_name(orbit_derelict_names, "the derelict "))
	for (var/i = 1, i <= ORBIT_SITE_FIELDS, i++)
		add_site(/datum/chart_site/orbit/field, unused_name(orbit_field_names, ""))
	add_rocks()
	return sites.len

// Large asteroids until the chart has ORBIT_SITE_ROCKS of them, so an
// orbit charted before they existed gets them too.
/// Adds large asteroid sites until the chart holds ORBIT_SITE_ROCKS. Returns how many were added.
/datum/chart/orbit/proc/add_rocks()
	. = 0
	var/have = 0
	for (var/datum/chart_site/orbit/rock/S in sites)
		have++
	for (var/i = have + 1, i <= ORBIT_SITE_ROCKS, i++)
		if (add_site(/datum/chart_site/orbit/rock, unused_name(orbit_rock_names, "the asteroid ")))
			.++

// A derelict that has been picked over is gone; another turns up.
/// Replaces a used site old with a new derelict where applicable. Returns the new site, or null.
/datum/chart/orbit/proc/replace_site(datum/chart_site/orbit/old)
	var/path = old.type
	var/old_name = old.name
	qdel(old)
	if (ispath(path, /datum/chart_site/orbit/derelict))
		// Not under the old name: that one is picked over.
		return add_site(path, unused_name(orbit_derelict_names, "the derelict ", old_name))
	return null

// Makes the sites the first time the chart is used: from the registry's
// text, or fresh.
/// Loads the saved sites once, or seeds new ones when none are saved.
/datum/chart/orbit/proc/ready_sites()
	if (sites_ready)
		return
	sites_ready = TRUE
	var/obj/structure/orbit_registry/R = orbit_get_registry()
	if (!R || !read_state(R.site_state))
		seed_sites()
	else
		add_rocks()

/// Returns the state of all sites as JSON text.
/datum/chart/orbit/proc/state_text()
	var/list/all = list()
	for (var/datum/chart_site/orbit/S in sites)
		all += list(S.site_state())
	return json_encode(list("next" = next_site, "sites" = all))

// FALSE when the text holds no sites.
/// Loads sites from saved JSON text. Returns FALSE when the text is invalid.
/datum/chart/orbit/proc/read_state(text)
	if (!istext(text) || !length(text))
		return FALSE
	var/list/state = null
	try
		state = json_decode(text)
	catch
		return FALSE
	if (!islist(state) || !islist(state["sites"]))
		return FALSE
	for (var/datum/chart_site/orbit/S in sites.Copy())
		qdel(S)
	sites.Cut()
	sites_ready = TRUE
	next_site = isnum(state["next"]) ? state["next"] : 1
	for (var/list/one in state["sites"])
		var/path = text2path("[one["type"]]")
		if (!ispath(path, /datum/chart_site/orbit))
			continue
		var/datum/chart_site/orbit/S = new path
		S.id = "[one["id"]]"
		S.name = "[one["name"]]"
		S.x = isnum(one["x"]) ? clamp(one["x"], 1, width) : 1
		S.y = isnum(one["y"]) ? clamp(one["y"], 1, height) : 1
		S.seed = isnum(one["seed"]) ? one["seed"] : 1
		S.charted = one["charted"] ? TRUE : FALSE
		S.visited = one["visited"] ? TRUE : FALSE
		// Still loaded only if the registry still gives it that lot.
		var/z = one["level"]
		if (isnum(z) && orbit_lot_owner(z) == S.owner())
			S.level = z
			S.loaded = TRUE
		S.chart = src
		sites += S
		token_of(S)
		S.watch()
	return TRUE

// Stations and the beacon answer from anywhere; a site is found by sensors
// and then stays charted.
/datum/chart/orbit/contacts_of(datum/chart_token/viewer)
	. = ..()
	if (!viewer || viewer.chart != src)
		return
	for (var/datum/chart_token/station/T in tokens)
		if (T == viewer)
			continue
		var/datum/chart_token/station/site/place = T
		if (istype(place))
			if (!place.site)
				. -= place
				continue
			if (place in .)
				place.site.charted = TRUE
			else if (place.site.charted)
				. += place
		else
			. |= T
