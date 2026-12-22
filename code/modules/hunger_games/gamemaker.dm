// The gamemakers: what the arena does to the tributes, on a fixed schedule
// from the gong. A step that closes a zone warns a minute ahead.

// Supply crates hidden in each outer zone when the gong sounds.
#define ARENA_SUPPLY_PER_ZONE 3
#define ARENA_FOG_WAVES 4
#define ARENA_FOG_CLOUDS 10

// Map marker: "feast" is where the feast's crates appear.
/obj/effect/arena_spot
	name = "arena spot"
	icon = 'icons/mob/screen/effects.dmi'
	icon_state = "x2"
	anchored = TRUE
	invisibility = 101
	var/kind = "feast"

/obj/effect/arena_spot/New()
	..()
	LAZYADD(arena_spots, src)

/obj/effect/arena_spot/Destroy()
	LAZYREMOVE(arena_spots, src)
	return ..()

// The mutt cage's shutter: only the gamemakers open it.
/obj/structure/arena_gate
	name = "steel shutter"
	desc = "A heavy shutter with no handle. Something growls behind it."
	icon = 'icons/obj/doors/material_doors.dmi'
	icon_state = "blast"
	density = TRUE
	opacity = TRUE
	anchored = TRUE
	not_movable = TRUE
	not_disassemblable = TRUE
	crushable = FALSE

/obj/structure/arena_gate/New()
	..()
	LAZYADD(arena_gates, src)

/obj/structure/arena_gate/Destroy()
	LAZYREMOVE(arena_gates, src)
	return ..()

/obj/structure/arena_gate/ex_act(severity)
	return

/// Raises the shutter for the rest of the round.
/obj/structure/arena_gate/proc/raise()
	density = FALSE
	set_opacity(FALSE)
	desc = "A heavy shutter, raised."
	flick("blastopening", src)
	icon_state = "blastopen"

// Mines ring every pedestal until the gong.
/obj/structure/arena_mine
	name = "pedestal mine"
	desc = "It goes off if anyone steps off the pedestal before the gong."
	icon = 'icons/obj/grenade.dmi'
	icon_state = "mine_armed"
	layer = TURF_LAYER + 0.01
	density = FALSE
	anchored = TRUE
	not_movable = TRUE
	not_disassemblable = TRUE
	crushable = FALSE

/obj/structure/arena_mine/New()
	..()
	LAZYADD(arena_mines, src)

/obj/structure/arena_mine/Destroy()
	LAZYREMOVE(arena_mines, src)
	return ..()

/obj/structure/arena_mine/ex_act(severity)
	return

/obj/structure/arena_mine/Crossed(atom/movable/AM)
	..()
	var/obj/map_metadata/battleroyale/hunger_games/games = map
	if (istype(games) && ishuman(AM))
		games.left_pedestal(AM)

/// Kills H if they are a tribute off their pedestal before the gong. Returns TRUE if a mine went off.
/obj/map_metadata/battleroyale/hunger_games/proc/left_pedestal(mob/living/human/H)
	if (!isnull(gong_at) || games_over)
		return FALSE
	for (var/datum/arena_tribute/T in living_tributes())
		if (T.body == H && T.placed)
			T.placed = FALSE
			// After the step has finished, so the move does not run on a body that is gone.
			addtimer(CALLBACK(src, PROC_REF(blow_mine), H), 1)
			return TRUE
	return FALSE

/// Sets off the mine under H. Only H is hurt: the other tributes stand close by.
/obj/map_metadata/battleroyale/hunger_games/proc/blow_mine(mob/living/human/H)
	if (QDELETED(H))
		return
	var/turf/T = get_turf(H)
	var/datum/effect/system/explosion/blast = new
	blast.set_up(T)
	blast.start()
	playsound(T, "explosion", 100, TRUE)
	to_chat(world, "<big><b>[H.real_name]</b> stepped off the pedestal before the gong.</big>")
	H.gib()

/// Notes who stands on a pedestal, and catches anyone who left one without touching a mine, such as by jumping.
/obj/map_metadata/battleroyale/hunger_games/proc/guard_pedestals()
	var/list/pedestals = latejoin_turfs["JoinLateDM"]
	for (var/datum/arena_tribute/T in living_tributes())
		if (get_turf(T.body) in pedestals)
			T.placed = TRUE
		else
			left_pedestal(T.body)

/// Takes the mines away when the gong sounds.
/obj/map_metadata/battleroyale/hunger_games/proc/disarm_mines()
	for (var/obj/structure/arena_mine/mine in arena_mines)
		qdel(mine)

var/global/list/arena_mines
var/global/list/arena_spots
var/global/list/arena_gates

// A green cloud that poisons anyone in it without a gas mask.
/obj/effect/effect/smoke/arena_fog
	name = "poison fog"
	color = "#8fbf5a"
	alpha = 170
	opacity = FALSE
	lingers = TRUE
	time_to_live = 250

/obj/effect/effect/smoke/arena_fog/affect(mob/living/human/M)
	if (!..() || M.blocks_chemical_smoke() || !smoke_hit_ready(M))
		return FALSE
	M.adjustToxLoss(3)
	smoke_cough(M, "cough")
	return TRUE

/// Returns the round's steps in order: list(playtime after the gong, step).
/obj/map_metadata/battleroyale/hunger_games/proc/gamemaker_schedule()
	return list(
		list(0, "supplies"),
		list(4 MINUTES, "close"),
		list(5 MINUTES, "fallen"),
		list(6 MINUTES, "mutts"),
		list(8 MINUTES, "close"),
		list(9 MINUTES + 30 SECONDS, "feast_call"),
		list(10 MINUTES + 30 SECONDS, "feast"),
		list(11 MINUTES, "close"),
		list(11 MINUTES, "fallen"),
		list(13 MINUTES, "fog"),
		list(14 MINUTES, "close"),
		list(16 MINUTES, "mutts"),
		list(16 MINUTES, "fallen"),
		list(17 MINUTES, "close"),
		list(20 MINUTES, "close"),
		list(21 MINUTES, "fallen"),
		list(23 MINUTES, "cage"),
		list(26 MINUTES, "fallen"),
		list(30 MINUTES, "end"))

/// Runs every step due at time since the gong.
/obj/map_metadata/battleroyale/hunger_games/proc/run_schedule(since)
	var/list/schedule = gamemaker_schedule()
	while (!games_over && schedule_step < length(schedule) && schedule[schedule_step + 1][1] <= since)
		schedule_step++
		run_step(schedule[schedule_step][2])

/// Runs one schedule step by name.
/obj/map_metadata/battleroyale/hunger_games/proc/run_step(step)
	switch (step)
		if ("supplies")
			scatter_supplies()
		if ("close")
			start_closing()
		if ("fallen")
			show_fallen()
		if ("mutts")
			release_mutts()
		if ("fog")
			start_fog()
		if ("feast_call")
			to_chat(world, "<big><b>A feast is coming!</b> In one minute, crates of weapons, armor and medicine appear in the middle of the arena.</big>")
		if ("feast")
			serve_feast()
		if ("cage")
			open_cage()
		if ("end")
			end_games(list(), "Thirty minutes have passed. The Hunger Games end without a victor.")

/// Returns the ids of the zones still open, without the one that is closing.
/obj/map_metadata/battleroyale/hunger_games/proc/open_zones()
	. = list()
	for (var/zone in zone_area_names)
		if (!(zone in closed_areas) && zone != ar_to_close)
			. += zone

/// Returns the zone id of the zone area A belongs to, or null for the centre.
/obj/map_metadata/battleroyale/hunger_games/proc/zone_of(area/A)
	if (!istype(A, /area/caribbean/no_mans_land/battleroyale))
		return null
	for (var/zone in zone_area_names)
		if (istype(A, text2path("/area/caribbean/no_mans_land/battleroyale/[zone]")))
			return zone
	return null

/// Returns count random free ground tiles outdoors in zone, on the arena's own level.
/obj/map_metadata/battleroyale/hunger_games/proc/zone_ground(zone, count)
	. = list()
	var/list/turfs = list()
	for (var/turf/floor/T in get_area_turfs(text2path("/area/caribbean/no_mans_land/battleroyale/[zone]")))
		if (T.z == arena_z)
			turfs += T
	while (length(.) < count && length(turfs))
		var/turf/T = pick(turfs)
		turfs -= T
		if (arena_ground_free(T))
			. += T

/// Returns TRUE when something can be set down on T: outdoors, dry and with nothing solid on it.
/obj/map_metadata/battleroyale/hunger_games/proc/arena_ground_free(turf/T)
	if (!istype(T, /turf/floor) || T.density || istype(T, /turf/floor/beach/water) || istype(T, /turf/floor/broken_floor) || istype(T, /turf/floor/dirt/underground))
		return FALSE
	var/area/A = get_area(T)
	if (!A || A.location == AREA_INSIDE)
		return FALSE
	for (var/atom/movable/AM in T)
		if (AM.density)
			return FALSE
	return TRUE

/// Puts a crate holding the items in paths on T. Returns it.
/obj/map_metadata/battleroyale/hunger_games/proc/arena_crate(turf/T, crate_type, list/paths)
	var/obj/structure/closet/crate/C = new crate_type(T)
	for (var/path in paths)
		new path(C)
	return C

/// Hides supply crates in every outer zone.
/obj/map_metadata/battleroyale/hunger_games/proc/scatter_supplies()
	for (var/zone in open_zones())
		for (var/turf/T in zone_ground(zone, ARENA_SUPPLY_PER_ZONE))
			var/list/paths = list(
				pick(/obj/item/weapon/reagent_containers/food/snacks/bun, /obj/item/weapon/reagent_containers/food/snacks/grown/apple),
				pick(/obj/item/stack/medical/bruise_pack/bint, /obj/item/weapon/flame/lighter, /obj/item/weapon/reagent_containers/food/drinks/drinkingglass/waterskin),
				pick(/obj/item/weapon/material/kitchen/utensil/knife/survival, /obj/item/weapon/material/hatchet, /obj/item/weapon/storage/backpack/satchel, /obj/item/clothing/mask/gas/modern))
			arena_crate(T, /obj/structure/closet/crate/empty, paths)

/// Warns everyone that a random open zone closes in a minute, then closes it.
/obj/map_metadata/battleroyale/hunger_games/proc/start_closing()
	var/list/open = open_zones()
	if (!length(open))
		return
	var/zone = pick(open)
	ar_to_close = zone
	ar_to_close_string = zone_area_names[zone]
	ar_to_close_timeleft = 30 // map ticks of 2 seconds
	to_chat(world, "<big><b>The [ar_to_close_string] Area will close in 60 seconds!</b> Get out of it or be crushed.</big>")
	addtimer(CALLBACK(src, PROC_REF(warn_closing_areas), zone, 30), 27 SECONDS)
	addtimer(CALLBACK(src, PROC_REF(warn_closing_areas), zone, 20), 37 SECONDS)
	addtimer(CALLBACK(src, PROC_REF(warn_closing_areas), zone, 10), 47 SECONDS)
	addtimer(CALLBACK(src, PROC_REF(finish_closing), zone), 1 MINUTES)

/// Closes zone, crushing anyone left in it, and walls it off from what is still open.
/obj/map_metadata/battleroyale/hunger_games/proc/finish_closing(zone)
	if (games_over)
		return
	close_area(zone)
	seal_zone(zone)
	if (ar_to_close == zone)
		ar_to_close = "none"
		ar_to_close_string = "None"

// close_area() only walls the zone's own border tiles, and two zones share one
// border: the zone without it would stay open to its neighbour.
/// Walls every tile of a closed zone that touches ground still open.
/obj/map_metadata/battleroyale/hunger_games/proc/seal_zone(zone)
	for (var/turf/T in get_area_turfs(text2path("/area/caribbean/no_mans_land/battleroyale/[zone]")))
		for (var/turf/N in orange(1, T))
			var/other = zone_of(get_area(N))
			if (!other || !(other in closed_areas))
				T.ChangeTurf(/turf/wall/indestructable/black)
				break
		CHECK_TICK

/// Lets wolves loose in a random open zone, more of them the more tributes are left.
/obj/map_metadata/battleroyale/hunger_games/proc/release_mutts()
	var/list/open = open_zones()
	if (!length(open))
		return 0
	var/zone = pick(open)
	to_chat(world, "<big>Howls rise from the <b>[zone_area_names[zone]]</b> Area.</big>")
	for (var/turf/T in zone_ground(zone, clamp(round(length(living_tributes()) / 3), 3, 8)))
		new /mob/living/simple_animal/hostile/wolf(T)
		.++

/// Warns of a poison fog in a random open zone and sends it in 20 seconds later.
/obj/map_metadata/battleroyale/hunger_games/proc/start_fog()
	var/list/open = open_zones()
	if (!length(open))
		return
	var/zone = pick(open)
	to_chat(world, "<big>A poison fog is creeping into the <b>[zone_area_names[zone]]</b> Area. Leave it or wear a gas mask.</big>")
	for (var/wave in 0 to ARENA_FOG_WAVES - 1)
		addtimer(CALLBACK(src, PROC_REF(fog_wave), zone), 20 SECONDS + wave * 20 SECONDS)

/// Raises clouds of poison fog around zone: one on each living tribute in it, the rest at random.
/obj/map_metadata/battleroyale/hunger_games/proc/fog_wave(zone)
	if (games_over || (zone in closed_areas))
		return
	var/list/spots = zone_ground(zone, ARENA_FOG_CLOUDS)
	for (var/datum/arena_tribute/T in living_tributes())
		var/turf/here = get_turf(T.body)
		if (here && here.z == arena_z && zone_of(get_area(here)) == zone)
			spots += here
	for (var/turf/T in spots)
		new /obj/effect/effect/smoke/arena_fog(T)

/// Fills the middle of the arena with crates of better gear.
/obj/map_metadata/battleroyale/hunger_games/proc/serve_feast()
	to_chat(world, "<big><b>The feast is served in the middle of the arena!</b></big>")
	var/number = 0
	for (var/obj/effect/arena_spot/S in arena_spots)
		if (S.kind != "feast")
			continue
		var/list/paths
		switch (number++ % 3)
			if (0)
				paths = list(
					pick(/obj/item/weapon/material/sword/longsword, /obj/item/weapon/material/sword/broadsword, /obj/item/weapon/material/spear/halberd, /obj/item/weapon/melee/mace),
					/obj/item/weapon/reagent_containers/food/snacks/sausage/salted/salami)
			if (1)
				paths = list(
					pick(/obj/item/clothing/suit/armor/medieval/chainmail, /obj/item/clothing/suit/armor/medieval/iron_chestplate),
					pick(/obj/item/clothing/head/helmet/medieval/coif_helmet, /obj/item/clothing/head/helmet/medieval/helmet2))
			if (2)
				paths = list(
					/obj/item/stack/medical/advanced/bruise_pack,
					/obj/item/weapon/pill_pack/antitox,
					/obj/item/weapon/pill_pack/tramadol)
		arena_crate(get_turf(S), /obj/structure/closet/crate/chest, paths)
	return number

/// The finale: the mutt cage in the middle of the arena opens.
/obj/map_metadata/battleroyale/hunger_games/proc/open_cage()
	to_chat(world, "<big><b>The cage in the middle of the arena opens.</b> The mutts are loose.</big>")
	for (var/obj/structure/arena_gate/G in arena_gates)
		G.raise()

#undef ARENA_SUPPLY_PER_ZONE
#undef ARENA_FOG_WAVES
#undef ARENA_FOG_CLOUDS
