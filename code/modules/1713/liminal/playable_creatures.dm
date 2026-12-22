// People who die in a Scattered round of the Backrooms can come back as one of
// its creatures. A creature a player holds keeps the rules of the one the
// server runs: the same pace, the same time between strikes, and the same
// senses. Whoever it could not notice is hidden from its player. If the player
// disconnects, the server runs it again.

#define CREATURE_SIGHT_GAP 5 // half a second between looks round
#define CREATURE_MOST_PINGS 8

/mob/living/simple_animal/hostile/var/tmp/sense_run = 0 // counts the players it has had, so that only the latest is served

/// Returns TRUE while a connected player controls this animal.
/mob/living/simple_animal/hostile/proc/player_held()
	return !!client

/// Returns TRUE when a creature of the Backrooms can tell that H is there.
/mob/living/simple_animal/hostile/proc/can_tell(mob/living/human/H)
	return get_dist(src, H) <= 1

/// Returns what its player is told about playing it.
/mob/living/simple_animal/hostile/proc/player_brief()
	return "Stop the others from getting out."

/// Clears whatever the server had it doing and starts hiding what it cannot notice from its player.
/mob/living/simple_animal/hostile/proc/player_took_over()
	npc_set_combat_target(null)
	stance = HOSTILE_STANCE_IDLE
	npc_subtile_stop_continuous_walk()
	creature_senses(list(), ++sense_run)

/// Every half second, hides the people it cannot notice from its player and shows the ones it can. known: the images already shown. run: the sense_run this belongs to.
/mob/living/simple_animal/hostile/proc/creature_senses(list/known, run)
	if (QDELETED(src) || stat == DEAD || run != sense_run || !player_held())
		for (var/image/I in known)
			client?.images -= I
		return
	known = creature_veils(known)
	addtimer(CALLBACK(src, PROC_REF(creature_senses), known, run), CREATURE_SIGHT_GAP)

/// Returns the images that hide the people it cannot notice, keeping those in known that still hold.
/mob/living/simple_animal/hostile/proc/creature_veils(list/known)
	. = list()
	var/list/veiled = list()
	for (var/image/I in known)
		var/mob/living/human/H = I.loc
		if (QDELETED(H) || H.z != z || can_tell(H))
			client?.images -= I
			I.loc = null
			continue
		veiled += H
		. += I
	for (var/mob/living/human/H in human_mob_list)
		if (H.z != z || !isturf(H.loc) || (H in veiled) || can_tell(H))
			continue
		var/image/I = loft_sight_blank(H)
		client?.images += I
		. += I

/// A click of its player on somebody beside it: one strike, at the pace the server's creatures keep. Returns TRUE if it struck.
/mob/living/simple_animal/hostile/proc/player_strike(mob/living/human/H)
	if (!istype(H) || H.stat == DEAD || stat != CONSCIOUS || world.time < next_melee_attack)
		return FALSE
	if (!Adjacent(H) || storey_out_of_reach(src, H))
		return FALSE
	next_melee_attack = world.time + melee_attack_cooldown()
	npc_set_combat_target(H)
	AttackingTarget()
	npc_set_combat_target(null)
	return TRUE

/// Returns the delay between its player's steps: the pace of the server's creatures, less what every step costs anyway.
/mob/living/simple_animal/hostile/proc/player_step_delay()
	return max(0, move_to_delay - ((1 / world.tick_lag) * 1.3 - 1.3))

// ---- the listener ----
// Its rooms are evenly lit: it feels its way, and a flashlight tells it nothing.
/mob/living/simple_animal/hostile/echofiend/listener
	see_invisible = INVISIBILITY_LEVEL_TWO
	var/tmp/pings = 0

/mob/living/simple_animal/hostile/echofiend/listener/player_brief()
	return "You are blind to people until they are right beside you, but a ring shows where each sound came from. Click somebody beside you to strike. Stop the others from getting out."

/mob/living/simple_animal/hostile/echofiend/listener/Login()
	..()
	set_investigate_turf(null)
	player_took_over()

/mob/living/simple_animal/hostile/echofiend/listener/hear_sound(turf/T)
	if (!player_held())
		return ..()
	if (stat == CONSCIOUS && T && T != get_turf(src))
		show_sound(T)

/// Shows its player a fading ring where a sound came from, at the edge of the screen when that is farther off.
/mob/living/simple_animal/hostile/echofiend/listener/proc/show_sound(turf/T)
	if (pings >= CREATURE_MOST_PINGS)
		return FALSE
	pings++
	addtimer(CALLBACK(src, PROC_REF(sound_faded)), 12)
	if (!client)
		return TRUE
	// On itself, not on the tile: walls would hide a ring on a tile behind them.
	var/image/I = image('icons/mob/screen/effects.dmi', src, "map_circle")
	I.plane = client.map_mark_plane()
	I.appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM
	I.mouse_opacity = 0
	I.pixel_x = clamp(T.x - x, -7, 7) * world.icon_size - pixel_x
	I.pixel_y = clamp(T.y - y, -7, 7) * world.icon_size - pixel_y
	flick_overlay(I, list(client), 12)
	animate(I, alpha = 0, time = 12)
	return TRUE

/mob/living/simple_animal/hostile/echofiend/listener/proc/sound_faded()
	pings--

/mob/living/simple_animal/hostile/echofiend/listener/UnarmedAttack(atom/A, proximity)
	player_strike(A)

/mob/living/simple_animal/hostile/echofiend/listener/movement_delay()
	return 0

/mob/living/simple_animal/hostile/echofiend/listener/get_run_delay()
	return player_step_delay()

/mob/living/simple_animal/hostile/echofiend/listener/start_pulling(atom/movable/AM)
	return

/mob/living/simple_animal/hostile/echofiend/listener/say(message, datum/language/language = null)
	to_chat(src, SPAN_WARNING("You have no voice."))

/mob/living/simple_animal/hostile/echofiend/listener/me_verb()
	set hidden = TRUE
	to_chat(src, SPAN_WARNING("You have no voice."))

// ---- the attendant and the guest ----
/mob/living/simple_animal/hostile/prowler/can_tell(mob/living/human/H)
	return ..() || notices(H)

/mob/living/simple_animal/hostile/prowler/attendant/player_brief()
	return "You see people only where there is light, or right beside you. Your lamps come on when you spot one. Click somebody beside you to strike. Stop the others from getting out."

/mob/living/simple_animal/hostile/prowler/guest/player_brief()
	return "You cannot move or strike while anyone is looking at you. Click somebody beside you to strike. Stop the others from getting out."

/mob/living/simple_animal/hostile/prowler/Login()
	..()
	set_heading(null)
	player_took_over()

/mob/living/simple_animal/hostile/prowler/UnarmedAttack(atom/A, proximity)
	player_strike(A)

/mob/living/simple_animal/hostile/prowler/movement_delay()
	return 0

/mob/living/simple_animal/hostile/prowler/get_run_delay()
	return player_step_delay()

/mob/living/simple_animal/hostile/prowler/start_pulling(atom/movable/AM)
	return

/mob/living/simple_animal/hostile/prowler/say(message, datum/language/language = null)
	to_chat(src, SPAN_WARNING("You have no voice."))

/mob/living/simple_animal/hostile/prowler/me_verb()
	set hidden = TRUE
	to_chat(src, SPAN_WARNING("You have no voice."))

// A click turns the clicker towards what was clicked, which the guest cannot do while it is watched.
/mob/living/simple_animal/hostile/prowler/guest/ClickOn(atom/A, params)
	if (stat == CONSCIOUS && watched() && !params2list(params)["shift"])
		if (world.time > next_click)
			next_click = world.time + 10
			to_chat(src, SPAN_WARNING("Somebody is looking at you."))
		return
	return ..()

// ---- coming back ----
/// Notes who has died in a Scattered round and offers each ghost of theirs a creature that nobody plays.
/obj/map_metadata/liminal_facility/proc/offer_creatures()
	if (!liminal.scattered || liminal.terminal())
		return
	for (var/mob/living/human/H in liminal.participants)
		if (H.stat != DEAD)
			liminal.fallen -= H.ckey
		else if (H.lastKnownCkey)
			liminal.fallen |= ckey(H.lastKnownCkey)
	if (!liminal.fallen.len)
		return
	for (var/mob/observer/ghost/G in player_list)
		if (!G.client || !(G.ckey in liminal.fallen) || (G.ckey in liminal.offered))
			continue
		var/mob/living/simple_animal/hostile/L = free_creature()
		if (!L)
			return
		liminal.offered += G.ckey
		to_chat(G, "<font size=3><span class='notice'>You can come back as the [L.name] and hunt the others. <a href='?src=\ref[G];liminal_creature=1'>Come back</a></span></font>")

/// Returns the living creature without a player that is farthest from everyone alive, or null.
/obj/map_metadata/liminal_facility/proc/free_creature()
	var/farthest = -1
	for (var/mob/living/simple_animal/hostile/L in mob_list)
		if (!istype(L, threat_type) || L.stat == DEAD || L.ckey || L.z != z)
			continue
		var/nearest = 1000
		for (var/mob/living/human/H in human_mob_list)
			if (H.stat != DEAD && H.z == z)
				nearest = min(nearest, get_dist(L, H))
		if (nearest > farthest)
			farthest = nearest
			. = L

/// Puts the player of ghost G, who died in this round, into a creature. Returns the creature, or null.
/obj/map_metadata/liminal_facility/proc/become_creature(mob/observer/ghost/G)
	if (!istype(G) || liminal.terminal() || !(G.ckey in liminal.fallen))
		return null
	liminal.offered -= G.ckey
	var/mob/living/simple_animal/hostile/L = free_creature()
	if (!L)
		to_chat(G, SPAN_WARNING("Every creature has a player now. You will be asked again when one is free."))
		return null
	log_game("[key_name(G)] came back as [L] at [L.x],[L.y],[L.z]")
	L.ckey = G.ckey
	qdel(G)
	to_chat(L, "<font size=3><span class='notice'><b>You are the [L.name].</b> [L.player_brief()]</span></font>")
	return L

/// Handles a click on the link offer_creatures() sent. Returns TRUE if that is what was clicked.
/mob/observer/ghost/proc/liminal_creature_topic(list/href_list)
	if (!href_list["liminal_creature"])
		return FALSE
	var/obj/map_metadata/liminal_facility/M = map
	if (usr == src && istype(M))
		M.become_creature(src)
	return TRUE

#undef CREATURE_SIGHT_GAP
#undef CREATURE_MOST_PINGS
