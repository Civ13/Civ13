// Postwar home appliances and music (1900s gap audit, item 6).
//
// Electric household machines and music players from the 1940s-60s. All of
// them run from the cable grid like the smart heater: drag an adjacent laid
// cable onto one, or stand it in reach of a wall outlet, and it draws power
// only while it works.
// - air conditioner: cools the air people feel in its room (feels_like.dm calls
//   air_conditioner_feels_like), so they stop overheating;
// - dishwasher: washes the leftovers and blood off plates, bowls, glasses and
//   cutlery in one short cycle;
// - microwave oven: cooks food fast through the oven's own cooking pass, so it
//   makes what an oven makes and nothing new;
// - vacuum cleaner: lifts dust, ash, debris, flour and cobwebs off a tile next
//   to a live cable or outlet. Wet mess still needs a mop;
// - record player and jukebox: play vinyl records (existing tracks from
//   sound/music) to the people in earshot. A jukebox plays its records in turn;
// - electric guitar and amplifier: the guitar plays like the acoustic one but
//   barely carries unplugged; near a live amplifier it is heard much farther
//   (instrument_song.dm calls instrument_amplified_listeners);
// - film projector and cinema screen: the projector, facing a screen a few
//   tiles off, shows one of a few short films scene by scene.
// Art by Fable (icons/obj/postwar_home.dmi, tests/sprites/create_postwar_home.py).

#define POSTWAR_AC_RANGE 3 // tiles, in the same area
#define POSTWAR_AC_TARGET 20 // C: it cools the felt air towards this, never below
#define POSTWAR_AC_MAX_DROP 12 // C it can take off at most
#define POSTWAR_DISH_CAPACITY 8
#define POSTWAR_DISH_CYCLE 150 // 15 seconds
#define POSTWAR_MICROWAVE_CYCLE 50 // 5 seconds, an oven takes 5 to 30
#define POSTWAR_MUSIC_REACH 7
#define POSTWAR_MUSIC_CHANNEL 781
#define POSTWAR_MUSIC_VOLUME 50
#define POSTWAR_JUKEBOX_RECORDS 6
#define POSTWAR_AMP_CORD 2 // tiles from guitar to amplifier
#define POSTWAR_AMP_REACH 25
#define POSTWAR_UNPLUGGED_REACH 4
#define POSTWAR_SCREEN_RANGE 6
#define POSTWAR_FILM_SCENE_TICKS 2 // object process ticks (2 s each) per scene

// Air conditioners that exist, filled on first use.
var/global/list/postwar_air_conditioners

// ---- shared appliance base ----------------------------------------------------

/obj/structure/postwar_appliance
	icon = 'icons/obj/postwar_home.dmi'
	anchored = TRUE
	density = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	powerneeded = 3
	var/base_state = ""
	var/tmp/running = FALSE

/obj/structure/postwar_appliance/persistence_runtime_var(key)
	return key == "running" || ..()

/obj/structure/postwar_appliance/New()
	..()
	update_icon()

/obj/structure/postwar_appliance/Destroy()
	processing_objects -= src
	power_point_unlink_source()
	return ..()

/obj/structure/postwar_appliance/update_icon()
	icon_state = running ? "[base_state]_on" : base_state

// Power for one check of the appliance's work.
/// Returns TRUE when the appliance is anchored and drawing cable power.
/obj/structure/postwar_appliance/proc/appliance_power()
	return anchored && isturf(loc) && draw_cable_power()

/// Releases the power the appliance was drawing from its power source.
/obj/structure/postwar_appliance/proc/release_power()
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)

/// Returns TRUE when H is conscious, has hands and stands next to the appliance.
/obj/structure/postwar_appliance/proc/can_use(mob/living/human/H)
	return istype(H) && H.stat == CONSCIOUS && H.can_use_hands() && within_reach(H, src)

/obj/structure/postwar_appliance/MouseDrop_T(atom/movable/O, mob/living/human/H)
	if (istype(O, /obj/structure/cable))
		civ_attach_cable(O, H)
		return
	return ..()

/obj/structure/postwar_appliance/attackby(obj/item/W, mob/living/human/H)
	if (is_tool(W, TOOL_WRENCH))
		if (running)
			to_chat(H, SPAN_WARNING("Switch \the [src] off first."))
			return
		if (timed_toggle_anchor(H) && !anchored)
			power_point_unlink_source()
		return
	return ..()

/obj/structure/postwar_appliance/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("It runs on electricity: drag an adjacent laid cable onto it, or set it near a wall outlet."))

// ---- air conditioner ------------------------------------------------------------

/obj/structure/postwar_appliance/air_conditioner
	name = "air conditioner"
	desc = "A boxy electric air conditioner that blows cool, dry air into the room."
	icon_state = "air_conditioner"
	base_state = "air_conditioner"
	powerneeded = 6
	var/on = FALSE

/obj/structure/postwar_appliance/air_conditioner/New()
	..()
	LAZYADD(postwar_air_conditioners, src)

/obj/structure/postwar_appliance/air_conditioner/after_load()
	. = ..()
	LAZYINITLIST(postwar_air_conditioners)
	postwar_air_conditioners |= src
	if (on)
		processing_objects |= src

/obj/structure/postwar_appliance/air_conditioner/Destroy()
	if (postwar_air_conditioners)
		postwar_air_conditioners -= src
	return ..()

/obj/structure/postwar_appliance/air_conditioner/attack_hand(mob/living/human/H)
	if (!can_use(H))
		return
	on = !on
	if (on)
		processing_objects |= src
	else
		processing_objects -= src
		release_power()
	cooling()
	to_chat(H, "You switch \the [src] [on ? "on" : "off"].")

/obj/structure/postwar_appliance/air_conditioner/process()
	if (!on)
		return PROCESS_KILL
	cooling()

// TRUE while it is switched on and has power; keeps the sprite in step.
/// Updates and returns whether the air conditioner is cooling, based on it being on and powered.
/obj/structure/postwar_appliance/air_conditioner/proc/cooling()
	. = on && appliance_power()
	if (. != running)
		running = .
		update_icon()

/obj/structure/postwar_appliance/air_conditioner/examine(mob/user)
	..()
	to_chat(user, on ? (running ? "It hums, blowing cool air." : "It is switched on but has no power.") : "It is switched off.")

// Called by feels_like_temperature() (feels_like.dm): a running air
// conditioner within reach in the same area cools the air a person feels.
/// Returns the felt temperature at T, lowered if a working air conditioner is nearby.
/proc/air_conditioner_feels_like(turf/T, temp_c)
	if (!T || !LAZYLEN(postwar_air_conditioners) || temp_c <= POSTWAR_AC_TARGET)
		return temp_c
	var/area/A = T.loc
	for (var/obj/structure/postwar_appliance/air_conditioner/AC in postwar_air_conditioners)
		if (AC.z != T.z || get_dist(AC, T) > POSTWAR_AC_RANGE || get_area(AC) != A)
			continue
		if (AC.cooling())
			return max(POSTWAR_AC_TARGET, temp_c - POSTWAR_AC_MAX_DROP)
	return temp_c

// ---- dishwasher -----------------------------------------------------------------

/obj/structure/postwar_appliance/dishwasher
	name = "dishwasher"
	desc = "An electric dishwasher with wire racks. Load plates, bowls, glasses and cutlery, then run a wash."
	icon_state = "dishwasher"
	base_state = "dishwasher"
	powerneeded = 5
	var/tmp/cycle_epoch = 0

/obj/structure/postwar_appliance/dishwasher/persistence_runtime_var(key)
	return key == "cycle_epoch" || ..()

// Tableware a dishwasher takes.
/// Returns TRUE when item I is a dish that can be washed.
/proc/postwar_dish(obj/item/I)
	return istype(I, /obj/item/kitchen) || istype(I, /obj/item/trash/tray) || istype(I, /obj/item/weapon/material/kitchen/utensil) || istype(I, /obj/item/weapon/material/kitchen/rollingpin) || istype(I, /obj/item/weapon/reagent_containers/food/drinks/drinkingglass) || istype(I, /obj/item/weapon/reagent_containers/food/drinks/britmug) || istype(I, /obj/item/weapon/reagent_containers/food/drinks/teapot) || istype(I, /obj/item/weapon/reagent_containers/food/drinks/clay) || istype(I, /obj/item/weapon/reagent_containers/food/drinks/golden_cup) || istype(I, /obj/item/weapon/reagent_containers/glass/small_pot) || istype(I, /obj/item/weapon/reagent_containers/glass/beaker)

// Washes one piece: rinses out what is left in it and the blood on it.
/// Empties and cleans the dish I.
/proc/postwar_wash_dish(obj/item/I)
	if (I.reagents)
		I.reagents.clear_reagents()
	I.clean_blood()

/obj/structure/postwar_appliance/dishwasher/attackby(obj/item/W, mob/living/human/H)
	if (!postwar_dish(W))
		return ..()
	if (running)
		to_chat(H, SPAN_WARNING("\The [src] is running."))
		return
	if (contents.len >= POSTWAR_DISH_CAPACITY)
		to_chat(H, SPAN_WARNING("\The [src] is full."))
		return
	H.remove_from_mob(W)
	W.forceMove(src)
	to_chat(H, SPAN_NOTICE("You put \the [W] in \the [src]."))

/obj/structure/postwar_appliance/dishwasher/attack_hand(mob/living/human/H)
	if (!can_use(H))
		return
	if (running)
		to_chat(H, SPAN_WARNING("\The [src] is running."))
		return
	if (!contents.len)
		to_chat(H, "\The [src] is empty.")
		return
	var/choice = player_input(H, "Run a wash, or take the dishes out?", name, null, "anything", list("Run a wash", "Take the dishes out", "Cancel"), TRUE)
	if (!can_use(H) || running)
		return
	if (choice == "Take the dishes out")
		for (var/obj/item/I in contents)
			I.forceMove(loc)
	else if (choice == "Run a wash" && !start_cycle())
		to_chat(H, SPAN_WARNING("\The [src] has no power."))

/// Starts a wash cycle if the dishwasher holds items and has power. Returns TRUE when started.
/obj/structure/postwar_appliance/dishwasher/proc/start_cycle()
	if (running || !contents.len || !appliance_power())
		return FALSE
	running = TRUE
	cycle_epoch++
	update_icon()
	processing_objects |= src
	visible_message(SPAN_NOTICE("\The [src] starts to wash."))
	addtimer(CALLBACK(src, PROC_REF(finish_cycle), cycle_epoch), POSTWAR_DISH_CYCLE)
	return TRUE

/obj/structure/postwar_appliance/dishwasher/process()
	if (!running)
		return PROCESS_KILL
	if (!appliance_power())
		cancel_unpowered_cycle()
		return PROCESS_KILL

// Internal cancellation path: leave the dishes exactly as they are.
/obj/structure/postwar_appliance/dishwasher/proc/cancel_unpowered_cycle()
	cycle_epoch++
	running = FALSE
	processing_objects -= src
	release_power()
	update_icon()
	visible_message(SPAN_WARNING("\The [src] loses power and stops."))

/// Finishes the wash cycle for the given epoch, washing the contents. Returns TRUE when it finished.
/obj/structure/postwar_appliance/dishwasher/proc/finish_cycle(epoch)
	if (QDELETED(src) || !running || epoch != cycle_epoch)
		return FALSE
	// The timer can finish before the next power-poll tick.
	if (!appliance_power())
		cancel_unpowered_cycle()
		return FALSE
	for (var/obj/item/I in contents)
		postwar_wash_dish(I)
	running = FALSE
	processing_objects -= src
	release_power()
	update_icon()
	visible_message(SPAN_NOTICE("\The [src] finishes washing."))
	return TRUE

/obj/structure/postwar_appliance/dishwasher/Destroy()
	for (var/obj/item/I in contents)
		I.forceMove(loc)
	return ..()

// ---- microwave oven -------------------------------------------------------------

// An oven subtype, so it cooks through the oven's own pass (oven.dm process())
// and its food is the oven's food. It takes no fuel and no pots.
/obj/structure/oven/microwave
	name = "microwave oven"
	desc = "An electric box that cooks food in seconds. Put food in and switch it on."
	icon = 'icons/obj/postwar_home.dmi'
	icon_state = "microwave"
	base_state = "microwave"
	open_flame = FALSE
	max_space = 6
	fuel = 0
	cooking_time = POSTWAR_MICROWAVE_CYCLE
	powerneeded = 6

/obj/structure/oven/microwave/persistence_runtime_var(key)
	return key == "on" || ..()

/obj/structure/oven/microwave/after_load()
	..()
	// The timer does not survive reload. Leave the food inside for a new cycle.
	on = FALSE
	update_icon()

/obj/structure/oven/microwave/MouseDrop_T(atom/movable/O, mob/living/human/H)
	if (istype(O, /obj/structure/cable))
		civ_attach_cable(O, H)
		return
	return ..()

/// Returns TRUE when the microwave is anchored and drawing cable power.
/obj/structure/oven/microwave/proc/microwave_power()
	return anchored && isturf(loc) && draw_cable_power()

/obj/structure/oven/microwave/attackby(obj/item/I, mob/living/human/H)
	if (!istype(H) || !I)
		return
	if (is_tool(I, TOOL_WRENCH))
		if (on)
			to_chat(H, SPAN_WARNING("Wait for \the [src] to finish."))
			return
		if (timed_toggle_anchor(H) && !anchored)
			power_point_unlink_source()
		return
	if (!istype(I, /obj/item/weapon/reagent_containers/food/snacks))
		to_chat(H, SPAN_WARNING("Only food goes in \the [src]."))
		return
	if (on)
		to_chat(H, SPAN_WARNING("\The [src] is running."))
		return
	var/space = max_space
	for (var/obj/item/II in contents)
		space -= II.w_class
	if (space - I.w_class < 0)
		to_chat(H, SPAN_WARNING("\The [src] is full."))
		return
	H.remove_from_mob(I)
	I.forceMove(src)
	to_chat(H, SPAN_NOTICE("You put \the [I] in \the [src]."))

/obj/structure/oven/microwave/attack_hand(mob/living/human/H)
	if (!istype(H) || !within_reach(H, src))
		return
	if (on)
		to_chat(H, SPAN_WARNING("\The [src] is running."))
		return
	if (!start_cooking())
		to_chat(H, SPAN_WARNING(contents.len ? "\The [src] has no power." : "\The [src] is empty."))

/// Starts the microwave if it holds food and has power. Returns TRUE when started.
/obj/structure/oven/microwave/proc/start_cooking()
	if (on || !contents.len || !microwave_power())
		return FALSE
	on = TRUE
	fire_epoch++
	update_icon()
	visible_message(SPAN_NOTICE("\The [src] hums."))
	addtimer(CALLBACK(src, PROC_REF(finish_cooking), fire_epoch), cooking_time)
	return TRUE

/// Finishes the microwave's cooking for the given epoch, cooking the food. Returns TRUE when it finished.
/obj/structure/oven/microwave/proc/finish_cooking(epoch)
	if (QDELETED(src) || !on || epoch != fire_epoch)
		return FALSE
	on = FALSE
	fire_epoch++
	if (microwave_power())
		process() // the oven's cooking pass; it sets the food out on the tile
		playsound(src, 'sound/machines/ping.ogg', 40, TRUE)
	else
		visible_message(SPAN_WARNING("\The [src] loses power."))
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)
	update_icon()
	return TRUE

// ---- vacuum cleaner -------------------------------------------------------------

/obj/item/vacuum_cleaner
	name = "vacuum cleaner"
	desc = "An upright electric vacuum cleaner on a long cord. Use it on a floor next to a live cable or within reach of a wall outlet."
	icon = 'icons/obj/postwar_home.dmi'
	icon_state = "vacuum_cleaner"
	w_class = ITEM_SIZE_LARGE
	force = WEAPON_FORCE_WEAK
	value = 20

// Dry mess a vacuum lifts. Blood, vomit, smudges and paint need a mop.
/// Returns TRUE when a vacuum cleaner can pick up the cleanable decal C.
/proc/vacuum_can_lift(obj/effect/decal/cleanable/C)
	return istype(C, /obj/effect/decal/cleanable/dirt) || istype(C, /obj/effect/decal/cleanable/ash) || istype(C, /obj/effect/decal/cleanable/debris) || istype(C, /obj/effect/decal/cleanable/flour) || istype(C, /obj/effect/decal/cleanable/cobweb) || istype(C, /obj/effect/decal/cleanable/generic)

// Lifts what it can from T. Returns how much it took.
/// Removes dirt and light mess from turf T. Returns how many items were cleaned.
/proc/vacuum_turf(turf/T, atom/who = null)
	. = 0
	for (var/obj/effect/decal/cleanable/C in storey_contents(T, who))
		if (vacuum_can_lift(C))
			qdel(C)
			.++
	if (T.dirt)
		T.dirt = FALSE
		.++

// A live cable next to A, or a working power point that reaches A.
/// Returns TRUE when a live power cable or power point is close enough to A to plug into.
/proc/postwar_socket_near(atom/A)
	var/turf/T = get_turf(A)
	if (!T)
		return FALSE
	for (var/obj/structure/cable/C in range(1, T))
		if (C.powered && C.powerflow > 0)
			return TRUE
	for (var/obj/structure/power_point/P in power_points)
		if (P.z == T.z && get_dist(P, T) <= P.reach && P.in_service() && P.live_power() && P.line_clear(T))
			return TRUE
	return FALSE

/obj/item/vacuum_cleaner/afterattack(atom/A, mob/user, proximity)
	if (!proximity)
		return
	var/turf/T = get_turf(A)
	if (!T || !(istype(A, /turf) || istype(A, /obj/effect/decal/cleanable)))
		return ..()
	var/found = T.dirt
	for (var/obj/effect/decal/cleanable/C in storey_contents(T, src))
		if (vacuum_can_lift(C))
			found = TRUE
			break
	if (!found)
		to_chat(user, "There is nothing here the vacuum can lift.")
		return
	if (!postwar_socket_near(user))
		to_chat(user, SPAN_WARNING("The cord does not reach a live cable or wall outlet."))
		return
	user.visible_message(SPAN_NOTICE("[user] runs \the [src] over \the [T]."))
	if (!do_after(user, 20, T) || !postwar_socket_near(user))
		return
	if (vacuum_turf(T, user))
		to_chat(user, SPAN_NOTICE("You vacuum the floor clean."))

// ---- vinyl records --------------------------------------------------------------

// Title, sound file and length in deciseconds of every pressing. Existing
// tracks from sound/music, loaded at play time so they add nothing to the
// resource file.
/// Returns the list of vinyl records as title, sound file and length entries.
/proc/vinyl_record_catalog()
	return list(
		list("Uranium Fever", "sound/music/uranium_fever.ogg", 1400),
		list("The Great Escape", "sound/music/the_great_escape.ogg", 1360),
		list("The Good, the Bad and the Ugly", "sound/music/good_bad_ugly.ogg", 1620),
		list("Born to Be Wild", "sound/music/borntobewild.ogg", 2100),
		list("Fortunate Son", "sound/music/fortunate_son.ogg", 1420),
		list("Little Green Bag", "sound/music/little_green_bag.ogg", 1940),
		list("Katyusha", "sound/music/katyusha.ogg", 1480),
		list("Bella Ciao", "sound/music/bella_ciao.ogg", 1350))

/obj/item/vinyl_record
	name = "vinyl record"
	desc = "A black vinyl gramophone record in a paper sleeve. Play it on a record player or a jukebox."
	icon = 'icons/obj/postwar_home.dmi'
	icon_state = "vinyl_record"
	w_class = ITEM_SIZE_SMALL
	value = 5
	var/track_title = null
	var/track = null
	var/track_length = 0

// A freshly pressed record carries a song from the catalogue.
// A restored record keeps its saved track (restore_contract.dm).
/obj/item/vinyl_record/New()
	..()
	if (!track && !restoring)
		set_track(pick(vinyl_record_catalog()))

/// Sets the record's track title, sound file and length from entry and renames it.
/obj/item/vinyl_record/proc/set_track(list/entry)
	track_title = entry[1]
	track = entry[2]
	track_length = entry[3]
	name = "vinyl record ([track_title])"

/obj/item/vinyl_record/examine(mob/user)
	..()
	if (track_title)
		to_chat(user, "The label reads \"[track_title]\".")

// ---- record player and jukebox --------------------------------------------------

/obj/structure/postwar_appliance/music_player
	powerneeded = 2
	var/max_records = 1
	var/tmp/obj/item/vinyl_record/now_playing = null
	var/tmp/track_started = 0
	var/tmp/play_index = 0
	var/tmp/list/listeners = null // ckeys that were sent the current track
	var/tmp/list/discord_listeners = null // discord play sessions that were sent the current track

/obj/structure/postwar_appliance/music_player/persistence_runtime_var(key)
	return key == "now_playing" || key == "track_started" || key == "play_index" || key == "listeners" || key == "discord_listeners" || ..()

/obj/structure/postwar_appliance/music_player/record_player
	name = "record player"
	desc = "An electric record player with a hinged lid and a built-in speaker. Put a vinyl record on it to play."
	icon_state = "record_player"
	base_state = "record_player"
	density = FALSE

/obj/structure/postwar_appliance/music_player/jukebox
	name = "jukebox"
	desc = "A tall, chromed jukebox. It holds a stack of records and plays them one after another."
	icon_state = "jukebox"
	base_state = "jukebox"
	powerneeded = 4
	max_records = POSTWAR_JUKEBOX_RECORDS

/// Returns whether H can operate the controls for approved digital tracks.
/obj/structure/postwar_appliance/music_player/jukebox/proc/can_use_approved_music(mob/living/human/H)
	return !QDELETED(src) && !QDELETED(H) && anchored && isturf(loc) && H.z == z && !H.lying && can_use(H)

/// Uses the same local hearing area as a vinyl record.
/obj/structure/postwar_appliance/music_player/jukebox/proc/approved_music_audience()
	return hearers(POSTWAR_MUSIC_REACH, get_turf(src))

/obj/structure/postwar_appliance/music_player/jukebox/attack_hand(mob/living/human/H)
	if (running || !civ_radio_music_service().has_jukebox_tracks)
		return ..()
	if (!can_use_approved_music(H))
		return
	var/datum/civ_radio_music/music = civ_radio_music
	var/list/playing = music.local_playing[src]
	var/list/owned = playing ? null : music.jukebox_tracks(H)
	if (!playing && !owned.len)
		return ..()
	var/list/choices = list()
	if (playing)
		choices += "Listen to jukebox"
		if (playing["owner"] == music.jukebox_account(H))
			choices += "Stop approved MP3"
	else
		choices += "Vinyl records"
		choices += "Play my approved MP3"
	var/choice = player_input(H, "Choose how to use the jukebox.", name, null, "anything", choices, TRUE)
	if (!can_use_approved_music(H) || running || music.local_playing[src] != playing)
		return
	switch(choice)
		if ("Vinyl records")
			return ..()
		if ("Listen to jukebox")
			return music.open_jukebox(src, H)
		if ("Stop approved MP3")
			if (playing["owner"] == music.jukebox_account(H))
				music.stop_jukebox(src)
		if ("Play my approved MP3")
			var/id = owned.len == 1 ? owned[1] : player_input(H, "Choose your approved track ID.", name, null, "anything", owned, TRUE)
			if (id && !music.start_jukebox(src, H, id))
				to_chat(H, SPAN_WARNING("The jukebox could not start that track. Check power and try again."))

/obj/structure/postwar_appliance/music_player/jukebox/start_music()
	if (civ_radio_music?.local_playing?[src])
		return FALSE
	return ..()

/obj/structure/postwar_appliance/music_player/jukebox/update_icon()
	. = ..()
	if (civ_radio_music?.local_playing?[src])
		icon_state = "[base_state]_on"

/obj/structure/postwar_appliance/music_player/jukebox/Destroy()
	civ_radio_music?.stop_jukebox(src)
	return ..()

/// Returns the list of vinyl records inside the music player.
/obj/structure/postwar_appliance/music_player/proc/records()
	. = list()
	for (var/obj/item/vinyl_record/R in contents)
		. += R

/obj/structure/postwar_appliance/music_player/attackby(obj/item/W, mob/living/human/H)
	if (!istype(W, /obj/item/vinyl_record))
		return ..()
	var/list/held = records()
	if (held.len >= max_records)
		to_chat(H, SPAN_WARNING("\The [src] cannot take another record."))
		return
	H.remove_from_mob(W)
	W.forceMove(src)
	to_chat(H, SPAN_NOTICE("You put \the [W] in \the [src]."))

/obj/structure/postwar_appliance/music_player/attack_hand(mob/living/human/H)
	if (!can_use(H))
		return
	if (running)
		stop_music()
		to_chat(H, "You stop \the [src].")
		return
	var/list/held = records()
	if (!held.len)
		to_chat(H, "There is no record in \the [src].")
		return
	var/choice = player_input(H, "Play the music, or take a record out?", name, null, "anything", list("Play", "Take a record out", "Cancel"), TRUE)
	if (!can_use(H) || running)
		return
	if (choice == "Take a record out")
		held = records()
		var/obj/item/vinyl_record/R = held.len > 1 ? player_input(H, "Which record?", name, null, "anything", held, TRUE) : (held.len ? held[1] : null)
		if (istype(R) && R.loc == src && can_use(H))
			R.forceMove(loc)
			H.put_in_hands(R)
	else if (choice == "Play" && !start_music())
		to_chat(H, SPAN_WARNING("\The [src] has no power."))

/// Starts playing the first record if the player has records and power. Returns TRUE when started.
/obj/structure/postwar_appliance/music_player/proc/start_music()
	var/list/held = records()
	if (running || !held.len || !appliance_power())
		return FALSE
	running = TRUE
	play_index = 1
	update_icon()
	processing_objects |= src
	begin_track(held[1])
	return TRUE

/// Begins playing record R and refreshes the listeners.
/obj/structure/postwar_appliance/music_player/proc/begin_track(obj/item/vinyl_record/R)
	SET_WEAK(now_playing, R)
	track_started = world.time
	visible_message(SPAN_NOTICE("\The [src] starts to play \"[R.track_title]\"."))
	refresh_listeners(TRUE)

/// Returns TRUE when the current track has finished or its record is gone.
/obj/structure/postwar_appliance/music_player/proc/track_over()
	return !now_playing || now_playing.loc != src || world.time - track_started >= now_playing.track_length

/obj/structure/postwar_appliance/music_player/process()
	if (!running)
		return PROCESS_KILL
	if (!appliance_power())
		stop_music("\The [src] loses power and falls silent.")
		return PROCESS_KILL
	if (track_over())
		next_track()
	else
		refresh_listeners(FALSE)

// The next record in the stack, or silence after the last one.
/// Moves to the next record, or stops the music at the end.
/obj/structure/postwar_appliance/music_player/proc/next_track()
	var/list/held = records()
	play_index++
	if (max_records <= 1 || play_index > held.len)
		stop_music("\The [src] comes to the end of the music.")
		return
	begin_track(held[play_index])

// Sends the track to everyone who has come into earshot (everyone, for a new
// track) and silences it for anyone who has walked off.
/// Updates which nearby clients hear the music, silencing those who left. fresh forces a resend.
/obj/structure/postwar_appliance/music_player/proc/refresh_listeners(fresh)
	var/list/heard = list()
	var/list/heard_discord = list()
	for (var/mob/M in hearers(POSTWAR_MUSIC_REACH, get_turf(src)))
		if (M.client && M.ckey)
			heard[M.ckey] = M.client
		else
			var/datum/agent_character/discord/play = discord_play_session(M)
			if (play && play.watch)
				heard_discord |= play
	for (var/key in listeners)
		if (!heard[key])
			var/client/gone = directory[key]
			if (gone)
				gone << sound(null, channel = POSTWAR_MUSIC_CHANNEL)
	for (var/datum/agent_character/discord/gone_play in discord_listeners)
		if (!(gone_play in heard_discord))
			gone_play.watch?.hear_loop(POSTWAR_MUSIC_CHANNEL, null, 0)
	for (var/key in heard)
		if (fresh || !(key in listeners))
			send_track(heard[key])
	if (now_playing && now_playing.track)
		var/offset = max(0, (world.time - track_started) / 10)
		for (var/datum/agent_character/discord/play in heard_discord)
			if (fresh || !(play in discord_listeners))
				play.watch?.hear_loop(POSTWAR_MUSIC_CHANNEL, now_playing.track, POSTWAR_MUSIC_VOLUME, FALSE, offset, TRUE)
	listeners = list()
	for (var/key in heard)
		listeners += key
	discord_listeners = heard_discord.len ? heard_discord : null

/// Sends the current track sound to client C.
/obj/structure/postwar_appliance/music_player/proc/send_track(client/C)
	if (!C || !now_playing || !now_playing.track)
		return
	var/sound/S = sound(file(now_playing.track), FALSE, FALSE, POSTWAR_MUSIC_CHANNEL, POSTWAR_MUSIC_VOLUME)
	S.offset = max(0, (world.time - track_started) / 10) // someone walking in hears it from where it is
	C << S

/// Stops the music for all listeners and powers the player down, showing message.
/obj/structure/postwar_appliance/music_player/proc/stop_music(message)
	for (var/key in listeners)
		var/client/C = directory[key]
		if (C)
			C << sound(null, channel = POSTWAR_MUSIC_CHANNEL)
	for (var/datum/agent_character/discord/play in discord_listeners)
		play.watch?.hear_loop(POSTWAR_MUSIC_CHANNEL, null, 0)
	listeners = null
	discord_listeners = null
	SET_WEAK(now_playing, null)
	play_index = 0
	running = FALSE
	processing_objects -= src
	release_power()
	update_icon()
	if (message)
		visible_message(SPAN_NOTICE(message))

/obj/structure/postwar_appliance/music_player/Destroy()
	stop_music()
	for (var/obj/item/vinyl_record/R in contents)
		R.forceMove(loc)
	return ..()

/obj/structure/postwar_appliance/music_player/examine(mob/user)
	..()
	var/list/held = records()
	to_chat(user, running && now_playing ? "It is playing \"[now_playing.track_title]\"." : "It holds [held.len] record\s.")

// ---- electric guitar and amplifier ----------------------------------------------

/obj/item/shamisen/era/guitar/electric
	name = "electric guitar"
	desc = "A solid-bodied electric guitar. Unplugged it is barely heard; near a live amplifier it fills a hall."
	icon = 'icons/obj/postwar_home.dmi'
	icon_state = "electric_guitar"
	sample_set = "guitar"
	var/tmp/amp_beat_time = -1
	var/tmp/list/amp_beat_listeners = null

/obj/item/shamisen/era/guitar/electric/persistence_runtime_var(key)
	return key == "amp_beat_time" || key == "amp_beat_listeners" || ..()

/// Returns a live guitar amp within cord range of this guitar, or null.
/obj/item/shamisen/era/guitar/electric/proc/live_amp()
	var/turf/T = get_turf(src)
	if (!T)
		return null
	for (var/obj/structure/postwar_appliance/guitar_amp/A in range(POSTWAR_AMP_CORD, T))
		if (A.amp_live())
			return A
	return null

// Who hears this beat: the near few unplugged, a wide room through an amplifier.
// One earshot scan per beat, like instrument_listeners().
/// Returns the listeners who hear this guitar, widened by a nearby live amp or limited by the unplugged reach.
/obj/item/shamisen/era/guitar/electric/proc/reach_listeners(turf/source, list/listeners)
	var/obj/structure/postwar_appliance/guitar_amp/A = live_amp()
	if (!A)
		var/list/near = list()
		for (var/mob/M in listeners)
			if (get_dist(M, source) <= POSTWAR_UNPLUGGED_REACH)
				near += M
		return near
	if (amp_beat_time != world.time || !amp_beat_listeners)
		amp_beat_time = world.time
		var/list/heard = listeners.Copy()
		for (var/mob/M in hearers(POSTWAR_AMP_REACH, get_turf(A)))
			if (M.hears_instruments())
				heard |= M
		amp_beat_listeners = heard
	return amp_beat_listeners

// Called by instrument_play_note() (instrument_song.dm) with a beat's listeners.
/// Returns the list of listeners who can hear an instrument I, widened for electric guitars.
/proc/instrument_amplified_listeners(obj/I, turf/source, list/listeners)
	if (!istype(I, /obj/item/shamisen/era/guitar/electric))
		return listeners
	var/obj/item/shamisen/era/guitar/electric/G = I
	return G.reach_listeners(source, listeners)

/obj/structure/postwar_appliance/guitar_amp
	name = "guitar amplifier"
	desc = "A valve amplifier and speaker cabinet for an electric guitar. Play the guitar within two tiles of it while it is on."
	icon_state = "guitar_amp"
	base_state = "guitar_amp"
	density = FALSE
	powerneeded = 2
	var/on = FALSE

/obj/structure/postwar_appliance/guitar_amp/after_load()
	. = ..()
	if (on)
		processing_objects |= src

/obj/structure/postwar_appliance/guitar_amp/attack_hand(mob/living/human/H)
	if (!can_use(H))
		return
	on = !on
	if (on)
		processing_objects |= src
	else
		processing_objects -= src
		release_power()
	amp_live()
	to_chat(H, "You switch \the [src] [on ? "on" : "off"].")

/obj/structure/postwar_appliance/guitar_amp/process()
	if (!on)
		return PROCESS_KILL
	amp_live()

/// Updates and returns whether the amp is on and powered.
/obj/structure/postwar_appliance/guitar_amp/proc/amp_live()
	. = on && appliance_power()
	if (. != running)
		running = .
		update_icon()

// ---- film projector and cinema screen -------------------------------------------

// Film name to its scenes, shown one at a time on the screen.
/// Returns the list of film programmes with the lines shown for each.
/proc/postwar_film_programmes()
	return list(
		"Newsreel" = list(
			"A brass band marches down a crowded high street under falling paper.",
			"Workers cheer as the first car rolls off a new assembly line.",
			"A bridge is opened with a ribbon, a pair of scissors and a speech.",
			"Farmers show off a record harvest beside a gleaming tractor.",
			"The announcer wishes everyone a prosperous year ahead."),
		"Western" = list(
			"A lone rider crosses a red desert as the sun goes down.",
			"In a dusty saloon, the piano stops and every head turns.",
			"Two men face each other on an empty street. Neither blinks.",
			"A stagecoach thunders through a canyon with bandits behind it.",
			"The rider leaves town at dawn. THE END."),
		"Cartoon" = list(
			"A cheerful cat whistles as it strolls past a mouse hole.",
			"The mouse rolls a bowling ball out of the hole. Bonk!",
			"The cat chases the mouse round and round the kitchen table.",
			"A cream pie flies across the room and hits the cat square in the face.",
			"The mouse takes a bow. That's all, folks!"))

/obj/structure/cinema_screen
	name = "cinema screen"
	desc = "A tall white screen on a frame. Point a film projector at it from a few tiles off."
	icon = 'icons/obj/postwar_home.dmi'
	icon_state = "cinema_screen"
	anchored = TRUE
	density = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE

/obj/structure/postwar_appliance/film_projector
	name = "film projector"
	desc = "A reel-to-reel film projector. Face it at a cinema screen up to six tiles away and show a film."
	icon_state = "film_projector"
	base_state = "film_projector"
	density = FALSE
	powerneeded = 4
	var/tmp/programme = null
	var/tmp/scene = 0
	var/tmp/scene_ticks = 0

/obj/structure/postwar_appliance/film_projector/persistence_runtime_var(key)
	return key == "programme" || key == "scene" || key == "scene_ticks" || ..()

// The screen in the projector's beam, or null. Walls and closed doors block it.
/// Returns the cinema screen in front of the projector within range, or null.
/obj/structure/postwar_appliance/film_projector/proc/find_screen()
	var/turf/T = get_turf(src)
	for (var/i = 1 to POSTWAR_SCREEN_RANGE)
		T = T ? get_step(T, dir) : null
		if (!T)
			return null
		var/obj/structure/cinema_screen/S = storey_locate(/obj/structure/cinema_screen, T, src)
		if (S)
			return S
		if (T.density)
			return null
		for (var/obj/O in storey_contents(T, src))
			if (O.density && O.opacity)
				return null
	return null

/obj/structure/postwar_appliance/film_projector/attack_hand(mob/living/human/H)
	if (!can_use(H))
		return
	if (running)
		stop_film("The film stops.")
		return
	var/list/options = list()
	for (var/title in postwar_film_programmes())
		options += title
	options += "Turn the projector"
	options += "Cancel"
	var/choice = player_input(H, "Show which film?", name, null, "anything", options, TRUE)
	if (!can_use(H) || running || !choice || choice == "Cancel")
		return
	if (choice == "Turn the projector")
		set_dir(turn(dir, -90))
		return
	if (!find_screen())
		to_chat(H, SPAN_WARNING("\The [src] is not facing a cinema screen."))
		return
	if (!start_film(choice))
		to_chat(H, SPAN_WARNING("\The [src] has no power."))

/// Starts showing the film programme title if the projector has power and a screen. Returns TRUE when started.
/obj/structure/postwar_appliance/film_projector/proc/start_film(title)
	var/list/films = postwar_film_programmes()
	if (running || !(title in films) || !find_screen() || !appliance_power())
		return FALSE
	running = TRUE
	programme = title
	scene = 0
	scene_ticks = 0
	update_icon()
	processing_objects |= src
	show_next_scene()
	return TRUE

/obj/structure/postwar_appliance/film_projector/process()
	if (!running)
		return PROCESS_KILL
	if (!appliance_power())
		stop_film("The projector loses power and the screen goes dark.")
		return PROCESS_KILL
	if (++scene_ticks >= POSTWAR_FILM_SCENE_TICKS)
		scene_ticks = 0
		show_next_scene()

/// Shows the next scene of the current film on the screen, stopping at the end or when the screen is lost.
/obj/structure/postwar_appliance/film_projector/proc/show_next_scene()
	var/obj/structure/cinema_screen/S = find_screen()
	if (!S)
		stop_film("The picture slides off the screen.")
		return
	var/list/films = postwar_film_programmes()
	var/list/scenes = films[programme]
	scene++
	if (!scenes || scene > scenes.len)
		stop_film()
		S.visible_message(SPAN_NOTICE("The film flickers to an end."))
		return
	S.visible_message("<i>On the screen: [scenes[scene]]</i>")

/// Stops the film, powers the projector down and optionally shows message.
/obj/structure/postwar_appliance/film_projector/proc/stop_film(message)
	running = FALSE
	programme = null
	scene = 0
	scene_ticks = 0
	processing_objects -= src
	release_power()
	update_icon()
	if (message)
		visible_message(SPAN_NOTICE(message))

#undef POSTWAR_AC_RANGE
#undef POSTWAR_AC_TARGET
#undef POSTWAR_AC_MAX_DROP
#undef POSTWAR_DISH_CAPACITY
#undef POSTWAR_DISH_CYCLE
#undef POSTWAR_MICROWAVE_CYCLE
#undef POSTWAR_MUSIC_REACH
#undef POSTWAR_MUSIC_CHANNEL
#undef POSTWAR_MUSIC_VOLUME
#undef POSTWAR_JUKEBOX_RECORDS
#undef POSTWAR_AMP_CORD
#undef POSTWAR_AMP_REACH
#undef POSTWAR_UNPLUGGED_REACH
#undef POSTWAR_SCREEN_RANGE
#undef POSTWAR_FILM_SCENE_TICKS
