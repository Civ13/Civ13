// The fishing window: a pole or rod on open water, an ice hole or an
// underground pool shows the water from the side, and the person at the line
// casts, tempts a fish, strikes and reels it in (tgui/src/interfaces/Fishing).
//
// The page plays the fishing. The game says which fish show and checks what
// comes back: a fish has to be hooked first, fights for a while, and leaves
// the same fishing ground as any other catch. How many show and how readily
// they bite follow the chance a plain cast has there (fish_line_chance), so
// bait, season, weather, noise and a thin ground count the same.
//
// "Sit and wait" is the plain cast. Nets, spears, towed lines, server-run
// characters and people without a window only have that one.

/// The most fish that show at a time, and the share of a cast's chance that brings one more.
#define ANGLING_MOST 5
#define ANGLING_CHANCE_EACH 15
/// How long after a catch the next fish swims up.
#define ANGLING_NEXT (8 SECONDS)
/// The shortest time a fish fights, and how much longer the strongest does.
#define ANGLING_FIGHT (1.2 SECONDS)
#define ANGLING_FIGHT_STRONG (2 SECONDS)

/mob/living/human
	/// The water this person fishes in a window.
	var/tmp/datum/angling/angling = null // owned

/// How a caught thing swims: its picture and name, then from 0 to 1 its size, how deep it keeps, its strength and how easily it is scared.
/proc/angling_kind(path)
	if (ispath(path, /obj/item/weapon/reagent_containers/food/snacks/rawfish/herring))
		return list("herring", "herring", 0.2, 0.3, 0.2, 0.2)
	if (ispath(path, /obj/item/weapon/reagent_containers/food/snacks/rawfish/trout))
		return list("trout", "trout", 0.45, 0.5, 0.55, 0.5)
	if (ispath(path, /obj/item/weapon/reagent_containers/food/snacks/rawfish/salmon))
		return list("salmon", "salmon", 0.65, 0.45, 0.7, 0.45)
	if (ispath(path, /obj/item/weapon/reagent_containers/food/snacks/rawfish/cod))
		return list("cod", "cod", 0.6, 0.75, 0.55, 0.25)
	if (ispath(path, /obj/item/weapon/reagent_containers/food/snacks/rawfish/catfish))
		return list("catfish", "catfish", 0.9, 0.92, 0.85, 0.3)
	if (ispath(path, /obj/item/weapon/reagent_containers/food/snacks/rawfish/tuna))
		return list("tuna", "tuna", 1, 0.5, 1, 0.45)
	if (ispath(path, /obj/item/weapon/reagent_containers/food/snacks/rawfish/cave))
		return list("cave_fish", "blind cave fish", 0.3, 0.45, 0.3, 0.35)
	if (ispath(path, /obj/item/weapon/reagent_containers/food/snacks/pink_squid))
		return list("squid", "squid", 0.4, 0.6, 0.35, 0.5)
	return list("fish", "fish", 0.35, 0.4, 0.35, 0.2)

/// Returns TRUE when a window can be shown to H: a player with a browser that runs them, or somebody playing from Discord.
/proc/angling_window_for(mob/living/human/H)
	if (!istype(H))
		return FALSE
	if (H.client)
		return !H.client.modern_ui_failed
	return !!discord_play_session(H)

/// Opens the fishing window for H with line over water, at a hole or pool when spot is set. Returns FALSE when H cannot have one.
/proc/angling_open(mob/living/human/H, obj/item/weapon/fishing/line, turf/water, obj/structure/spot)
	if (!angling_window_for(H))
		return FALSE
	var/datum/angling/A = H.angling
	if (!A || A.line != line || A.water != water || A.spot != spot)
		if (A)
			qdel(A)
		A = new(H, line, water, spot)
	A.ui_interact(H)
	return TRUE

/datum/angling
	should_save = FALSE
	var/mob/living/human/fisher // holder
	var/obj/item/weapon/fishing/line // holder
	var/turf/water
	/// The ice hole or underground pool, or null for open water.
	var/obj/structure/spot // holder
	/// The kind of water when the window opened, and whether it was deep.
	var/kind
	var/deep = FALSE
	/// The fish that show: list("id", "path", then angling_kind()'s six).
	var/list/fish = list()
	var/fish_made = 0
	/// world.time from which another fish may swim up.
	var/next_fish = 0
	/// TRUE while the hook is in the water.
	var/line_out = FALSE
	/// TRUE while the hook that is out carries bait.
	var/baited_cast = FALSE
	/// The fish on the hook, and since when.
	var/list/hooked = null
	var/hooked_at = 0
	/// TRUE while the fisher sits and waits for a bite.
	var/waiting = FALSE
	var/said_cast = FALSE
	var/news = null
	var/news_count = 0
	var/beat_timer

/datum/angling/New(mob/living/human/H, obj/item/weapon/fishing/_line, turf/T, obj/structure/_spot)
	..()
	fisher = H
	line = _line
	water = T
	spot = _spot
	kind = fish_water_kind(T)
	deep = fish_water_deep(T)
	H.angling = src
	restock()
	beat_timer = addtimer(CALLBACK(src, PROC_REF(beat)), 1 SECONDS, TIMER_STOPPABLE | TIMER_LOOP)

/datum/angling/Destroy()
	if (beat_timer)
		deltimer(beat_timer)
		beat_timer = null
	GLOB.nanomanager.close_uis(src)
	if (fisher?.angling == src)
		fisher.angling = null
	fisher = null
	line = null
	water = null
	spot = null
	hooked = null
	fish = null
	return ..()

/// Returns TRUE while the fisher is still there with the line and the water is as it was.
/datum/angling/proc/goes_on()
	if (QDELETED(src) || QDELETED(fisher) || QDELETED(line) || line.loc != fisher || fisher.incapacitated())
		return FALSE
	if (istype(spot, /obj/structure/ice_hole))
		var/obj/structure/ice_hole/hole = spot
		return !QDELETED(hole) && hole.loc == water && hole.open() && fisher.Adjacent(hole)
	if (spot)
		return !QDELETED(spot) && spot.loc == water && fisher.Adjacent(spot)
	return fisher.Adjacent(water) && fisher.fishing_footing() && fish_water_kind(water) == kind && fish_water_deep(water) == deep && fish_cast_water_open(water)

/// The ground the fish come from. Null for an underground pool.
/datum/angling/proc/ground()
	if (istype(spot, /obj/structure/ice_hole))
		var/obj/structure/ice_hole/hole = spot
		return hole.ground()
	return spot ? null : fishing_ground_at(water)

/// How many fish can be caught here now.
/datum/angling/proc/left()
	if (istype(spot, /obj/structure/sink/puddle/nomosquitoes/cave))
		var/obj/structure/sink/puddle/nomosquitoes/cave/pool = spot
		return pool.cave_fish_left()
	var/datum/fishing_ground/G = ground()
	if (!G)
		return 0
	return max(G.available(), !spot && fish_shoal_at(water) ? ANGLING_MOST : 0)

/datum/angling/proc/baited()
	return line.bait_uses > 0 || baited_cast

/// The chance a plain cast has here, in percent.
/datum/angling/proc/chance()
	var/list/profile = fishing_tool_profile(line)
	var/datum/fishing_ground/G = ground()
	if (!G)
		return CAVE_POOL_CHANCE
	if (istype(spot, /obj/structure/ice_hole))
		var/obj/structure/ice_hole/hole = spot
		return hole.line_chance(profile, baited(), G)
	var/datum/craft/ship = craft_at(get_turf(fisher))
	return fish_line_chance(profile, baited(), G, water, kind, ship && fish_craft_engines(ship))

/// What another fish here would be.
/datum/angling/proc/another_kind()
	if (istype(spot, /obj/structure/sink/puddle/nomosquitoes/cave))
		return /obj/item/weapon/reagent_containers/food/snacks/rawfish/cave
	var/datum/fishing_ground/G = ground()
	return fish_catch_type(water, G.kind, baited(), FALSE, !spot && fish_shoal_at(water))

/// Brings the fish that show in line with what is in the water.
/datum/angling/proc/restock()
	var/most = left()
	if (!most)
		fish = hooked ? list(hooked) : list()
		return
	if (!baited())
		// These only come to bait.
		for (var/list/one in fish)
			if (one != hooked && (one["kind"] == "tuna" || one["kind"] == "squid"))
				fish -= list(one)
	var/show = min(most, clamp(ceil(chance() / ANGLING_CHANCE_EACH), 1, ANGLING_MOST))
	while (fish.len < show && world.time >= next_fish)
		var/path = another_kind()
		var/list/how = angling_kind(path)
		fish_made++
		fish += list(list("id" = "[fish_made]", "path" = path, "kind" = how[1], "name" = how[2], "size" = how[3], "depth" = how[4], "strength" = how[5], "wary" = how[6]))

/// The shortest time one of the fish fights, in deciseconds.
/datum/angling/proc/fight_time(list/one)
	return ANGLING_FIGHT + ANGLING_FIGHT_STRONG * one["strength"]

/// Once a second: the window follows the water, and all ends when it is closed or the fisher has gone.
/datum/angling/proc/beat()
	if (!goes_on() || (!waiting && !GLOB.nanomanager.get_open_ui(fisher, src, "main")))
		qdel(src)
		return
	restock()
	GLOB.nanomanager.update_uis(src)

/// Something the window tells the fisher.
/datum/angling/proc/tell(words)
	news = words
	news_count++

/// The line goes out. One use of the bait goes with it.
/datum/angling/proc/cast_line()
	if (line_out || waiting)
		return FALSE
	line_out = TRUE
	baited_cast = line.bait_uses > 0
	if (baited_cast)
		line.bait_uses--
	if (!said_cast)
		said_cast = TRUE
		fisher.visible_message(SPAN_NOTICE("[fisher] casts \the [line] into the water."))
	fisher.body_motion_throw(water, BODY_MOTION_FULL)
	return TRUE

/// The line is in again, with nothing on it.
/datum/angling/proc/line_in()
	line_out = FALSE
	baited_cast = FALSE
	hooked = null

/// The fisher struck when a fish bit.
/datum/angling/proc/hook(id)
	if (!line_out || hooked || waiting)
		return FALSE
	for (var/list/one in fish)
		if (one["id"] == "[id]")
			hooked = one
			hooked_at = world.time
			playsound(water, 'sound/effects/watersplash.ogg', 40, TRUE)
			return TRUE
	return FALSE

/// The line snapped: the bait is gone.
/datum/angling/proc/snap()
	if (!hooked)
		return
	line.bait_uses = 0
	playsound(fisher, 'sound/weapons/whipcrack.ogg', 40, TRUE)
	line_in()

/// The fish is at the bank. Returns it, or null when it got away.
/datum/angling/proc/land()
	var/list/one = hooked
	var/fought = world.time - hooked_at
	var/baited = baited_cast
	line_in()
	if (!one || fought < fight_time(one))
		return null
	fish -= list(one)
	next_fish = world.time + ANGLING_NEXT
	var/obj/item/caught = take_out(one["path"], baited)
	if (!caught)
		tell("The [one["name"]] got away.")
		return null
	if (!fisher.put_in_inactive_hand(caught) && storey_of(fisher))
		storey_put_new(caught, storey_of(fisher))
	tell("You land a [one["name"]].")
	to_chat(fisher, SPAN_NOTICE("You land \a [caught]!"))
	fisher.adaptStat("dexterity", 1)
	if (!spot)
		ruin_map_found_fishing(fisher) // ruin_maps.dm
	return caught

/// Takes a fish of this type from the water and lays it at the fisher's feet. Null when there is none left.
/datum/angling/proc/take_out(path, baited)
	if (istype(spot, /obj/structure/sink/puddle/nomosquitoes/cave))
		var/obj/structure/sink/puddle/nomosquitoes/cave/pool = spot
		return pool.cave_fish_take() ? new path(get_turf(fisher)) : null
	var/datum/fishing_ground/G = ground()
	if (!G)
		return null
	return fish_land_one(fisher, water, G, G.kind, baited, FALSE, !spot && fish_shoal_at(water), null, path)

/// The fisher leaves the line alone for one plain cast.
/datum/angling/proc/sit_and_wait()
	if (waiting)
		return
	line_in()
	waiting = TRUE
	GLOB.nanomanager.update_uis(src)
	var/caught = 0
	if (istype(spot, /obj/structure/ice_hole))
		var/obj/structure/ice_hole/hole = spot
		caught = hole.lower_line(line, fisher, TRUE)
	else if (spot)
		var/obj/structure/sink/puddle/nomosquitoes/cave/pool = spot
		caught = pool.cave_fish_wait(fisher)
	else
		var/turf/floor/beach/water/open_water = water
		caught = open_water.fish_cast(line, fisher, TRUE)
	if (QDELETED(src))
		return
	waiting = FALSE
	if (fisher.fish_fight)
		qdel(src) // it is fought on the map (fishing_line.dm)
		return
	tell(caught ? "You land a fish." : "Nothing bites this time.")
	restock()
	GLOB.nanomanager.update_uis(src)

// ---- The window ----

/datum/topic_state/angling/can_use_topic(src_object, mob/user)
	var/datum/angling/A = src_object
	return istype(A) && user == A.fisher && A.goes_on() ? STATUS_INTERACTIVE : STATUS_CLOSE

/datum/angling/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	if (user != fisher || !goes_on())
		return
	open_tgui(user, ui_key, "fishing.tmpl", "Fishing", 664, 560, window_data(), ui, force_open, /datum/topic_state/angling)

/// How the scene looks: the water, where the fisher sits and what the fisher looks like.
/datum/angling/proc/window_data()
	. = list("night" = time_of_day == "Night", "reel" = istype(line, /obj/item/weapon/fishing/modern), "waiting" = waiting, "bait" = line.bait_uses)
	var/pool = istype(spot, /obj/structure/sink/puddle/nomosquitoes/cave)
	var/datum/fishing_ground/G = ground()
	.["water"] = "river"
	if (pool)
		.["water"] = "cave"
		.["night"] = FALSE
	else
		switch (G?.kind)
			if (FISH_WATER_SALT)
				.["water"] = "sea"
			if (FISH_WATER_JUNGLE)
				.["water"] = "jungle"
			if (FISH_WATER_SWAMP, FISH_WATER_FLOODED)
				.["water"] = "swamp"
	.["stand"] = "bank"
	var/turf/stands_on = get_turf(fisher)
	if (spot && !pool)
		.["stand"] = "ice"
	else if (!pool && istype(stands_on, /turf/floor/beach/water) && (fisher.on_boat_deck() || stands_on.iscovered()))
		.["stand"] = "deck"
	.["hair"] = rgb(fisher.r_hair, fisher.g_hair, fisher.b_hair)
	.["skin"] = rgb(clamp(219 + fisher.s_tone, 0, 255), clamp(169 + fisher.s_tone, 0, 255), clamp(130 + fisher.s_tone, 0, 255))
	// Anybody's hand is 1 (human_stats.dm).
	.["skill"] = round(clamp((fisher.getStatCoeff("dexterity") - 0.8) / 1.2, 0, 1), 0.01)
	.["hunger"] = round(clamp(0.6 + chance() / 100, 0.6, 1.5), 0.01)
	if (!pool)
		.["reading"] = spot ? null : fish_ground_reading(water)
		.["conditions"] = spot ? null : fish_condition_reading(water, kind)
	.["news"] = news ? list("number" = news_count, "text" = news) : null
	var/list/shown = list()
	for (var/list/one in fish)
		shown += list(list("id" = one["id"], "kind" = one["kind"], "name" = one["name"], "size" = one["size"], "depth" = one["depth"], "strength" = one["strength"], "wary" = one["wary"], "fight" = fight_time(one) / 10))
	.["fish"] = shown

/datum/angling/ui_actions(ui_key)
	return list("cast", "hook", "land", "snapped", "line_in", "wait")

/datum/angling/ui_act(action, list/params, mob/user, datum/nanoui/ui)
	if (user != fisher || !goes_on())
		return TRUE
	switch (action)
		if ("cast")
			cast_line()
		if ("hook")
			hook(params["value"])
		if ("land")
			land()
		if ("snapped")
			snap()
		if ("line_in")
			if (!waiting)
				line_in()
		if ("wait")
			addtimer(CALLBACK(src, PROC_REF(sit_and_wait)), 1)
	restock()
	return TRUE

#undef ANGLING_MOST
#undef ANGLING_CHANCE_EACH
#undef ANGLING_NEXT
#undef ANGLING_FIGHT
#undef ANGLING_FIGHT_STRONG
