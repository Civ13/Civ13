// ============================================================
// Air defence and air-launched weapons (1900s gaps, Val 2026-12-01)
// ------------------------------------------------------------
// After the 1943 flak gun (aa_gun.dm) the Cold War brought missiles. All of
// this is Missiles research (1969) except the ejection seat (Aviation &
// Rocketry, 1943).
//
// - Anti-aircraft missile: one round, made in a factory. It is fired from a
//   shoulder launcher, from a missile launcher emplacement, or hung under a
//   wing (or a helicopter's cabin side) as an air-to-air missile.
// - Shoulder launcher: lock on for two seconds to an aircraft in the air
//   within SAM_SHOULDER_RANGE tiles (its ground point), then fire. It reaches
//   cruise height, though less surely.
// - Missile launcher emplacement: two rails, aimed from a powered radar
//   station within SAM_SITE_RADAR_RANGE tiles; reaches SAM_SITE_RANGE tiles.
// - Rocket pod: hung under a hardpoint; in low flight the pilot fires a pair
//   of unguided rockets at the ground ahead. Refilled with nitroglycerin.
// - Flare dispenser: fitted to any section. "Release flares" spoils every
//   missile that reaches her in the next few seconds; missiles warn the
//   crew first (SAM_FLIGHT_TIME), so a quick pilot can answer.
// - Ejection seat: fitted to the cockpit. Bailing out from her is instant
//   and comes down under the seat's own parachute; the seat is spent.
//
// Missile hits use warhead_hit() (aircraft_damage.dm); stores hang on
// hardpoints (aircraft_arming.dm). Nothing here is saved beyond the items'
// own vars, and nothing sleeps except the lock-on do_after.
// ============================================================

#define SAM_SHOULDER_RANGE 14
#define SAM_SITE_RANGE 40
#define SAM_SITE_RADAR_RANGE 10
#define SAM_AIR_RANGE 20
#define SAM_SHOULDER_CHANCE 65
#define SAM_SHOULDER_CRUISE_PENALTY 20
#define SAM_SITE_CHANCE 80
#define SAM_AIR_CHANCE 70
#define SAM_FLARE_DIVISOR 4
#define SAM_WARHEAD_DAMAGE 100
#define SAM_ENGINE_CHANCE 50
#define SAM_LOCK_TIME (2 SECONDS)
#define SAM_FLIGHT_TIME (2 SECONDS)
#define SAM_SITE_RAILS 2
#define ROCKET_POD_ROUNDS 8
#define ROCKET_POD_REFILL 2 // units of nitroglycerin per rocket
#define ROCKET_POD_RANGE 7
#define FLARE_CHARGES 8
#define FLARE_COVER (6 SECONDS)

/obj/structure/vehicleparts/axis/aircraft
	// Flares in the air around her until this world.time.
	var/tmp/flares_until = 0

// ---- Targets ----

// The tile on level z straight below A, or null when she flies over other ground.
/// Returns the ground turf below aircraft A on level z, or null.
/proc/aircraft_ground_point(obj/structure/vehicleparts/axis/aircraft/A, z)
	if (!A || !z)
		return null
	var/turf/C = A.footprint_centre()
	if (!C)
		return null
	var/level = C.z
	for (var/i in 1 to 4)
		if (level == z)
			return locate(C.x, C.y, z)
		level = multiz_level_below(level)
		if (!level)
			return null
	return null

// Aircraft in the air whose ground point lies within range of from, by
// distance. Skips the one named in except.
/// Returns the airborne aircraft within range of turf from, optionally excluding one aircraft.
/proc/aircraft_in_missile_range(turf/from, range, obj/structure/vehicleparts/axis/aircraft/except = null)
	. = list()
	if (!from)
		return
	for (var/obj/structure/vehicleparts/axis/aircraft/A in airborne_aircraft)
		if (QDELETED(A) || A == except || !A.airborne())
			continue
		var/turf/G = aircraft_ground_point(A, from.z)
		if (!G)
			continue
		var/d = get_dist(from, G)
		if (d <= range)
			.[A] = d
	sortTim(., /proc/cmp_numeric_asc, TRUE)

/// Returns a text label for aircraft A giving its distance, heading and altitude from turf from.
/proc/aircraft_target_label(obj/structure/vehicleparts/axis/aircraft/A, turf/from, distance)
	var/turf/G = aircraft_ground_point(A, from.z)
	var/heading = G ? dir2text(get_dir(from, G)) : "overhead"
	return "[A.name], [distance] tiles [heading || "overhead"], [A.flight_state == AIRCRAFT_CRUISE ? "high" : "low"]"

// Lets user pick one of the aircraft in range. Null when none, or cancelled.
/// Lets user choose an aircraft in range of turf from to target. Returns the chosen aircraft, or null.
/proc/pick_missile_target(mob/user, turf/from, range, obj/structure/vehicleparts/axis/aircraft/except = null)
	var/list/found = aircraft_in_missile_range(from, range, except)
	if (!found.len)
		to_chat(user, SPAN_WARNING("No aircraft in the air within [range] tiles."))
		return null
	var/list/choices = list()
	for (var/obj/structure/vehicleparts/axis/aircraft/A in found)
		choices[aircraft_target_label(A, from, found[A])] = A
	if (choices.len == 1)
		return choices[choices[1]]
	var/choice = player_input(user, "Lock on to which aircraft?", "Target", null, "anything", choices, TRUE)
	return choice ? choices[choice] : null

// ---- The missile in flight ----

// Launches a missile at A with chance% to hit. The crew are warned first; the
// result lands after SAM_FLIGHT_TIME.
/// Launches a missile at aircraft A with the given hit chance. Returns TRUE if launched.
/proc/launch_air_missile(obj/structure/vehicleparts/axis/aircraft/A, chance, turf/from, shooter = null)
	if (!A || QDELETED(A))
		return FALSE
	if (from)
		playsound(from, 'sound/effects/rpg_fire.ogg', 100, TRUE)
		from.visible_message(SPAN_DANGER("A missile streaks up into the sky!"))
	for (var/mob/living/L in A.crew())
		to_chat(L, SPAN_DANGER("Missile launch! Release flares now!"))
	if (shooter)
		log_game("[key_name(shooter)] fired a missile at [A] ([chance]%).")
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(air_missile_arrives), A, chance), SAM_FLIGHT_TIME)
	return TRUE

// The missile reaches A: flares spoil it, otherwise chance% that it hits.
// Returns "flares", "miss" or "hit".
/// Resolves a missile reaching aircraft A, with flares reducing the hit chance. Returns the outcome text.
/proc/air_missile_arrives(obj/structure/vehicleparts/axis/aircraft/A, chance)
	if (!A || QDELETED(A) || !A.airborne())
		return "miss"
	if (world.time < A.flares_until)
		chance = round(chance / SAM_FLARE_DIVISOR)
		if (!prob(chance))
			for (var/mob/living/L in A.crew())
				to_chat(L, SPAN_NOTICE("The missile swerves after the flares and bursts behind you."))
			return "flares"
	if (!prob(chance))
		for (var/mob/living/L in A.crew())
			to_chat(L, SPAN_NOTICE("The missile streaks past and bursts harmlessly."))
		return "miss"
	A.warhead_hit(SAM_WARHEAD_DAMAGE, SAM_ENGINE_CHANCE)
	return "hit"

// ---- The missile ----

/obj/item/guided_missile
	name = "anti-aircraft missile"
	desc = "A slim finned missile with an infrared seeker in its nose. Load it into a shoulder launcher or a missile launcher emplacement, or hang it under an aircraft's wing to fire at other aircraft."
	icon = 'icons/obj/air_defence.dmi'
	icon_state = "sam_missile"
	item_state = "rpg7"
	w_class = ITEM_SIZE_HUGE
	weight = 12
	flags = NOBLUDGEON

// ---- The shoulder launcher ----

/obj/item/weapon/sam_launcher
	name = "shoulder missile launcher"
	desc = "A tube with a gripstock, a sight and a coolant battery for the seeker. Load an anti-aircraft missile, then use it in hand to lock on to an aircraft and fire."
	icon = 'icons/obj/air_defence.dmi'
	icon_state = "sam_launcher_empty"
	item_state = "rpg7"
	w_class = ITEM_SIZE_HUGE
	weight = 8
	slot_flags = SLOT_SHOULDER
	flags = NOBLUDGEON
	var/obj/item/guided_missile/loaded = null // carried

/obj/item/weapon/sam_launcher/loaded/New()
	..()
	loaded = new /obj/item/guided_missile(src)
	update_icon()

/obj/item/weapon/sam_launcher/update_icon()
	icon_state = loaded ? "sam_launcher" : "sam_launcher_empty"

/obj/item/weapon/sam_launcher/examine(mob/user)
	..()
	to_chat(user, loaded ? "A missile is loaded." : "It is empty.")

/obj/item/weapon/sam_launcher/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/guided_missile))
		if (loaded)
			to_chat(user, SPAN_WARNING("\The [src] is already loaded."))
			return
		if (!user.drop_from_inventory(W, src))
			return
		W.forceMove(src)
		loaded = W
		update_icon()
		to_chat(user, SPAN_NOTICE("You slide \the [W] into \the [src]."))
		return
	return ..()

// Why user cannot fire it now, or null.
/// Returns the reason user cannot fire the launcher, or null when it can fire.
/obj/item/weapon/sam_launcher/proc/fire_refusal(mob/user)
	if (!loaded)
		return "\The [src] is empty."
	var/turf/T = get_turf(user)
	if (!T)
		return "There is no sky here."
	return null

// Locks on and fires. Returns the target, or null.
/// Fires the launcher at aircraft A for user, with a lock if lock is set. Returns the missile or null.
/obj/item/weapon/sam_launcher/proc/fire_at(mob/living/user, obj/structure/vehicleparts/axis/aircraft/A, lock = TRUE)
	var/why = fire_refusal(user)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return null
	if (!A)
		return null
	if (lock)
		to_chat(user, SPAN_NOTICE("The seeker growls as it hunts for \the [A]..."))
		if (!do_after(user, SAM_LOCK_TIME, src))
			return null
	var/turf/T = get_turf(user)
	var/list/found = aircraft_in_missile_range(T, SAM_SHOULDER_RANGE)
	if (!(A in found))
		to_chat(user, SPAN_WARNING("The seeker has lost \the [A]."))
		return null
	var/chance = SAM_SHOULDER_CHANCE
	if (A.flight_state == AIRCRAFT_CRUISE)
		chance -= SAM_SHOULDER_CRUISE_PENALTY
	qdel(loaded)
	loaded = null
	update_icon()
	launch_air_missile(A, chance, T, user)
	return A

/obj/item/weapon/sam_launcher/attack_self(mob/living/user)
	var/why = fire_refusal(user)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return
	var/obj/structure/vehicleparts/axis/aircraft/A = pick_missile_target(user, get_turf(user), SAM_SHOULDER_RANGE)
	if (A)
		fire_at(user, A)

// ---- The missile launcher emplacement ----

/obj/structure/sam_site
	name = "missile launcher"
	desc = "A twin-rail anti-aircraft missile launcher on a turntable. Load missiles onto its rails; it aims from the scope of a powered radar station nearby and reaches forty tiles."
	icon = 'icons/obj/air_defence.dmi'
	icon_state = "sam_site_empty"
	anchored = TRUE
	density = TRUE
	flags = CONDUCT
	var/missiles = 0 // missiles on the rails

/obj/structure/sam_site/loaded
	missiles = SAM_SITE_RAILS

/obj/structure/sam_site/New()
	..()
	update_icon()

/obj/structure/sam_site/update_icon()
	switch (missiles)
		if (0)
			icon_state = "sam_site_empty"
		if (1)
			icon_state = "sam_site_one"
		else
			icon_state = "sam_site"

/obj/structure/sam_site/examine(mob/user)
	..()
	to_chat(user, "[missiles] of [SAM_SITE_RAILS] rails carry a missile.")
	if (!site_radar())
		to_chat(user, SPAN_WARNING("No radar station is running within [SAM_SITE_RADAR_RANGE] tiles to aim it."))

// A switched-on radar station near enough to aim it, or null.
/// Returns a running radar station near the site, or null.
/obj/structure/sam_site/proc/site_radar()
	for (var/obj/structure/radar_station/R in range(SAM_SITE_RADAR_RANGE, src))
		if (R.on)
			return R
	return null

/obj/structure/sam_site/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/guided_missile))
		if (missiles >= SAM_SITE_RAILS)
			to_chat(user, SPAN_WARNING("Both rails are loaded."))
			return
		if (!user.drop_from_inventory(W, src))
			return
		qdel(W)
		missiles++
		update_icon()
		user.visible_message(SPAN_NOTICE("[user] loads a missile onto \the [src]."), SPAN_NOTICE("You load the missile onto a rail."))
		return
	return ..()

// Fires one missile at A. Null when it fired, else why not.
/// Fires a missile at aircraft A for user. Returns a refusal message when it cannot fire.
/obj/structure/sam_site/proc/fire_at(mob/user, obj/structure/vehicleparts/axis/aircraft/A)
	if (!missiles)
		return "The rails are empty."
	if (!site_radar())
		return "It needs a running radar station within [SAM_SITE_RADAR_RANGE] tiles to aim."
	var/turf/T = get_turf(src)
	var/list/found = aircraft_in_missile_range(T, SAM_SITE_RANGE)
	if (!A || !(A in found))
		return "That aircraft is out of reach."
	var/turf/G = aircraft_ground_point(A, T.z)
	if (G)
		set_dir(get_dir(T, G))
	missiles--
	update_icon()
	launch_air_missile(A, SAM_SITE_CHANCE, T, user)
	return null

/obj/structure/sam_site/attack_hand(mob/living/user)
	if (!missiles)
		to_chat(user, SPAN_WARNING("The rails are empty."))
		return
	if (!site_radar())
		to_chat(user, SPAN_WARNING("It needs a running radar station within [SAM_SITE_RADAR_RANGE] tiles to aim."))
		return
	var/obj/structure/vehicleparts/axis/aircraft/A = pick_missile_target(user, get_turf(src), SAM_SITE_RANGE)
	if (!A)
		return
	var/why = fire_at(user, A)
	if (why)
		to_chat(user, SPAN_WARNING(why))

// ---- The rocket pod ----

/obj/item/aircraft_rocket_pod
	name = "aircraft rocket pod"
	desc = "A pod of unguided rockets to hang under a wing or a helicopter's cabin side. In low flight the pilot fires them in pairs at the ground ahead. Refill it with nitroglycerin."
	icon = 'icons/obj/air_defence.dmi'
	icon_state = "rocket_pod"
	w_class = ITEM_SIZE_HUGE
	weight = 20
	flags = NOBLUDGEON
	var/rockets = ROCKET_POD_ROUNDS

/obj/item/aircraft_rocket_pod/empty
	rockets = 0

/obj/item/aircraft_rocket_pod/examine(mob/user)
	..()
	to_chat(user, "[rockets] of [ROCKET_POD_ROUNDS] rockets left. Each takes [ROCKET_POD_REFILL] units of nitroglycerin.")

/obj/item/aircraft_rocket_pod/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/reagent_containers))
		var/obj/item/weapon/reagent_containers/RG = W
		if (rockets >= ROCKET_POD_ROUNDS)
			to_chat(user, SPAN_WARNING("\The [src] is full."))
			return
		var/n = 0
		while (rockets < ROCKET_POD_ROUNDS && RG.reagents && RG.reagents.has_reagent("nitroglycerin", ROCKET_POD_REFILL))
			RG.reagents.remove_reagent("nitroglycerin", ROCKET_POD_REFILL)
			rockets++
			n++
		if (!n)
			to_chat(user, SPAN_WARNING("Each rocket takes [ROCKET_POD_REFILL] units of nitroglycerin."))
			return
		to_chat(user, SPAN_NOTICE("You charge [n] rocket\s. \The [src] holds [rockets]."))
		return
	return ..()

/// Returns the loaded rocket pods hung on the aircraft's hardpoints.
/obj/structure/vehicleparts/axis/aircraft/proc/rocket_pods()
	. = list()
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in frames())
		if (F.is_hardpoint())
			for (var/obj/item/aircraft_rocket_pod/P in F)
				if (P.rockets > 0)
					. += P

/// Returns the guided missiles hung on the aircraft's hardpoints.
/obj/structure/vehicleparts/axis/aircraft/proc/hung_missiles()
	. = list()
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in frames())
		if (F.is_hardpoint())
			for (var/obj/item/guided_missile/M in F)
				. += M

// Fires a pair of rockets at the ground ahead. Null when they flew, else why not.
/// Fires the aircraft's rockets for user. Returns a refusal message when it cannot.
/obj/structure/vehicleparts/axis/aircraft/proc/fire_rockets(mob/living/user)
	var/list/pods = rocket_pods()
	if (!pods.len)
		return "There are no loaded rocket pods under her."
	if (!airborne())
		return "Fire rockets from the air."
	if (flight_state == AIRCRAFT_CRUISE)
		return "Too high to aim rockets: descend to low flight first."
	var/ground = ground_z()
	var/turf/centre = footprint_centre()
	var/turf/target = (ground && centre) ? locate(centre.x, centre.y, ground) : null
	if (!target)
		return "There is no ground below to fire at."
	for (var/i in 1 to ROCKET_POD_RANGE)
		var/turf/next = get_step(target, dir)
		if (!next)
			break
		target = next
	var/fired = 0
	for (var/obj/item/aircraft_rocket_pod/P in pods)
		while (P.rockets > 0 && fired < 2)
			P.rockets--
			fired++
			var/turf/hit = locate(clamp(target.x + rand(-1, 1), 1, world.maxx), clamp(target.y + rand(-1, 1), 1, world.maxy), target.z)
			explosion(hit, 0, 1, 2, 1, sound = 'sound/effects/rpg_fire.ogg')
		if (fired >= 2)
			break
	visible_message(SPAN_DANGER("\The [src] looses a pair of rockets!"))
	if (user)
		to_chat(user, SPAN_NOTICE("Rockets away, onto [target.x], [target.y]."))
	return null

// Fires a hung missile at another aircraft. Null when it flew, else why not.
/// Fires a hung missile at the target aircraft for user. Returns a refusal message when it cannot.
/obj/structure/vehicleparts/axis/aircraft/proc/fire_air_missile(mob/living/user, obj/structure/vehicleparts/axis/aircraft/target)
	var/list/hung = hung_missiles()
	if (!hung.len)
		return "There are no missiles under her."
	if (!airborne())
		return "Fire missiles from the air."
	var/turf/centre = footprint_centre()
	var/ground = ground_z()
	var/turf/from = (ground && centre) ? locate(centre.x, centre.y, ground) : null
	if (!from)
		return "There is no sky to fire into."
	var/list/found = aircraft_in_missile_range(from, SAM_AIR_RANGE, src)
	if (!target || !(target in found))
		return "That aircraft is out of reach."
	qdel(hung[1])
	launch_air_missile(target, SAM_AIR_CHANCE, null, user)
	visible_message(SPAN_DANGER("A missile drops from \the [src] and streaks away!"))
	return null

// ---- Flares ----

/obj/item/flare_dispenser
	name = "flare dispenser"
	desc = "A box of decoy flare cartridges to fit to an aircraft. Released from the control column, the flares draw a missile off for a few seconds. Reload it with road flares."
	icon = 'icons/obj/air_defence.dmi'
	icon_state = "flare_dispenser"
	w_class = ITEM_SIZE_LARGE
	weight = 6
	var/charges = FLARE_CHARGES

/obj/item/flare_dispenser/examine(mob/user)
	..()
	to_chat(user, "[charges] of [FLARE_CHARGES] cartridges left.")

/// Loads flare F into the dispenser for user. Returns TRUE on success.
/obj/item/flare_dispenser/proc/reload(obj/item/flashlight/flare/F, mob/user)
	if (charges >= FLARE_CHARGES)
		to_chat(user, SPAN_WARNING("\The [src] is full."))
		return FALSE
	if (!user.drop_from_inventory(F))
		return FALSE
	qdel(F)
	charges++
	to_chat(user, SPAN_NOTICE("You pack a flare into \the [src]: [charges] of [FLARE_CHARGES]."))
	return TRUE

/obj/item/flare_dispenser/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/flashlight/flare) && !istype(W, /obj/item/flashlight/flare/glowstick))
		reload(W, user)
		return
	return ..()

/// Returns the flare dispenser fitted to the aircraft, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/flare_dispenser()
	for (var/obj/structure/vehicleparts/frame/F in frames())
		for (var/obj/item/flare_dispenser/D in F)
			return D
	return null

// Releases flares. Null when they went out, else why not.
/// Releases flares from the aircraft for user. Returns a refusal message when it cannot.
/obj/structure/vehicleparts/axis/aircraft/proc/release_flares(mob/living/user)
	var/obj/item/flare_dispenser/D = flare_dispenser()
	if (!D)
		return "She has no flare dispenser."
	if (!D.charges)
		return "The flare dispenser is empty."
	if (!airborne())
		return "Release flares in the air."
	D.charges--
	flares_until = world.time + FLARE_COVER
	visible_message(SPAN_WARNING("Bright flares tumble away behind \the [src]!"))
	if (user)
		to_chat(user, SPAN_NOTICE("Flares out. [D.charges] left."))
	return null

// ---- The ejection seat ----

/obj/item/ejection_seat
	name = "ejection seat"
	desc = "A rocket-boosted seat with its own parachute, to fit to an aircraft's cockpit. Bailing out from that cockpit fires it at once and brings you down under the chute. It is spent after one use."
	icon = 'icons/obj/air_defence.dmi'
	icon_state = "ejection_seat"
	w_class = ITEM_SIZE_HUGE
	weight = 30

// Spends this section's ejection seat for H. TRUE when one fired.
/// Fires the ejection seat to throw H clear of the aircraft. Returns FALSE with no seat.
/obj/structure/vehicleparts/frame/car/aircraft/proc/ejection_seat_fire(mob/living/human/H)
	var/obj/item/ejection_seat/S = locate() in src
	if (!S)
		return FALSE
	qdel(S)
	if (H)
		H.visible_message(SPAN_WARNING("[H] pulls the handle and the ejection seat blasts out of \the [src]!"))
		playsound(get_turf(src), 'sound/effects/rpg_fire.ogg', 80, TRUE)
	return TRUE

// ---- Fitting it all ----

// Flare dispensers and ejection seats fit into any section; a flare reloads
// the fitted dispenser. TRUE when handled (from fitting_attackby,
// aircraft_arming.dm).
/// Handles fitting a flare dispenser or ejection seat W onto the frame by H. Returns TRUE when handled.
/obj/structure/vehicleparts/frame/car/aircraft/proc/air_defence_fitting_attackby(obj/item/W, mob/living/human/H)
	// The transponder fits the same way (aircraft_transponder.dm).
	if (transponder_fitting_attackby(W, H))
		return TRUE
	var/obj/structure/vehicleparts/axis/aircraft/A = axis
	if (istype(W, /obj/item/flare_dispenser) || istype(W, /obj/item/ejection_seat))
		if (istype(W, /obj/item/flare_dispenser) && istype(A) && A.flare_dispenser())
			to_chat(H, SPAN_WARNING("She already has a flare dispenser."))
			return TRUE
		if (istype(W, /obj/item/ejection_seat) && (locate(/obj/item/ejection_seat) in src))
			to_chat(H, SPAN_WARNING("\The [src] already has an ejection seat."))
			return TRUE
		if (!H.drop_from_inventory(W, src))
			return TRUE
		W.forceMove(src)
		H.visible_message(SPAN_NOTICE("[H] fits \the [W] to \the [src]."), SPAN_NOTICE("You fit \the [W] to \the [src]."))
		return TRUE
	if (istype(W, /obj/item/flashlight/flare) && !istype(W, /obj/item/flashlight/flare/glowstick) && istype(A))
		var/obj/item/flare_dispenser/D = A.flare_dispenser()
		if (D)
			D.reload(W, H)
			return TRUE
	return FALSE

// A helicopter's cabin sides carry stores too.
/obj/structure/vehicleparts/frame/car/aircraft/huey/cabin/right/is_hardpoint()
	return TRUE

/obj/structure/vehicleparts/frame/car/aircraft/huey/cabin/left/is_hardpoint()
	return TRUE

/obj/structure/vehicleparts/frame/car/aircraft/huey/cabin/right/examine(mob/user)
	..()
	hardpoint_examine(user)

/obj/structure/vehicleparts/frame/car/aircraft/huey/cabin/left/examine(mob/user)
	..()
	hardpoint_examine(user)

// ---- The control column ----

/obj/item/vehicleparts/wheel/modular/aircraft/verb/fire_rockets_verb()
	set name = "Fire rockets"
	set category = null
	set src in usr
	var/obj/structure/vehicleparts/axis/aircraft/A = flown_aircraft(usr)
	if (!A)
		return
	var/refusal = A.fire_rockets(usr)
	if (refusal)
		to_chat(usr, SPAN_WARNING(refusal))

/obj/item/vehicleparts/wheel/modular/aircraft/verb/fire_missile_verb()
	set name = "Fire missile"
	set category = null
	set src in usr
	var/obj/structure/vehicleparts/axis/aircraft/A = flown_aircraft(usr)
	if (!A)
		return
	if (!A.hung_missiles().len)
		to_chat(usr, SPAN_WARNING("There are no missiles under her."))
		return
	var/turf/centre = A.footprint_centre()
	var/ground = A.ground_z()
	var/turf/from = (ground && centre) ? locate(centre.x, centre.y, ground) : null
	var/obj/structure/vehicleparts/axis/aircraft/target = pick_missile_target(usr, from, SAM_AIR_RANGE, A)
	if (!target)
		return
	var/refusal = A.fire_air_missile(usr, target)
	if (refusal)
		to_chat(usr, SPAN_WARNING(refusal))

/obj/item/vehicleparts/wheel/modular/aircraft/verb/release_flares_verb()
	set name = "Release flares"
	set category = null
	set src in usr
	var/obj/structure/vehicleparts/axis/aircraft/A = flown_aircraft(usr)
	if (!A)
		return
	var/refusal = A.release_flares(usr)
	if (refusal)
		to_chat(usr, SPAN_WARNING(refusal))

#undef SAM_SHOULDER_RANGE
#undef SAM_SITE_RANGE
#undef SAM_SITE_RADAR_RANGE
#undef SAM_AIR_RANGE
#undef SAM_SHOULDER_CHANCE
#undef SAM_SHOULDER_CRUISE_PENALTY
#undef SAM_SITE_CHANCE
#undef SAM_AIR_CHANCE
#undef SAM_FLARE_DIVISOR
#undef SAM_WARHEAD_DAMAGE
#undef SAM_ENGINE_CHANCE
#undef SAM_LOCK_TIME
#undef SAM_FLIGHT_TIME
#undef SAM_SITE_RAILS
#undef ROCKET_POD_ROUNDS
#undef ROCKET_POD_REFILL
#undef ROCKET_POD_RANGE
#undef FLARE_CHARGES
#undef FLARE_COVER
