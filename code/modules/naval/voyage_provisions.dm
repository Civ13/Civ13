// ============================================================
// Provisions, speed and happenings on a voyage (docs/ship-voyage.md)
// ------------------------------------------------------------
// - Speed: a chart tile takes a minute under sail; a ship whose engines drive
//   her at full ahead takes 40 seconds.
// - Rations: each crew member eats one ration a chart tile. Any food aboard
//   counts, in the hold, in crates or carried. What the voyage needs is eaten
//   when she arrives; a ship that sailed short leaves her crew hungry, never
//   starving.
// - Happenings, at most one each a voyage: a storm (detour, or risk loose
//   deck cargo while pressing on), a sighting (the lookout charts water
//   near her course) and, sailing short, a warning that rations are low.
// ============================================================

#define VOYAGE_TILE_SAIL 600 // deciseconds a chart tile takes under sail
#define VOYAGE_TILE_ENGINE 400 // and driven at full ahead by engines
#define VOYAGE_STORM_CHANCE 8 // percent a chart tile
#define VOYAGE_STORM_DECISION 300 // deciseconds to stow cargo and choose
#define VOYAGE_SIGHTING_CHANCE 10
#define VOYAGE_HUNGER_PER_RATION 60 // nutrition a missing ration costs
#define VOYAGE_HUNGER_FLOOR 150 // short rations never take anyone below this

// Deciseconds a chart tile takes her now.
/// Returns the time per chart tile for the ship's voyage.
/obj/structure/hull_tiller/proc/voyage_tile_time()
	if (!craft)
		return VOYAGE_TILE_SAIL
	craft.fit_drives()
	// Oars tire (rowing_bench.dm): only engines keep up full ahead for a voyage.
	// Navigation instruments aboard shorten the passage (navigation_instruments.dm).
	return round((craft.sustained_full_ahead() ? VOYAGE_TILE_ENGINE : VOYAGE_TILE_SAIL) * voyage_navigation_factor())

// A chart tile's time in waters W (voyage_waters.dm): the winds there take a
// ship under sail faster or slower; engines keep their own pace. Instruments
// aboard shorten a sail tile below VOYAGE_TILE_SAIL but never to the engine pace.
/// Returns tile adjusted for the waters W sailing factor; engine-paced tiles are left as they are.
/proc/voyage_tile_in_waters(tile, list/W)
	if (!isnum(tile) || !islist(W) || !isnum(W["sail"]) || tile <= VOYAGE_TILE_ENGINE)
		return tile
	return max(1, round(tile * W["sail"]))

// Every food item aboard, looking into crates, closets, bags and pockets.
/// Returns the rations aboard the ship that the crew can eat on a voyage.
/obj/structure/hull_tiller/proc/voyage_rations()
	. = list()
	var/datum/craft_body/built/B = body()
	if (!B)
		return
	var/list/open = B.aboard()
	var/depth = 0
	while (length(open) && depth < 4)
		var/list/next = list()
		for (var/atom/movable/M in open)
			if (istype(M, /obj/item/weapon/reagent_containers/food/snacks))
				. += M
			else if (length(M.contents))
				next += M.contents
		open = next
		depth++

// Asked at the tiller before she sets out: TRUE to sail.
/// Asks H whether to set out when rations are short for tiles. Returns TRUE to go ahead.
/obj/structure/hull_tiller/proc/provisions_menu(mob/living/human/H, tiles)
	var/need = length(voyage_crew()) * tiles
	var/have = length(voyage_rations())
	if (have >= need)
		return TRUE
	return WWinput(H, "She carries [have] ration\s; [length(voyage_crew())] crew for [tiles] chart tile\s need [need] (one each a tile, any food). Set out on short rations? Nobody starves at sea, but her crew will land hungry.", craft.name, "Stay", list("Set out hungry", "Stay")) == "Set out hungry" && within_reach(H, src) && craft

// The crew eat what the voyage needed, once, as she arrives.
/// Consumes the rations for the voyage mine once.
/obj/structure/hull_tiller/proc/voyage_eat(list/mine)
	if (mine["fed"])
		return
	mine["fed"] = TRUE
	var/need = mine["rations"]
	var/eaten = 0
	for (var/obj/item/weapon/reagent_containers/food/snacks/S in voyage_rations())
		if (eaten >= need)
			break
		qdel(S)
		eaten++
	var/short = need - eaten
	var/list/crew = voyage_crew()
	if (short <= 0 || !length(crew))
		if (need)
			craft.crew_message(SPAN_NOTICE("The crew ate [eaten] ration\s on the way."))
		return
	var/hunger = round(short * VOYAGE_HUNGER_PER_RATION / length(crew))
	for (var/mob/living/human/H in crew)
		H.nutrition = max(min(H.nutrition, VOYAGE_HUNGER_FLOOR), H.nutrition - hunger)
	craft.crew_message(SPAN_WARNING("The crew ate the last of [eaten] ration\s and went [short] short: everyone aboard is hungry."))

// One happening this chart tile, or none. TRUE when one was told.
/// Runs the voyage's scheduled events, such as ration shortage.
/obj/structure/hull_tiller/proc/voyage_event(list/mine)
	var/list/done = mine["events"]
	if (!islist(done))
		done = list()
		mine["events"] = done
	var/tiles_left = (mine["ends"] - world.time) / mine["tile"]
	if (!("short" in done) && mine["stores"] < mine["rations"] && tiles_left <= mine["tiles"] / 2)
		done += "short"
		craft.crew_message(SPAN_WARNING("Rations are running short: [mine["stores"]] for a voyage that needs [mine["rations"]]. Turn back at the tiller, or press on and land hungry."))
		return TRUE
	// The waters she sails through (voyage_waters.dm) set how likely a hazard is and which.
	var/list/W = mine["waters"]
	if (!("storm" in done) && prob(VOYAGE_STORM_CHANCE * (islist(W) ? W["storm"] : 1)))
		done += "storm"
		voyage_hazard(mine)
		return TRUE
	if (!("sighting" in done) && prob(VOYAGE_SIGHTING_CHANCE * (islist(W) ? W["sight"] : 1)))
		done += "sighting"
		voyage_sighting(mine)
		return TRUE
	return FALSE

// Something loose on her deck, not carried, stowed or fixed, or null.
/// Returns the loose cargo aboard that could be lost in a storm, or null.
/obj/structure/hull_tiller/proc/voyage_loose_cargo()
	var/datum/craft_body/built/B = body()
	if (!B)
		return null
	var/list/loose = list()
	for (var/obj/item/I in B.aboard())
		if (I.anchored || !isturf(I.loc) || I.z < B.z)
			continue
		var/turf/T = I.loc
		if (!(locate(/obj/roof) in T))
			loose += I
	return length(loose) ? pick(loose) : null

// The hazard of her waters this voyage: one of theirs, picked now. A squall, a
// cyclone or ice asks the crew to choose; a fog bank or a calm just happens.
/// Starts a sea hazard on the voyage, picked from the waters' hazards.
/obj/structure/hull_tiller/proc/voyage_hazard(list/mine)
	var/list/W = mine["waters"]
	var/list/kinds = islist(W) ? W["hazards"] : null
	var/kind = length(kinds) ? pick(kinds) : "storm"
	switch (kind)
		if ("fog")
			// The lookout sees nothing more this voyage, and she feels her way.
			mine["events"] |= "sighting"
			mine["ends"] = max(mine["ends"], world.time) + round(mine["tile"] / 2)
			log_game("Voyage: the [craft.name] ran into a fog bank (voyage [mine["id"]]).")
			craft.crew_message(SPAN_NOTICE("A fog bank closes round her. She feels her way through it at half speed, her lookout blind."))
			return TRUE
		if ("calm")
			if (craft.sustained_full_ahead())
				craft.crew_message(SPAN_NOTICE("The wind dies away to a flat calm, but her engines carry her on."))
				return TRUE
			mine["ends"] = max(mine["ends"], world.time) + mine["tile"]
			log_game("Voyage: the [craft.name] was becalmed (voyage [mine["id"]]).")
			craft.crew_message(SPAN_WARNING("The wind dies away to a flat calm. She lies becalmed for a chart tile's time."))
			return TRUE
	return voyage_storm(mine, kind)

// What a hazard the crew choose about is called aboard.
/// Returns the noun for the hazard in mine, such as the local cyclone name or ice.
/proc/voyage_hazard_noun(list/mine)
	var/list/W = mine ? mine["waters"] : null
	switch (mine ? mine["hazard"] : null)
		if ("cyclone")
			return islist(W) && W["cyclone"] ? W["cyclone"] : "cyclone"
		if ("ice")
			return "ice"
	return "squall"

// The voyage is a timed abstraction, not the hull's parked local weather.
/// Starts a storm or other hazard of the given kind on the voyage. Returns FALSE when it cannot.
/obj/structure/hull_tiller/proc/voyage_storm(list/mine, kind = "storm")
	if (!craft || !mine || voyage != mine || mine["storm_until"] || mine["storm_passed"])
		return FALSE
	mine["hazard"] = kind
	mine["storm_until"] = world.time + VOYAGE_STORM_DECISION
	switch (kind)
		if ("cyclone")
			var/noun = capitalize(voyage_hazard_noun(mine))
			craft.crew_message(SPAN_WARNING("[noun] ahead! The sky turns black. Stow loose deck cargo. Choose at the tiller within 30 seconds: a long detour round it, or press on and risk losing deck cargo. Without orders, she detours."))
		if ("ice")
			craft.crew_message(SPAN_WARNING("Ice ahead! The pack lies across her course. Choose at the tiller within 30 seconds: detour round it, or force a way through and risk being beset. Without orders, she detours."))
		else
			craft.crew_message(SPAN_WARNING("Squall ahead! Stow loose deck cargo. Choose at the tiller within 30 seconds: take a slower detour or press on and risk loose cargo. Without orders, she detours."))
	return TRUE

// H answers the warning at the tiller. Recheck after the menu, not just when
// the choices were displayed.
/// Returns TRUE when H can make the hazard decision for the voyage now.
/obj/structure/hull_tiller/proc/voyage_storm_can_choose(mob/living/human/H, list/mine)
	if (QDELETED(src) || !H || QDELETED(H) || !H.client || H.incapacitated() || persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required)
		return FALSE
	return craft && mine && voyage == mine && mine["storm_until"] > world.time && H.z == z && within_reach(H, src) && (H in voyage_crew()) && craft.helm_access(H) == CRAFT_HELM_FREE && !crossing_hold_text()

/// Resolves the voyage hazard, pressing on or detouring. Returns FALSE when there is none.
/obj/structure/hull_tiller/proc/voyage_storm_resolve(list/mine, press_on = FALSE)
	if (!craft || !mine || voyage != mine || !mine["storm_until"])
		return FALSE
	mine["storm_until"] = null
	mine["storm_passed"] = TRUE
	var/kind = mine["hazard"] || "storm"
	var/noun = voyage_hazard_noun(mine)
	if (!press_on)
		// A cyclone is a long way round.
		var/detour = kind == "cyclone" ? 2 : 1
		mine["ends"] = max(mine["ends"], world.time) + mine["tile"] * detour
		log_game("Voyage: the [craft.name] took a [noun] detour of [mine["tile"] * detour / 10] seconds (voyage [mine["id"]]).")
		craft.crew_message(SPAN_NOTICE("She takes the long way around the [noun]. The detour costs [detour == 1 ? "one chart tile's" : "[detour] chart tiles'"] sailing time."))
		return TRUE
	if (kind == "ice")
		// Ice takes no cargo, but it can close round her.
		if (prob(40))
			mine["ends"] = max(mine["ends"], world.time) + mine["tile"] * 2
			log_game("Voyage: the [craft.name] was beset in the ice (voyage [mine["id"]]).")
			craft.crew_message(SPAN_WARNING("She forces her way in and the ice closes round her. She lies beset for two chart tiles' time before a lead opens."))
		else
			craft.crew_message(SPAN_NOTICE("She forces her way through the ice and out into open water."))
		return TRUE
	// A cyclone is likelier to take cargo, and may take two things.
	var/losses = kind == "cyclone" ? 2 : 1
	var/washed = 0
	for (var/i = 1, i <= losses, i++)
		var/obj/item/lost = prob(kind == "cyclone" ? 75 : 50) ? voyage_loose_cargo() : null
		if (!lost)
			continue
		log_game("Voyage: a [noun] washed [lost] ([lost.type]) off the [craft.name] (voyage [mine["id"]]).")
		craft.crew_message(SPAN_WARNING("She presses on. Green water sweeps her deck and takes \the [lost] overboard."))
		qdel(lost)
		washed++
	if (!washed)
		craft.crew_message(SPAN_NOTICE("She presses on through the [noun] without losing any deck cargo."))
	return TRUE

// The lookout sees water a tile or two off her course: it goes on her owner's chart.
/// Handles a sighting during the voyage, near the midpoint of the course.
/obj/structure/hull_tiller/proc/voyage_sighting(list/mine)
	var/list/origin = voyage_origin()
	var/x = mine["x"]
	var/y = mine["y"]
	if (origin)
		x = round((origin[1] + x) / 2)
		y = round((origin[2] + y) / 2)
	x += rand(-2, 2)
	y += rand(-2, 2)
	var/w = isnum(world_chart["width"]) ? world_chart["width"] : 0
	var/h = isnum(world_chart["height"]) ? world_chart["height"] : 0
	if (w && h)
		x = clamp(x, 0, w - 1)
		y = clamp(y, 0, h - 1)
	transfer_bridge.request("/chart/request", list("op" = "scout", "x" = x, "y" = y, "owner" = mine["owner"], "admin" = mine["by"]))
	log_game("Voyage: the [craft.name]'s lookout sighted chart tile [x],[y] (voyage [mine["id"]]).")
	craft.crew_message(SPAN_NOTICE("The lookout calls: something on the horizon! What she sees off her course goes on your chart within a minute."))

#undef VOYAGE_TILE_SAIL
#undef VOYAGE_TILE_ENGINE
#undef VOYAGE_STORM_CHANCE
#undef VOYAGE_STORM_DECISION
#undef VOYAGE_SIGHTING_CHANCE
#undef VOYAGE_HUNGER_PER_RATION
#undef VOYAGE_HUNGER_FLOOR
