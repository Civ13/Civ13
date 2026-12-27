// Civil defence (Val, 2026-12-01): shelters against air raids, from 1943.
//
// - Air-raid siren: wired to a powered cable. Sound it by hand, or arm it to
//   a running radar station within SIREN_RADAR_REACH tiles: it then wails
//   while the radar has any aircraft in the air within its range (the
//   radar's own radar_contacts()) and winds down when they have gone. While
//   it wails, everyone within SIREN_RANGE tiles, on its level and the levels
//   above and below, hears it and is told to take cover (at most once every
//   SIREN_WARNING_GAP).
// - Blast door: a steel door on heavy dogs. Shut, it stops a blast like a
//   thick wall (explosion_resistance) and takes a heavy blast as a small
//   share of its strength, where an ordinary door is blown in. It is
//   airtight: an air filter's room may be closed by it.
// - Shelter hatch: a steel hatch in the ground over a ladder to the level
//   below. The ladder under it is set up the first time someone uses it, on
//   clear ground below (a dug cellar or shelter). From below it can be
//   bolted, and then nobody opens it from above. On a land with no level
//   under it, the hatch goes down to the cellar dug under its own tile, a
//   storey of that tile: its ladder stands on the cellar floor, and climbing
//   moves between the ground and that storey.
// - Air filter: in a sealed room it keeps the air clean while it runs, on
//   power from the grid or on hand-cranked running time. Nobody in its room
//   takes fallout (global radiation) or radiation from a radiation pulse,
//   and chemical gas clouds do not reach them. A sealed room is the tiles
//   reachable from the filter, without passing a wall, a window, a shut
//   blast door or a shut fire door, numbering at most FILTER_ROOM_TILES and
//   none of them open to the sky. Ordinary doors are not airtight. A filter
//   set up in a dug cellar or rock gallery keeps the dug room: its tiles on
//   that storey, closed by a shut blast door, fire door or window built down
//   there. Steps or a ladder up to the ground, an open shelter hatch or a
//   tunnel mouth in the room unseals it.
// - Civil-defence ration box: a tin carton. Pack it with up to
//   RATION_BOX_CAPACITY food and drink items and seal it: nothing sealed in it
//   spoils. Opening it tears it and hands back what was packed.
//
// Saved: the siren's manual/armed switches, the filter's on switch and its
// cranked time, the hatch's open and bolted state and the box's seal. The
// siren and filter rejoin the object process after a load. Nothing sleeps
// except the do_after of climbing and cranking.

#define SIREN_POWER 20
#define SIREN_RANGE 50
#define SIREN_RADAR_REACH 7
#define SIREN_WAIL_GAP (10 SECONDS)
#define SIREN_WARNING_GAP (60 SECONDS)
#define BLAST_DOOR_HARDNESS 12
#define BLAST_DOOR_HEAVY_HIT 2
#define BLAST_DOOR_MEDIUM_HIT 0.5
#define BLAST_DOOR_RESISTANCE 20
#define BLAST_DOOR_HEALTH 1200
#define FILTER_POWER 15
#define FILTER_ROOM_TILES 100
#define FILTER_TICK_SECONDS 2
#define FILTER_CRANK_SECONDS 120
#define FILTER_CRANK_MAX 600
#define FILTER_CRANK_TIME (5 SECONDS)
#define RATION_BOX_CAPACITY 6

// Air filters that are switched on. Lazily made.
var/global/list/civil_defence_filters

// ---- Air-raid siren ----

/obj/structure/air_raid_siren
	name = "air-raid siren"
	desc = "A motor-driven siren on a post. Wire it to a powered cable. Sound it by hand, or arm it to a running radar station nearby and it will wail whenever aircraft are in the air within the radar's range."
	icon = 'icons/obj/civil_defence.dmi'
	icon_state = "air_raid_siren"
	anchored = TRUE
	density = TRUE
	flags = CONDUCT
	powerneeded = 0
	var/manual = FALSE // sounded by hand
	var/armed = FALSE // follows a radar station
	var/tmp/sounding = FALSE
	var/tmp/next_wail = 0
	var/tmp/next_warning = 0

/obj/structure/air_raid_siren/Destroy()
	manual = FALSE
	armed = FALSE
	siren_set(FALSE)
	processing_objects -= src
	siren_release_power()
	return ..()

/obj/structure/air_raid_siren/after_load()
	..()
	if (manual || armed)
		processing_objects |= src

/obj/structure/air_raid_siren/update_icon()
	icon_state = sounding ? "air_raid_siren_on" : "air_raid_siren"

// TRUE when the grid gave it power.
/// Returns TRUE when the siren can draw the power it needs.
/obj/structure/air_raid_siren/proc/siren_powered()
	powerneeded = SIREN_POWER
	if (draw_cable_power())
		return TRUE
	siren_release_power()
	return FALSE

/// Stops the siren drawing power.
/obj/structure/air_raid_siren/proc/siren_release_power()
	if (powerneeded)
		powerneeded = 0
		if (powersource)
			draw_cable_power()

// A running radar station near enough to arm it to, or null.
/// Returns a working radar station within reach of the siren, or null.
/obj/structure/air_raid_siren/proc/siren_radar()
	for (var/obj/structure/radar_station/R in range(SIREN_RADAR_REACH, src))
		if (R.on)
			return R
	return null

// The aircraft its radar sees, by distance; empty without a radar.
/// Returns the radar contacts seen by the siren's radar, if any.
/obj/structure/air_raid_siren/proc/siren_threats()
	var/obj/structure/radar_station/R = siren_radar()
	return R ? R.radar_contacts() : list()

/// Returns TRUE when the siren should be sounding now.
/obj/structure/air_raid_siren/proc/siren_should_sound()
	if (!manual && !armed)
		return FALSE
	if (!siren_powered())
		return FALSE
	if (manual)
		return TRUE
	var/list/threats = siren_threats()
	return threats.len > 0

/obj/structure/air_raid_siren/process()
	if (QDELETED(src) || (!manual && !armed))
		siren_set(FALSE)
		siren_release_power()
		return PROCESS_KILL
	siren_set(siren_should_sound())

/// Switches the siren on or off according to on.
/obj/structure/air_raid_siren/proc/siren_set(on)
	if (on)
		if (!sounding)
			sounding = TRUE
			next_wail = 0
			next_warning = 0
			update_icon()
		siren_wail()
		return
	if (sounding)
		sounding = FALSE
		update_icon()
		visible_message(SPAN_NOTICE("\The [src] winds down."))

// Everyone who hears it: within SIREN_RANGE, on its level or the next ones up and down.
/// Returns the mobs able to hear the siren, including nearby levels.
/obj/structure/air_raid_siren/proc/siren_listeners()
	. = list()
	var/turf/here = get_turf(src)
	if (!here)
		return
	var/below = multiz_level_below(here.z)
	var/above = multiz_level_above(here.z)
	for (var/mob/living/human/H in human_mob_list)
		var/turf/T = get_turf(H)
		if (!T || (T.z != here.z && T.z != below && T.z != above))
			continue
		if (max(abs(T.x - here.x), abs(T.y - here.y)) > SIREN_RANGE)
			continue
		. += H

// One rise and fall of the wail, and the warning when it is due. Returns how
// many people were warned.
/// Sounds the siren and warns nearby listeners when due.
/obj/structure/air_raid_siren/proc/siren_wail()
	. = 0
	var/turf/here = get_turf(src)
	if (!here)
		return
	var/wail = world.time >= next_wail
	var/warn = world.time >= next_warning
	if (!wail && !warn)
		return
	if (wail)
		next_wail = world.time + SIREN_WAIL_GAP
	if (warn)
		next_warning = world.time + SIREN_WARNING_GAP
	for (var/mob/living/human/H in siren_listeners())
		var/turf/T = get_turf(H)
		var/turf/source = (T.z == here.z) ? here : locate(here.x, here.y, T.z)
		if (wail && (H.client || discord_play_session(H)))
			H.playsound_local(source, 'sound/effects/siren.ogg', 80, FALSE)
		if (warn)
			var/bearing = (T.x == here.x && T.y == here.y) ? "right here" : "to the [dir2text(get_dir(T, source))]"
			to_chat(H, SPAN_DANGER("An air-raid siren is wailing [bearing]! Take cover."))
			.++

/// Starts the siren processing.
/obj/structure/air_raid_siren/proc/siren_start()
	processing_objects |= src
	process()

/obj/structure/air_raid_siren/attack_hand(mob/living/human/H)
	if (!istype(H))
		return ..()
	var/list/choices = list(manual ? "Stop the alarm" : "Sound the alarm", armed ? "Disarm from the radar" : "Arm to the radar")
	var/choice = player_input(H, "[sounding ? "It is wailing." : "It is quiet."] [armed ? "It is armed to the radar." : ""]", "[src]", null, "anything", choices, TRUE)
	if (!choice || QDELETED(src) || !H.Adjacent(src) || H.incapacitated())
		return
	switch (choice)
		if ("Sound the alarm")
			manual = TRUE
			siren_start()
			if (sounding)
				H.visible_message(SPAN_WARNING("[H] throws the switch on \the [src]."))
			else
				to_chat(H, SPAN_WARNING("\The [src] needs a powered cable with [SIREN_POWER] power to spare."))
		if ("Stop the alarm")
			manual = FALSE
			H.visible_message(SPAN_NOTICE("[H] cuts \the [src]."))
			process()
		if ("Arm to the radar")
			armed = TRUE
			to_chat(H, SPAN_NOTICE("You arm \the [src]. It will wail while the radar sees aircraft in the air."))
			if (!siren_radar())
				to_chat(H, SPAN_WARNING("No radar station is running within [SIREN_RADAR_REACH] tiles of it."))
			siren_start()
		if ("Disarm from the radar")
			armed = FALSE
			to_chat(H, SPAN_NOTICE("You disarm \the [src]."))
			process()

/obj/structure/air_raid_siren/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_WRENCH))
		if (manual || armed)
			to_chat(user, SPAN_WARNING("Switch it off first."))
			return
		toggle_anchor(user)
		return
	return ..()

/obj/structure/air_raid_siren/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("It is [sounding ? "wailing" : "quiet"][armed ? ", armed to the radar" : ""][anchored ? "" : " and not bolted down"]."))
	if (armed && !siren_radar())
		to_chat(user, SPAN_WARNING("No radar station is running within [SIREN_RADAR_REACH] tiles of it."))

// ---- Blast door ----

/obj/structure/simple_door/key_door/anyone/blast_door
	name = "blast"
	desc = "A thick steel door on heavy dogs and rubber seals, turned shut by a wheel on its inner face. Shut, it is airtight and stands up to a blast that would blow in a wall."
	icon = 'icons/obj/civil_defence.dmi'
	icon_state = "blast_door"
	material = "steel"
	unique_door_name = "blast"
	override_material = TRUE
	explosion_resistance = BLAST_DOOR_RESISTANCE

/obj/structure/simple_door/key_door/anyone/blast_door/New(_loc, _material = null)
	..(_loc, initial(material))
	basic_icon = initial(icon_state)
	hardness = BLAST_DOOR_HARDNESS
	health = BLAST_DOOR_HEALTH
	initial_health = health
	update_icon()

// The wheel looks to the door's inside, once it has one.
/obj/structure/simple_door/key_door/anyone/blast_door/update_icon()
	icon_state = state ? "blast_door_open" : "blast_door"
	var/inner = door_inner_side()
	if (inner in cardinal)
		dir = inner

/obj/structure/simple_door/key_door/anyone/blast_door/door_looks_shut()
	return density // it is drawn open until it has moved

// The art has no swing frames: show the door as it stands until it has moved.
/obj/structure/simple_door/key_door/anyone/blast_door/Open()
	. = ..()
	flick(icon_state, src)

/obj/structure/simple_door/key_door/anyone/blast_door/Close(automatic_closer = null)
	. = ..(automatic_closer)
	flick(icon_state, src)

/obj/structure/simple_door/key_door/anyone/blast_door/door_opened()
	explosion_resistance = 0
	..()

/obj/structure/simple_door/key_door/anyone/blast_door/door_closed()
	explosion_resistance = BLAST_DOOR_RESISTANCE
	..()

// A devastating blast takes a sixth of its strength; a heavy one a little;
// a light one nothing. An ordinary door is blown in by the first.
/obj/structure/simple_door/key_door/anyone/blast_door/ex_act(severity)
	switch (severity)
		if (1)
			hardness -= BLAST_DOOR_HEAVY_HIT
		if (2)
			hardness -= BLAST_DOOR_MEDIUM_HIT
		else
			return
	CheckHardness()

// ---- Shelter hatch ----

/obj/structure/multiz/ladder/shelter_hatch
	name = "shelter hatch"
	desc = "A steel hatch set flush in the ground over a ladder down to a shelter. From below it can be bolted shut."
	icon = 'icons/obj/civil_defence.dmi'
	icon_state = "shelter_hatch"
	var/open = FALSE
	var/bolted = FALSE

/obj/structure/multiz/ladder/shelter_hatch/New()
	..()
	ladder_list -= src // Never part of the mapped ladder numbering.

/obj/structure/multiz/ladder/shelter_hatch/update_icon()
	icon_state = open ? "shelter_hatch_open" : "shelter_hatch"

/obj/structure/multiz/ladder/shelter_hatch/find_target()
	var/turf/T = paired_turf()
	target = T ? locate(/obj/structure/multiz/ladder/up/shelter_hatch) in T : null // any storey: the hatch ladders pair across the whole tile
	return target

// The ladder under it, set up on clear ground below when there is none yet.
/// Returns the ladder shaft below the shelter hatch, creating it if the ground below is clear, or null.
/obj/structure/multiz/ladder/shelter_hatch/proc/shelter_shaft()
	if (shelter_on_storeys())
		return null
	if (find_target())
		return target
	var/turf/T = paired_turf()
	if (!T || (locate(/obj/structure/multiz) in T) || !ledge_landing_clear(T, TRUE)) // any storey: a tunnel entrance holds the whole tile
		return null
	var/obj/structure/multiz/ladder/up/shelter_hatch/L = new(T)
	L.target = src
	target = L
	return L

/// Opens or closes the shelter hatch for user. Returns FALSE if nothing changed or it is bolted.
/obj/structure/multiz/ladder/shelter_hatch/proc/shelter_set_open(new_open, mob/user)
	if (open == new_open)
		return FALSE
	if (new_open && bolted)
		return FALSE
	open = new_open
	if (!open)
		bolted = FALSE
	update_icon()
	playsound(get_turf(src), new_open ? 'sound/machines/door_open.ogg' : 'sound/machines/door_close.ogg', 50, TRUE)
	if (user)
		user.visible_message(SPAN_NOTICE("[user] [new_open ? "heaves \the [src] open" : "pulls \the [src] shut"]."))
	return TRUE

// Why M cannot climb down through it, or null.
/// Returns a message saying why M cannot use the hatch, or null.
/obj/structure/multiz/ladder/shelter_hatch/proc/shelter_refusal(mob/M)
	if (!open)
		return bolted ? "\The [src] is bolted shut." : "\The [src] is shut."
	if (shelter_on_storeys())
		if (!shelter_floor_below())
			return "Nothing is dug out under \the [src]. Dig a cellar out under it for its ladder."
		if (!loft_walkable(get_turf(src), M, storey_fitting - 1))
			return "Something blocks the foot of the ladder under \the [src]."
		return null
	if (!shelter_shaft())
		return "There is no clear ground below \the [src] for its ladder."
	return null

// Moves M (and what M pulls) through the hatch from piece P. TRUE when moved.
/// Moves mob M through shelter hatch P to the level above or below. Returns TRUE when it moved.
/proc/shelter_hatch_pass(mob/M, obj/structure/multiz/P)
	if (!M || !P)
		return FALSE
	var/obj/structure/multiz/ladder/shelter_hatch/hatch = P
	if (istype(hatch) && hatch.shelter_on_storeys())
		return hatch.shelter_storey_pass(M)
	var/destination_z = P.istop ? multiz_level_below(P.z) : multiz_level_above(P.z)
	var/turf/destination = destination_z ? locate(P.x, P.y, destination_z) : null
	if (!destination || !persistence_movement_allowed(M, destination) || (M.pulling && !persistence_movement_allowed(M.pulling, destination)))
		return FALSE
	if (M.pulling)
		M.pulling.persistence_set_loc(destination)
	M.persistence_set_loc(destination)
	for (var/obj/item/I in M)
		I.update_light()
	playsound(P.loc, 'sound/effects/ladder.ogg', 50, TRUE, -1)
	return TRUE

/obj/structure/multiz/ladder/shelter_hatch/attack_hand(mob/M)
	if (!ishuman(M) || M.restrained())
		return
	if (!open)
		if (bolted)
			to_chat(M, SPAN_WARNING("\The [src] won't budge: it is bolted from below."))
			return
		shelter_set_open(TRUE, M)
		if (shelter_on_storeys())
			shelter_ladder_below()
		else
			shelter_shaft()
		return
	if (M.a_intent == I_GRAB || M.a_intent == I_HARM)
		shelter_set_open(FALSE, M)
		return
	var/why = shelter_refusal(M)
	if (why)
		to_chat(M, SPAN_WARNING(why))
		return
	if (ladder_refuses_load(M))
		return
	M.visible_message(SPAN_NOTICE("[M] starts to climb down \the [src]."))
	if (!do_after(M, 10, src) || QDELETED(src) || !open || ladder_refuses_load(M))
		return
	shelter_hatch_pass(M, src)

/obj/structure/multiz/ladder/shelter_hatch/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("It is [open ? "open. Use grab intent to pull it shut" : (bolted ? "shut and bolted from below" : "shut")]."))
	if (shelter_on_storeys() && !shelter_floor_below())
		to_chat(user, SPAN_NOTICE("Nothing is dug out under it yet. Dig a cellar out under it for its ladder."))

/obj/structure/multiz/ladder/shelter_hatch/ex_act(severity)
	if (severity == 1 && prob(25))
		qdel(src)

// ---- Shelter hatch over a dug storey ----
// A land with no level under it keeps its shelters as storeys of the hatch's
// own tile (storey_cellars.dm). There the hatch needs no second level: its
// ladder is a fitting of the cellar under it, and the two find each other on
// the tile. A map with a level below keeps the ladder on that level.

/// Returns TRUE when this piece is a shelter hatch that goes down to a storey of its own tile, not to a level below.
/obj/structure/multiz/proc/shelter_on_storeys()
	return FALSE

/obj/structure/multiz/ladder/shelter_hatch/shelter_on_storeys()
	return !multiz_level_below(z)

/obj/structure/multiz/ladder/shelter_hatch/on_runtime_spawn()
	..()
	if (shelter_on_storeys())
		shelter_ladder_below()

/obj/structure/multiz/ladder/shelter_hatch/Destroy()
	if (isturf(loc))
		for (var/obj/structure/shelter_ladder/L in loc) // any storey: the storey is checked below
			if (L.storey_fitting == storey_fitting - 1)
				qdel(L)
	return ..()

/// Returns the dug floor under the hatch for its ladder to stand on, or null.
/obj/structure/multiz/ladder/shelter_hatch/proc/shelter_floor_below()
	var/obj/structure/loft/floor = null
	for (var/obj/structure/loft/L in get_turf(src))
		if (QDELETED(L) || L.storey != storey_fitting - 1)
			continue
		if (L.blocks || !L.earth_bound)
			return null
		floor = L
	return floor

// The ladder on the dug floor under the hatch, set up when there is none yet.
/// Returns the shelter ladder on the storey under the hatch, creating it if a floor is dug there, or null.
/obj/structure/multiz/ladder/shelter_hatch/proc/shelter_ladder_below()
	var/turf/T = get_turf(src)
	if (!T || !shelter_on_storeys())
		return null
	for (var/obj/structure/shelter_ladder/L in T) // any storey: the storey is checked below
		if (!QDELETED(L) && L.storey_fitting == storey_fitting - 1)
			return L
	if (!shelter_floor_below())
		return null
	var/obj/structure/shelter_ladder/made = new(T)
	made.storey_fitting_put(storey_fitting - 1)
	return made

/// Returns TRUE when M stands on the dug storey right under this hatch.
/obj/structure/multiz/ladder/shelter_hatch/proc/shelter_under(mob/M)
	return ismob(M) && M.loc == loc && shelter_on_storeys() && storey_of_own(M) == storey_fitting - 1

/// Takes H through the hatch between its own storey and the dug storey under its tile. Returns TRUE when H went.
/obj/structure/multiz/ladder/shelter_hatch/proc/shelter_storey_pass(mob/living/human/H)
	var/turf/T = get_turf(src)
	if (!istype(H) || !T || H.z != T.z || !persistence_movement_allowed(H, T))
		return FALSE
	if (shelter_under(H))
		// Up and out: onto the ground, or the floor the hatch is set in.
		if (storey_fitting)
			var/obj/structure/loft/top = loft_walkable(T, H, storey_fitting)
			if (!top)
				return FALSE
			H.loft_board(top)
		else
			H.loft_leave(T)
	else
		if (storey_of_own(H) != storey_fitting || get_dist(H, T) > 1 || !shelter_floor_below())
			return FALSE
		var/obj/structure/loft/floor = loft_walkable(T, H, storey_fitting - 1)
		if (!floor)
			return FALSE
		shelter_ladder_below()
		H.loft_board(floor)
	for (var/obj/item/I in H)
		I.update_light()
	playsound(T, 'sound/effects/ladder.ogg', 50, TRUE, -1)
	return TRUE

/// Throws or draws the bolt for M under the hatch, pulling it shut first. Returns TRUE when it ends up bolted.
/obj/structure/multiz/ladder/shelter_hatch/proc/shelter_bolt_toggle(mob/M, atom/at)
	if (open)
		shelter_set_open(FALSE, M)
	bolted = !bolted
	playsound(get_turf(at || src), 'sound/effects/door_lock_unlock.ogg', 50, TRUE)
	if (M)
		to_chat(M, SPAN_NOTICE(bolted ? "You throw the bolt on \the [src]." : "You draw the bolt on \the [src]."))
	return bolted

// The ladder on the dug storey under a shelter hatch: the hatch is worked
// from it as from the ladder on a level below.
/obj/structure/shelter_ladder
	name = "shelter ladder"
	desc = "A steel ladder up to a shelter hatch. Use grab intent on it to bolt or unbolt the hatch."
	icon = 'icons/obj/stairs.dmi'
	icon_state = "ladderup"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	layer = 2.4
	not_movable = TRUE
	not_disassemblable = TRUE

/// Returns the shelter hatch over this ladder, or null.
/obj/structure/shelter_ladder/proc/shelter_top()
	for (var/obj/structure/multiz/ladder/shelter_hatch/top in get_turf(src)) // any storey: the storey is checked below
		if (!QDELETED(top) && top.storey_fitting == storey_fitting + 1)
			return top
	return null

// From below: grab intent shuts the hatch and throws the bolt, or draws it;
// a hand opens the hatch (drawing the bolt) or climbs up.
/obj/structure/shelter_ladder/attack_hand(mob/M)
	if (!ishuman(M) || M.restrained())
		return
	var/obj/structure/multiz/ladder/shelter_hatch/top = shelter_top()
	if (!top)
		to_chat(M, SPAN_WARNING("\The [src] leads nowhere."))
		return
	if (M.a_intent == I_GRAB)
		top.shelter_bolt_toggle(M, src)
		return
	if (!top.open)
		top.bolted = FALSE
		top.shelter_set_open(TRUE, M)
		return
	if (!top.shelter_under(M))
		to_chat(M, SPAN_WARNING("Stand at the foot of \the [src] to climb it."))
		return
	if (ladder_refuses_load(M))
		return
	M.visible_message(SPAN_NOTICE("[M] starts to climb up \the [src]."))
	if (!do_after(M, 10, src) || QDELETED(src) || QDELETED(top) || !top.open || !top.shelter_under(M) || ladder_refuses_load(M))
		return
	shelter_hatch_pass(M, top)

/obj/structure/shelter_ladder/attackby(obj/item/W, mob/user)
	attack_hand(user)

/obj/structure/shelter_ladder/ex_act(severity)
	return

// A cellar dug out under a shelter hatch gets the hatch's ladder. Called from
// storey_cellar_lay() (storey_cellars.dm).
/// Sets up the ladder of a shelter hatch on T once storey is dug out under it.
/proc/shelter_hatch_floor_dug(turf/T, storey)
	if (!T)
		return
	for (var/obj/structure/multiz/ladder/shelter_hatch/top in T) // any storey: the storey is checked below
		if (top.storey_fitting == storey + 1)
			top.shelter_ladder_below()

// The ladder under the hatch.
/obj/structure/multiz/ladder/up/shelter_hatch
	name = "shelter ladder"
	desc = "A steel ladder up to a shelter hatch. Use grab intent on it to bolt or unbolt the hatch."

/obj/structure/multiz/ladder/up/shelter_hatch/New()
	..()
	ladder_list -= src

/obj/structure/multiz/ladder/up/shelter_hatch/find_target()
	var/turf/T = paired_turf()
	target = T ? locate(/obj/structure/multiz/ladder/shelter_hatch) in T : null // any storey: the hatch ladders pair across the whole tile
	return target

/obj/structure/multiz/ladder/up/shelter_hatch/Destroy()
	var/obj/structure/multiz/ladder/shelter_hatch/top = target
	target = null
	if (istype(top) && !QDELETED(top))
		top.target = null
	return ..()

// From below: grab intent shuts the hatch and throws the bolt, or draws it;
// a hand opens the hatch (drawing the bolt) or climbs up.
/obj/structure/multiz/ladder/up/shelter_hatch/attack_hand(mob/M)
	if (!ishuman(M) || M.restrained())
		return
	var/obj/structure/multiz/ladder/shelter_hatch/top = target ? target : find_target()
	if (!istype(top))
		to_chat(M, SPAN_WARNING("\The [src] leads nowhere."))
		return
	if (M.a_intent == I_GRAB)
		shelter_toggle_bolt(top, M)
		return
	if (!top.open)
		top.bolted = FALSE
		top.shelter_set_open(TRUE, M)
		return
	if (ladder_refuses_load(M))
		return
	M.visible_message(SPAN_NOTICE("[M] starts to climb up \the [src]."))
	if (!do_after(M, 10, src) || QDELETED(top) || !top.open || ladder_refuses_load(M))
		return
	shelter_hatch_pass(M, src)

/// Bolts or unbolts the shelter hatch top for M.
/obj/structure/multiz/ladder/up/shelter_hatch/proc/shelter_toggle_bolt(obj/structure/multiz/ladder/shelter_hatch/top, mob/M)
	return top.shelter_bolt_toggle(M, src)

// ---- Air filter ----

/obj/structure/air_filter
	name = "air filter"
	desc = "A blower drawing air through a charcoal and asbestos filter box. In a sealed room it keeps out fallout and gas while it runs, on power from a cable or on a hand crank."
	icon = 'icons/obj/civil_defence.dmi'
	icon_state = "air_filter"
	anchored = TRUE
	density = TRUE
	flags = CONDUCT
	powerneeded = 0
	var/on = FALSE
	var/crank_seconds = 0 // running time wound up by hand
	var/tmp/list/clean_turfs // the sealed room it keeps clean, as turf = TRUE (a dug room: as civil_defence_storey_key() = TRUE)
	var/tmp/clean_dug = FALSE // TRUE when clean_turfs is a room dug under the ground

/obj/structure/air_filter/Destroy()
	filter_switch_off(null, null)
	return ..()

/obj/structure/air_filter/after_load()
	..()
	if (on)
		on = FALSE
		filter_switch_on(null)

/obj/structure/air_filter/update_icon()
	icon_state = on ? "air_filter_on" : "air_filter"

/// Returns TRUE when the filter can draw the power it needs.
/obj/structure/air_filter/proc/filter_powered()
	powerneeded = FILTER_POWER
	if (draw_cable_power())
		return TRUE
	powerneeded = 0
	if (powersource)
		draw_cable_power()
	return FALSE

// TRUE when it can run this tick, from the grid or the crank.
/// Returns TRUE when the filter has power or crank time to run for the given seconds.
/obj/structure/air_filter/proc/filter_running_power(seconds)
	if (filter_powered())
		return TRUE
	if (crank_seconds > 0)
		crank_seconds = max(0, crank_seconds - seconds)
		return TRUE
	return FALSE

/// Switches the filter on for user if it has power. Returns TRUE when on.
/obj/structure/air_filter/proc/filter_switch_on(mob/user)
	if (on)
		return TRUE
	if (!filter_powered() && crank_seconds <= 0)
		if (user)
			to_chat(user, SPAN_WARNING("\The [src] needs a powered cable with [FILTER_POWER] power to spare, or a turn of the crank."))
		return FALSE
	on = TRUE
	LAZYDISTINCTADD(civil_defence_filters, src)
	processing_objects |= src
	clean_turfs = filter_room()
	update_icon()
	if (user)
		user.visible_message(SPAN_NOTICE("[user] switches \the [src] on. It starts to hum."))
		if (!clean_turfs)
			to_chat(user, SPAN_WARNING("The room is not sealed: the filter can't keep its air clean."))
	return TRUE

/// Switches the filter off for user, giving reason.
/obj/structure/air_filter/proc/filter_switch_off(mob/user, reason)
	processing_objects -= src
	LAZYREMOVE(civil_defence_filters, src)
	clean_turfs = null
	if (!on)
		return
	on = FALSE
	if (powerneeded)
		powerneeded = 0
		if (powersource)
			draw_cable_power()
	update_icon()
	if (user)
		user.visible_message(SPAN_NOTICE("[user] switches \the [src] off."))
	else if (reason)
		visible_message(SPAN_WARNING(reason))

/obj/structure/air_filter/process()
	if (QDELETED(src) || !on)
		return PROCESS_KILL
	if (!filter_running_power(FILTER_TICK_SECONDS))
		filter_switch_off(null, "\The [src] runs down and stops.")
		return PROCESS_KILL
	clean_turfs = filter_room()

// The sealed room around it, as turf = TRUE, or null when it is open to the
// sky or larger than FILTER_ROOM_TILES.
/// Returns the connected room around the filter, or null.
/obj/structure/air_filter/proc/filter_room()
	var/turf/start = get_turf(src)
	clean_dug = FALSE
	if (!start)
		return null
	if (filter_dug_storey())
		clean_dug = TRUE
		return filter_room_dug(start, storey_fitting)
	var/list/room = list()
	room[start] = TRUE
	var/list/queue = list(start)
	var/i = 1
	while (i <= queue.len)
		var/turf/T = queue[i]
		i++
		var/area/A = T.loc
		if (!A || A.location == AREA_OUTSIDE || building_open_turf(T))
			return null
		for (var/d in cardinal)
			var/turf/N = get_step(T, d)
			if (!N || room[N] || civil_defence_turf_seals(N))
				continue
			if (room.len >= FILTER_ROOM_TILES)
				return null
			room[N] = TRUE
			queue += N
	return room

// The storey of the dug cellar or rock gallery the filter stands in, or 0 on
// the ground, up on a storey or below a ship's deck.
/// Returns the storey this filter stands on when that is dug under the ground, otherwise 0.
/obj/structure/air_filter/proc/filter_dug_storey()
	if (storey_fitting >= 0)
		return 0
	var/obj/structure/loft/floor = loft_at(get_turf(src), storey_fitting)
	return (floor && floor.earth_bound) ? storey_fitting : 0

// The sealed room around a filter under the ground: the dug tiles reachable
// from it, as civil_defence_storey_key() = TRUE. Null when a way up to the
// ground or a tunnel stands open in it, or it is larger than FILTER_ROOM_TILES.
/// Returns the connected dug room around start on storey, or null.
/obj/structure/air_filter/proc/filter_room_dug(turf/start, storey)
	var/list/room = list()
	room[civil_defence_storey_key(start, storey)] = TRUE
	var/list/queue = list(start, storey)
	var/i = 1
	while (i < queue.len)
		var/list/ways = civil_defence_storey_ways(queue[i], queue[i + 1])
		i += 2
		if (!ways)
			return null
		for (var/n = 1, n < ways.len, n += 2)
			var/turf/N = ways[n]
			var/to_storey = ways[n + 1]
			// Out onto the ground, or up into a house: the open air.
			if (to_storey >= 0)
				return null
			var/key = civil_defence_storey_key(N, to_storey)
			if (room[key] || civil_defence_storey_seals(N, to_storey))
				continue
			if (room.len >= FILTER_ROOM_TILES)
				return null
			room[key] = TRUE
			queue += N
			queue += to_storey
	return room

/obj/structure/air_filter/attack_hand(mob/living/human/H)
	if (!istype(H))
		return ..()
	var/choice = player_input(H, "[on ? "It hums." : "It is still."] [crank_seconds > 0 ? "The crank has [round(crank_seconds / 60, 0.1)] minutes wound up." : ""]", "[src]", null, "anything", list(on ? "Switch off" : "Switch on", "Turn the crank"), TRUE)
	if (!choice || QDELETED(src) || !H.Adjacent(src) || H.incapacitated())
		return
	switch (choice)
		if ("Switch on")
			filter_switch_on(H)
		if ("Switch off")
			filter_switch_off(H, null)
		if ("Turn the crank")
			if (crank_seconds >= FILTER_CRANK_MAX)
				to_chat(H, SPAN_NOTICE("The crank is fully wound."))
				return
			H.visible_message(SPAN_NOTICE("[H] starts turning the crank of \the [src]."))
			if (!do_after(H, FILTER_CRANK_TIME, src) || QDELETED(src))
				return
			crank_seconds = min(FILTER_CRANK_MAX, crank_seconds + FILTER_CRANK_SECONDS)
			to_chat(H, SPAN_NOTICE("You wind up [FILTER_CRANK_SECONDS / 60] minutes of running time."))

/obj/structure/air_filter/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_WRENCH))
		if (on)
			to_chat(user, SPAN_WARNING("Switch it off first."))
			return
		toggle_anchor(user)
		return
	return ..()

/obj/structure/air_filter/examine(mob/user)
	..()
	if (!on)
		to_chat(user, SPAN_NOTICE("It is off[crank_seconds > 0 ? ", with [round(crank_seconds / 60, 0.1)] minutes wound up on the crank" : ""]."))
	else if (clean_turfs)
		to_chat(user, SPAN_NOTICE("It is keeping the air of a sealed room of [clean_turfs.len] tiles clean."))
	else if (filter_dug_storey())
		to_chat(user, SPAN_WARNING("It runs, but its room is not sealed: shut the shelter hatch, and close off any steps, ladders or tunnels out of it with a blast or fire door down here."))
	else
		to_chat(user, SPAN_WARNING("It runs, but its room is not sealed: close it with walls, windows and blast or fire doors, under a roof."))

// TRUE when T closes a room's air: a wall, a window, or a shut blast door or
// fire door. Ordinary doors are not airtight.
/// Returns TRUE when turf T is sealed against outside air for civil defence purposes.
/proc/civil_defence_turf_seals(turf/T)
	if (!T || T.density)
		return TRUE
	for (var/obj/O in storey_contents_at(T, 0))
		if (istype(O, /obj/covers))
			var/obj/covers/C = O
			if (C.wall && !C.incomplete)
				return TRUE
		else if (istype(O, /obj/structure/simple_door))
			var/obj/structure/simple_door/D = O
			if (!D.state && (istype(D, /obj/structure/simple_door/key_door/anyone/blast_door) || D.is_fire_door()))
				return TRUE
		else if (istype(O, /obj/structure/window) && !istype(O, /obj/structure/window/barrier) && O.density)
			return TRUE
	return FALSE

/// Returns the name of tile T on storey in a dug room's list.
/proc/civil_defence_storey_key(turf/T, storey)
	return "[T.x],[T.y],[T.z],[storey]"

// TRUE when the dug tile T closes a room's air on storey: a shut blast door or
// fire door, or a window, built down there.
/// Returns TRUE when a fitting of storey on T is sealed against the air beyond it.
/proc/civil_defence_storey_seals(turf/T, storey)
	for (var/obj/structure/O in T) // any storey: the storey is checked below
		if (O.storey_fitting != storey)
			continue
		if (istype(O, /obj/structure/simple_door))
			var/obj/structure/simple_door/D = O
			if (!D.state && (istype(D, /obj/structure/simple_door/key_door/anyone/blast_door) || D.is_fire_door()))
				return TRUE
		else if (istype(O, /obj/structure/window) && !istype(O, /obj/structure/window/barrier) && O.density)
			return TRUE
	return FALSE

// Where the air of dug tile T on storey goes: the dug tiles beside it, and
// the far end of any steps, stairs or ladder there, as a flat list of turf,
// storey pairs. An open shelter hatch over it leads up to the hatch's storey.
// Null when a tunnel mouth opens on it.
/// Returns the tiles the air of T on storey reaches, as turf, storey pairs, or null when a tunnel opens there.
/proc/civil_defence_storey_ways(turf/T, storey)
	. = list()
	for (var/obj/structure/multiz/M in T) // any storey: the storey is checked below
		if (M.shelter_on_storeys())
			var/obj/structure/multiz/ladder/shelter_hatch/hatch = M
			if (hatch.open && hatch.storey_fitting == storey + 1)
				. += T
				. += storey + 1
		else if (M.storey_fitting == storey)
			return null
	for (var/obj/structure/loft_stairs/S in T) // any storey: the storey is checked below
		if (S.from_storey == storey)
			. += S.top_turf()
			. += S.storey
		else if (S.storey == storey && S.top_turf() == T)
			. += T
			. += S.from_storey
	for (var/d in cardinal)
		var/turf/N = get_step(T, d)
		if (!N)
			continue
		// Steps on the next tile that come down, or up, to this one.
		for (var/obj/structure/loft_stairs/S in N) // any storey: the storey is checked below
			if (S.storey == storey && S.top_turf() == T)
				. += N
				. += S.from_storey
		var/dug = FALSE
		for (var/obj/structure/loft/L in N)
			if (QDELETED(L) || L.storey != storey)
				continue
			if (L.blocks)
				dug = FALSE
				break
			dug = TRUE
		if (dug)
			. += N
			. += storey

// TRUE when A stands in a room an air filter keeps clean. Hooked from fallout
// (handle_mutations_and_radiation) and radiation_pulse. A room on the ground
// covers the storeys of its tiles; a room dug under the ground is its own
// storey's tiles.
/// Returns TRUE when the air at A is protected by civil defence filters.
/proc/civil_defence_air_clean(atom/A)
	if (!civil_defence_filters || !civil_defence_filters.len)
		return FALSE
	var/turf/T = get_turf(A)
	if (!T)
		return FALSE
	var/key = null
	for (var/obj/structure/air_filter/F in civil_defence_filters)
		if (!F.on || !F.clean_turfs)
			continue
		if (F.clean_dug)
			if (!key)
				key = civil_defence_storey_key(T, storey_of(A))
			if (F.clean_turfs[key])
				return TRUE
		else if (F.clean_turfs[T])
			return TRUE
	return FALSE

// TRUE when holder R belongs to a chemical gas cloud and target breathes
// filtered air. Hooked from /datum/reagents/splash_mob().
/// Returns TRUE when filtered air stops chemical smoke in reagents R from reaching target.
/proc/civil_defence_gas_blocked(datum/reagents/R, mob/target)
	if (!R || !istype(R.my_atom, /obj/effect/effect/smoke/chem))
		return FALSE
	return civil_defence_air_clean(target)

// ---- Civil-defence ration box ----

/obj/item/civil_defence_rations
	name = "civil-defence ration box"
	desc = "A tin carton for a shelter's stores. Pack food and water into it, then seal it: nothing sealed in it spoils. Opening it tears the seal for good."
	icon = 'icons/obj/civil_defence.dmi'
	icon_state = "ration_box"
	w_class = ITEM_SIZE_NORMAL
	flammable = FALSE
	var/sealed = FALSE

/// Returns TRUE when item W can be packed into the rations.
/obj/item/civil_defence_rations/proc/ration_packable(obj/item/W)
	return istype(W, /obj/item/weapon/reagent_containers/food) || istype(W, /obj/item/weapon/can)

/obj/item/civil_defence_rations/attackby(obj/item/W, mob/user)
	if (!ration_packable(W))
		return ..()
	if (sealed)
		to_chat(user, SPAN_WARNING("\The [src] is sealed."))
		return TRUE
	if (contents.len >= RATION_BOX_CAPACITY)
		to_chat(user, SPAN_WARNING("\The [src] is full."))
		return TRUE
	if (user)
		user.drop_from_inventory(W, src)
	else
		W.forceMove(src)
	if (W.loc != src)
		return TRUE
	to_chat(user, SPAN_NOTICE("You pack \the [W] into \the [src]."))
	return TRUE

/obj/item/civil_defence_rations/attack_self(mob/user)
	if (!sealed)
		ration_seal(user)
		return
	ration_open(user)

/// Seals the rations for user. Returns FALSE when already sealed or empty.
/obj/item/civil_defence_rations/proc/ration_seal(mob/user)
	if (sealed)
		return FALSE
	if (!contents.len)
		if (user)
			to_chat(user, SPAN_WARNING("Pack some food or water into \the [src] first."))
		return FALSE
	sealed = TRUE
	food_keeping_changed(src)
	if (user)
		to_chat(user, SPAN_NOTICE("You seal \the [src]. What is sealed in it will not spoil."))
	return TRUE

// Tears it open: what was packed goes to user's hands or the floor, and the
// carton is gone. Returns the items.
/// Opens the rations for user and returns what was inside.
/obj/item/civil_defence_rations/proc/ration_open(mob/user)
	. = list()
	var/turf/T = get_turf(user ? user : src)
	if (!T)
		return
	if (user)
		user.drop_from_inventory(src)
	for (var/obj/item/I in contents)
		I.forceMove(T)
		. += I
	if (user)
		to_chat(user, SPAN_NOTICE("You tear \the [src] open."))
		for (var/obj/item/I in .)
			if (!user.put_in_hands(I))
				break
	qdel(src)

/obj/item/civil_defence_rations/examine(mob/user)
	..()
	if (sealed)
		to_chat(user, SPAN_NOTICE("It is sealed. Use it in hand to tear it open."))
	else
		to_chat(user, SPAN_NOTICE("It holds [contents.len] of [RATION_BOX_CAPACITY] items. Use it in hand to seal it."))

// Packed and sealed: two meal packs and two cans of water.
/obj/item/civil_defence_rations/stocked
	sealed = TRUE

/obj/item/civil_defence_rations/stocked/New()
	..()
	new /obj/item/weapon/reagent_containers/food/snacks/MRE/generic(src)
	new /obj/item/weapon/reagent_containers/food/snacks/MRE/generic(src)
	new /obj/item/weapon/reagent_containers/food/drinks/can/water(src)
	new /obj/item/weapon/reagent_containers/food/drinks/can/water(src)

// TRUE when food in A keeps: A is a sealed ration box. Hooked from food_decay_step().
/// Returns TRUE when A is a civil defence ration pack that is still sealed.
/proc/civil_defence_rations_keep(atom/A)
	var/obj/item/civil_defence_rations/R = A
	return istype(R) && R.sealed

#undef SIREN_POWER
#undef SIREN_RANGE
#undef SIREN_RADAR_REACH
#undef SIREN_WAIL_GAP
#undef SIREN_WARNING_GAP
#undef BLAST_DOOR_HARDNESS
#undef BLAST_DOOR_HEAVY_HIT
#undef BLAST_DOOR_MEDIUM_HIT
#undef BLAST_DOOR_RESISTANCE
#undef BLAST_DOOR_HEALTH
#undef FILTER_POWER
#undef FILTER_ROOM_TILES
#undef FILTER_TICK_SECONDS
#undef FILTER_CRANK_SECONDS
#undef FILTER_CRANK_MAX
#undef FILTER_CRANK_TIME
#undef RATION_BOX_CAPACITY
