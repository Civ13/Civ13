// Every spell a wizard can learn (Station Crew). The base is in
// wizard_casting.dm, what they put into the world in wizard_effects.dm.
// All of them act on the caster's own storey only.

#define WIZARD_HAND_TIME (20 SECONDS) // how long a thrown spell waits in the hand
#define STARS_MOST 6
#define STARS_REACH 7
#define REPULSE_REACH 4
#define BLINK_LEAST 3
#define BLINK_MOST 6
#define JAUNT_TIME (5 SECONDS)
#define KNOCK_REACH 3
#define DISABLE_REACH 5
#define DISABLE_TIME (45 SECONDS)
#define FORCE_TIME (20 SECONDS)
#define GIANT_TIME (20 SECONDS)
#define GIANT_STRENGTH 220
#define GIANT_GLOW "wizard_giant"

// ---------------------------------------------------------------- harm

// A spell thrown by hand. Pressing its button lights it in a free hand, or puts it out again; it is spent when thrown.
/datum/wizard_spell/aimed
	chapter = WIZARD_CHAPTER_ATTACK
	var/obj/item/wizard_fire/held = null // carried: the wizard holds it, and it clears this when it goes

/datum/wizard_spell/aimed/Destroy()
	if (held)
		QDEL_NULL(held)
	return ..()

/datum/wizard_spell/aimed/cast(mob/living/human/H)
	if (held && !QDELETED(held))
		to_chat(H, SPAN_NOTICE("You close your hand and the fire goes out."))
		qdel(held)
		held = null
		return FALSE
	var/why = refusal(H)
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return FALSE
	held = new(H, src)
	if (!H.put_in_active_hand(held) && !H.put_in_inactive_hand(held))
		to_chat(H, SPAN_WARNING("You need a free hand."))
		QDEL_NULL(held)
		return FALSE
	QDEL_IN(held, WIZARD_HAND_TIME)
	to_chat(H, SPAN_NOTICE("A ball of fire lights in your hand. Click where to throw it."))
	return TRUE

/// Throws the spell from H's hand to turf T. Returns TRUE when it flew.
/datum/wizard_spell/aimed/proc/throw_at_target(mob/living/human/H, turf/T)
	var/why = refusal(H)
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return FALSE
	if (!istype(T) || T.z != H.z || T == get_turf(H))
		return FALSE
	spend(H)
	if (held)
		qdel(held)
		held = null
	fly(H, T)
	return TRUE

/// Sends the spell on its way.
/datum/wizard_spell/aimed/proc/fly(mob/living/human/H, turf/T)
	return

/datum/wizard_spell/aimed/fireball
	id = "fireball"
	name = "Fireball"
	desc = "Lights a ball of fire in your hand. Throw it with a click: it flies straight, bursts on the first thing in its way and burns everyone in and beside that spot. It does not break walls or windows."
	icon_state = "fireball"
	cost = 2
	rest = 8 SECONDS
	words = "IGNIS VOLA!"
	sound = 'sound/weapons/flamethrower.ogg'

/datum/wizard_spell/aimed/fireball/fly(mob/living/human/H, turf/T)
	var/obj/effect/wizard_magic/fireball/F = new(get_turf(H), storey_of(H))
	F.fly(T, key_name(H))

/datum/wizard_spell/magic_missile
	id = "magic_missile"
	name = "Magic Missile"
	desc = "Sends a bright star after each person you can see, up to six. A star follows its target round corners, knocks them down and singes them. A shut door stops it."
	chapter = WIZARD_CHAPTER_ATTACK
	icon_state = "stars"
	cost = 2
	rest = 20 SECONDS
	words = "STELLAE, VENATE!"
	sound = 'sound/effects/sparks4.ogg'

/// The people the stars would go after.
/datum/wizard_spell/magic_missile/proc/targets(mob/living/human/H)
	. = list()
	var/turf/here = get_turf(H)
	var/storey = storey_of(H)
	for (var/turf/T in trange(STARS_REACH, here))
		for (var/mob/living/M in station_living_on(T, storey))
			if (M != H && !istype(M, /mob/living/simple_animal) && station_line_open(here, T, storey))
				. += M
	while (length(.) > STARS_MOST)
		. -= pick(.)

/datum/wizard_spell/magic_missile/prepare(mob/living/human/H)
	if (length(targets(H)))
		return TRUE
	to_chat(H, SPAN_WARNING("There is nobody in sight for the stars to follow."))
	return FALSE

/datum/wizard_spell/magic_missile/effect(mob/living/human/H)
	for (var/mob/living/M in targets(H))
		var/obj/effect/wizard_magic/star/S = new(get_turf(H), storey_of(H))
		S.seek(M, key_name(H))

/datum/wizard_spell/repulse
	id = "repulse"
	name = "Repulse"
	desc = "Throws everyone within four steps away from you and knocks them down. Walls and shut doors shelter whoever is behind them."
	chapter = WIZARD_CHAPTER_ATTACK
	icon_state = "repulse"
	cost = 2
	rest = 40 SECONDS
	words = "RETRO OMNES!"
	sound = 'sound/effects/thunder_near.ogg'

/datum/wizard_spell/repulse/effect(mob/living/human/H)
	var/turf/here = get_turf(H)
	var/storey = storey_of(H)
	var/list/cells = station_cells_reached(here, storey, REPULSE_REACH)
	var/obj/effect/wizard_magic/ring = wizard_flash(here, storey, "ring")
	animate(ring, transform = matrix() * (REPULSE_REACH * 2 + 1), time = 7)
	// Everyone first, then the throws: someone thrown lands on another of these cells.
	var/list/thrown = list()
	for (var/turf/T in cells)
		for (var/mob/living/M in station_living_on(T, storey))
			if (M != H)
				thrown[M] = T
	for (var/mob/living/M in thrown)
		var/turf/T = thrown[M]
		M.Weaken(3)
		to_chat(M, SPAN_DANGER("A blast of force throws you back!"))
		log_attack("[key_name(M)] was thrown back by [key_name(H)]'s repulse.")
		station_shove(M, get_dir(here, T) || pick(cardinal), REPULSE_REACH + 1 - cells[T])

// ---------------------------------------------------------------- passage

/datum/wizard_spell/blink
	id = "blink"
	name = "Blink"
	desc = "Puts you down on a random spot three to six steps away on the same deck, through walls if need be, but never out of the hull or into bad air."
	chapter = WIZARD_CHAPTER_TRAVEL
	icon_state = "blink"
	cost = 2
	rest = 3 SECONDS
	words = "SALIO!"
	var/tmp/turf/landing = null

/datum/wizard_spell/blink/persistence_runtime_var(key)
	return key == "landing" || ..()

/datum/wizard_spell/blink/prepare(mob/living/human/H)
	landing = null
	var/turf/here = get_turf(H)
	var/list/spots = trange(BLINK_MOST, here) - trange(BLINK_LEAST - 1, here)
	while (spots.len)
		var/turf/T = pick(spots)
		spots -= T
		if (station_cell_safe(T, storey_of(H), H))
			landing = T
			return TRUE
	to_chat(H, SPAN_WARNING("There is nowhere near to land."))
	return FALSE

/datum/wizard_spell/blink/effect(mob/living/human/H)
	wizard_travel(H, landing, storey_of(H))
	landing = null

/datum/wizard_spell/teleport
	id = "teleport"
	name = "Teleport"
	desc = "Takes you to a department of your choice, to a random room there with air in it. You say its name aloud."
	chapter = WIZARD_CHAPTER_TRAVEL
	icon_state = "teleport"
	cost = 2
	rest = 60 SECONDS
	words = "PORTA APERTA!"
	var/tmp/list/landing = null

/datum/wizard_spell/teleport/persistence_runtime_var(key)
	return key == "landing" || ..()

/datum/wizard_spell/teleport/prepare(mob/living/human/H)
	var/place = player_input(H, "Where to?", name, null, "anything", station_wizard_places(), TRUE)
	if (!place)
		return FALSE
	return find_way(H, place)

/// Finds a landing in place for H. Returns TRUE when there is one.
/datum/wizard_spell/teleport/proc/find_way(mob/living/human/H, place)
	landing = station_wizard_landing(place, H)
	if (!landing)
		to_chat(H, SPAN_WARNING("No room there has air and space for you."))
		return FALSE
	words = "PORTA APERTA: [uppertext(place)]!"
	return TRUE

/datum/wizard_spell/teleport/effect(mob/living/human/H)
	wizard_travel(H, landing[1], landing[2])
	landing = null

/datum/wizard_spell/jaunt
	id = "jaunt"
	name = "Ethereal Jaunt"
	desc = "For five seconds you have no body. Nothing can touch you, and you pass through walls and doors on your own deck. You come back at the nearest spot with air."
	chapter = WIZARD_CHAPTER_TRAVEL
	icon_state = "jaunt"
	cost = 2
	rest = 30 SECONDS
	words = "UMBRA FIO!"
	sound = 'sound/effects/ghost.ogg'

/datum/wizard_spell/jaunt/effect(mob/living/human/H)
	var/turf/here = get_turf(H)
	wizard_flash(here, storey_of(H), "puff")
	if (H.buckled)
		H.buckled.unbuckle_mob()
	H.stop_pulling()
	for (var/obj/item/weapon/grab/G in H.grabbed_by)
		qdel(G)
	var/obj/structure/wizard_jaunt/J = new(here)
	J.take(H, JAUNT_TIME)

/// Moves H to turf T on storey with a puff at both ends.
/proc/wizard_travel(mob/living/human/H, turf/T, storey)
	if (!istype(T))
		return FALSE
	wizard_flash(get_turf(H), storey_of(H), "puff")
	playsound(get_turf(H), 'sound/effects/bamf.ogg', 50, TRUE)
	. = station_put(H, T, storey)
	wizard_flash(T, storey, "puff")
	playsound(T, 'sound/effects/bamf.ogg', 50, TRUE)

// ---------------------------------------------------------------- craft

/datum/wizard_spell/knock
	id = "knock"
	name = "Knock"
	desc = "Opens every door and locker within three steps, locked or not. An airlock cycles as it should, and doors that hold back a vacuum stay shut. You need no robe for it."
	icon_state = "knock"
	cost = 1
	rest = 10 SECONDS
	words = "SERA, CEDE!"
	sound = 'sound/effects/door_lock_unlock.ogg'
	needs_robe = FALSE

/datum/wizard_spell/knock/effect(mob/living/human/H)
	knock_open(get_turf(H), storey_of(H))

/// Opens the doors and lockers round turf T on storey. Returns how many answered.
/datum/wizard_spell/knock/proc/knock_open(turf/T, storey)
	. = 0
	for (var/turf/N in trange(KNOCK_REACH, T))
		for (var/obj/structure/S in N) // any storey: the storey is checked below
			if (storey_of(S) != storey)
				continue
			if (istype(S, /obj/structure/simple_door))
				var/obj/structure/simple_door/D = S
				if (D.wizard_knocked())
					.++
			else if (istype(S, /obj/structure/closet))
				var/obj/structure/closet/C = S
				if (C.opened)
					continue
				C.locked = FALSE
				if (C.open())
					.++

/// Opens this door for a Knock spell, past its lock and card reader. An airlock door cycles instead; a shuttle hatch and a door holding back a vacuum stay shut. Returns TRUE when it answered.
/obj/structure/simple_door/proc/wizard_knocked()
	if (state || isSwitchingStates || escape_dock)
		return FALSE
	if (airlock_id && airlock_panel(airlock_id))
		var/obj/structure/airlock_panel/P = airlock_panel(airlock_id)
		return isnull(P.cycle_to(airlock_side)) // airlocks.dm
	var/turf/T = get_turf(src)
	for (var/d in cardinal)
		var/turf/N = get_step(T, d)
		if (!N || compartment_tile_closed(N, storey_fitting))
			if (N && compartment_cell_vacuum(N, storey_fitting))
				return FALSE
			continue
		var/datum/compartment/R = compartment_at(N, storey_fitting)
		if (R?.breaches)
			return FALSE
	locked = FALSE
	Open()
	return TRUE

/datum/wizard_spell/disable
	id = "disable"
	name = "Disable Technology"
	desc = "Lights, consoles, computers and machines within five steps go dark for 45 seconds, and radios and stun batons there switch off, even in people's hands. Guns still fire."
	icon_state = "disable"
	cost = 1
	rest = 40 SECONDS
	words = "MACHINAE, DORMITE!"
	sound = 'sound/weapons/Egloves.ogg'

/datum/wizard_spell/disable/effect(mob/living/human/H)
	station_tech_disable(get_turf(H), storey_of(H), DISABLE_REACH, DISABLE_TIME)

/datum/wizard_spell/smoke
	id = "smoke"
	name = "Smoke"
	desc = "Thick smoke pours out round you and hides everything in it for some seconds. You need no robe for it."
	icon_state = "smoke"
	cost = 1
	rest = 15 SECONDS
	words = "FUMUS, SURGE!"
	sound = 'sound/effects/smoke.ogg'
	needs_robe = FALSE

/datum/wizard_spell/smoke/effect(mob/living/human/H)
	var/datum/effect/effect/system/smoke_spread/S = new
	S.set_up(8, FALSE, get_turf(H))
	S.attach(H) // the cloud fills the storey its holder is on
	S.start()
	QDEL_IN(S, 20 SECONDS)

/datum/wizard_spell/forcewall
	id = "forcewall"
	name = "Forcewall"
	desc = "Raises a wall of force three tiles wide in front of you for twenty seconds. Nobody passes it, you included. Air still gets past it."
	icon_state = "forcewall"
	cost = 1
	rest = 10 SECONDS
	words = "MURUS ESTO!"
	sound = 'sound/effects/shieldbash.ogg'

/// The cells the wall would stand on: the one H faces and one on each side of it, where someone could stand indoors.
/datum/wizard_spell/forcewall/proc/cells(mob/living/human/H)
	. = list()
	var/way = H.dir & (NORTH|SOUTH) || H.dir
	var/turf/front = get_step(H, way)
	for (var/turf/T in list(front, get_step(front, turn(way, 90)), get_step(front, turn(way, -90))))
		if (station_cell_free(T, storey_of(H)))
			. += T

/datum/wizard_spell/forcewall/prepare(mob/living/human/H)
	if (length(cells(H)))
		return TRUE
	to_chat(H, SPAN_WARNING("There is no room for a wall in front of you."))
	return FALSE

/datum/wizard_spell/forcewall/effect(mob/living/human/H)
	var/storey = storey_of(H)
	for (var/turf/T in cells(H))
		var/obj/structure/wizard_force/W = new(T)
		if (storey)
			W.storey_fitting_put(storey)
		QDEL_IN(W, FORCE_TIME)

/datum/wizard_spell/giant
	id = "giant"
	name = "Giant's Strength"
	desc = "For twenty seconds you hit twice as hard with your fists, and nothing can stun you or knock you down. Handcuffs still hold you."
	icon_state = "giant"
	cost = 2
	rest = 60 SECONDS
	words = "ROBUR GIGANTIS!"
	sound = 'sound/effects/thud.ogg'
	// What to give back when it wears off: the body, its strength and its status flags.
	var/tmp/datum/weakref/body = null
	var/tmp/list/old_strength = null
	var/tmp/old_flags = 0

/datum/wizard_spell/giant/persistence_runtime_var(key)
	return (key in list("body", "old_strength", "old_flags")) || ..()

/datum/wizard_spell/giant/Destroy()
	wane()
	return ..()

/datum/wizard_spell/giant/effect(mob/living/human/H)
	wane()
	body = WEAKREF(H)
	old_flags = H.status_flags & (CANSTUN|CANWEAKEN)
	H.status_flags &= ~(CANSTUN|CANWEAKEN)
	var/list/strength = H.stats["strength"]
	if (strength)
		old_strength = strength.Copy()
		H.stats["strength"] = list(max(GIANT_STRENGTH, strength[1]), max(GIANT_STRENGTH, strength[2]))
	H.filters += filter(name = GIANT_GLOW, type = "outline", size = 1, color = "#ff8a3c")
	H.visible_message(SPAN_DANGER("[H] swells with strength!"), SPAN_NOTICE("You feel as strong as a giant."))
	addtimer(CALLBACK(src, PROC_REF(wane)), GIANT_TIME, TIMER_UNIQUE|TIMER_OVERRIDE)

/// Gives the caster their own strength back.
/datum/wizard_spell/giant/proc/wane()
	var/mob/living/human/H = body?.resolve()
	body = null
	if (H)
		H.status_flags |= old_flags
		if (old_strength)
			H.stats["strength"] = old_strength
		var/glow = H.filters[GIANT_GLOW]
		if (glow)
			H.filters -= glow
		to_chat(H, SPAN_NOTICE("The giant's strength leaves you."))
	old_strength = null

/datum/wizard_spell/recall
	id = "recall"
	name = "Recall"
	desc = "Cast it on something in your hand to mark it. Cast again with an empty hand and the marked thing comes back to you from anywhere aboard, even out of someone's bag. You need no robe for it."
	icon_state = "recall"
	cost = 1
	rest = 10 SECONDS
	words = "REDI AD ME!"
	needs_robe = FALSE
	var/tmp/datum/weakref/marked = null

/datum/wizard_spell/recall/persistence_runtime_var(key)
	return key == "marked" || ..()

/datum/wizard_spell/recall/prepare(mob/living/human/H)
	var/obj/item/hand = H.get_active_hand()
	var/obj/item/I = marked?.resolve()
	if (hand && hand != I)
		if (istype(hand, /obj/item/wizard_fire) || istype(hand, /obj/item/weapon/grab) || hand.abstract)
			to_chat(H, SPAN_WARNING("That cannot be marked."))
			return FALSE
		marked = WEAKREF(hand)
		to_chat(H, SPAN_NOTICE("You mark \the [hand]. Cast Recall with an empty hand to bring it back."))
		return FALSE // marking costs nothing
	if (!I || !get_turf(I))
		to_chat(H, SPAN_WARNING("Hold something and cast Recall to mark it first."))
		return FALSE
	if (hand)
		to_chat(H, SPAN_NOTICE("You are holding it."))
		return FALSE
	if (!can_take(I))
		to_chat(H, SPAN_WARNING("\The [I] is held fast in \the [I.loc]."))
		return FALSE
	return TRUE

/// TRUE when I lies free, or is held by something take_out() can take it from.
/datum/wizard_spell/recall/proc/can_take(obj/item/I)
	var/atom/holder = I.loc
	if (isturf(holder) || ismob(holder) || istype(holder, /obj/item/weapon/storage) || istype(holder, /obj/structure/closet) || istype(holder, /obj/structure/safe))
		return TRUE
	var/obj/item/weapon/gun/projectile/G = holder
	return istype(G) && G.ammo_magazine == I

/// Takes I from whatever holds it, which then no longer counts it as its own.
/datum/wizard_spell/recall/proc/take_out(obj/item/I, mob/living/human/H)
	var/atom/holder = I.loc
	if (ismob(holder))
		var/mob/M = holder
		M.drop_from_inventory(I)
		to_chat(M, SPAN_WARNING("\The [I] vanishes from your hands!"))
	else if (istype(holder, /obj/item/weapon/storage))
		var/obj/item/weapon/storage/bag = holder
		bag.remove_from_storage(I, get_turf(H))
	else if (istype(holder, /obj/structure/safe))
		var/obj/structure/safe/S = holder
		S.space -= I.w_class
	else if (istype(holder, /obj/item/weapon/gun/projectile))
		var/obj/item/weapon/gun/projectile/G = holder
		if (G.ammo_magazine == I)
			G.ammo_magazine = null
			G.update_icon()

/datum/wizard_spell/recall/effect(mob/living/human/H)
	var/obj/item/I = marked?.resolve()
	if (!I)
		return
	wizard_flash(get_turf(I), storey_of(I), "sparkle")
	take_out(I, H)
	I.loft_item_lift()
	I.forceMove(H)
	if (!H.put_in_hands(I))
		I.forceMove(get_turf(H))
		I.loft_item_settle(H)
	wizard_flash(get_turf(H), storey_of(H), "sparkle")

// ---------------------------------------------------------------- machines gone dark

// "\ref" of each device a Disable Technology spell put out = when it works again. Null while there is none.
var/global/list/station_tech_dark = null

/// TRUE while a Disable Technology spell keeps device S dark. Read by smart_power_cut() (smart_home.dm) and lamps (modern_items.dm).
/proc/station_tech_out(obj/S)
	return station_tech_dark && station_tech_dark["\ref[S]"] > world.time

/// Darkens what runs on power within reach of turf T on storey for time, and switches off radios and stun batons there. Returns how many things went out.
/proc/station_tech_disable(turf/T, storey, reach, time)
	. = 0
	var/list/radios = list()
	LAZYINITLIST(station_tech_dark)
	for (var/turf/N in trange(reach, T))
		for (var/atom/movable/A in N) // any storey: the storey is checked below
			if (storey_of(A) != storey)
				continue
			if (istype(A, /obj/structure))
				var/obj/structure/S = A
				if (S.powerneeded <= 0 && !istype(S, /obj/structure/lamp))
					continue
				station_tech_dark["\ref[S]"] = world.time + time
				S.station_tech_changed()
				.++
				if (prob(30))
					wizard_flash(N, storey, "sparkle")
			else if (isitem(A) || isliving(A))
				. += station_tech_switch_off(A, radios, time)
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(station_tech_restore), radios), time + 1)

/// Shows at once that this device lost or got its power. Most look at their power by themselves.
/obj/structure/proc/station_tech_changed()
	return

/obj/structure/station_console/station_tech_changed()
	has_power()

/obj/structure/modular_computer/station_tech_changed()
	update_icon()

/// Switches off the radios and stun batons in A, down to things in bags. Radios that were on go in radios. Returns how many.
/proc/station_tech_switch_off(atom/movable/A, list/radios, time, depth = 4)
	. = 0
	if (istype(A, /obj/item/weapon/radio))
		var/obj/item/weapon/radio/R = A
		if (R.receiver_on || R.transmitter_on)
			radios += list(list(WEAKREF(R), R.receiver_on, R.transmitter_on))
			R.receiver_on = FALSE
			R.transmitter_on = FALSE
			.++
		else if (!station_tech_out(R)) // its owner has it switched off
			return
		station_tech_dark["\ref[R]"] = world.time + time
	else if (istype(A, /obj/item/weapon/melee/stunbaton))
		var/obj/item/weapon/melee/stunbaton/B = A
		if (B.on)
			B.on = FALSE
			.++
	if (depth > 0)
		for (var/atom/movable/inside in A.contents)
			. += station_tech_switch_off(inside, radios, time, depth - 1)

/// Turns the radios back on as they were and forgets devices that work again. A radio that a later spell still holds waits for that one.
/proc/station_tech_restore(list/radios)
	var/list/held = list()
	var/wait = 0
	for (var/list/entry in radios)
		var/datum/weakref/W = entry[1]
		var/obj/item/weapon/radio/R = W.resolve()
		if (!R)
			continue
		if (station_tech_out(R))
			held += list(entry)
			wait = max(wait, station_tech_dark["\ref[R]"] - world.time + 1)
			continue
		R.receiver_on = entry[2]
		R.transmitter_on = entry[3]
	if (held.len)
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(station_tech_restore), held), wait)
	for (var/key in station_tech_dark)
		if (station_tech_dark[key] > world.time)
			continue
		station_tech_dark -= key
		var/obj/structure/S = locate(key)
		if (istype(S))
			S.station_tech_changed()
	if (!length(station_tech_dark))
		station_tech_dark = null

#undef WIZARD_HAND_TIME
#undef STARS_MOST
#undef STARS_REACH
#undef REPULSE_REACH
#undef BLINK_LEAST
#undef BLINK_MOST
#undef JAUNT_TIME
#undef KNOCK_REACH
#undef DISABLE_REACH
#undef DISABLE_TIME
#undef FORCE_TIME
#undef GIANT_TIME
#undef GIANT_STRENGTH
#undef GIANT_GLOW
