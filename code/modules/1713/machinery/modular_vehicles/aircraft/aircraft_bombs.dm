// ============================================================
// Aircraft bombs: kinds, racks, sights and release
// ------------------------------------------------------------
// The bomb itself and the hardpoints are in aircraft_arming.dm. This file
// adds the kinds of bomb each age had, what an airframe can carry, and how a
// pilot lets them go:
//
// - Powered Flight (1903): the light bomb and the standard aircraft bomb, a
//   bombsight.
// - Aviation & Rocketry (1943): heavy, incendiary and cluster bombs, and the
//   bomb bay kit that turns a length of fuselage into racks.
// - Guided Missiles (1993): the guided bomb.
//
// Every store takes room on its rack (store_size). A small wing takes
// AIRCRAFT_RACK_WING, an engined or jet wing AIRCRAFT_RACK_BIG_WING, a bomb
// bay AIRCRAFT_RACK_BAY. Two light bombs take the room of one standard bomb.
//
// A bomb falls. It keeps some of the plane's speed, so it lands ahead of
// where it was let go, further the higher and faster she flies; a strong wind
// carries it off, and from high up it scatters. A bombsight shows the pilot
// where the next bomb would land and tightens the scatter. A guided bomb
// steers for the mark the pilot set by clicking the ground with the column.
//
// Nothing here runs by itself: a falling bomb is one timer, and the sight is
// redrawn when the plane has moved a tile.
// ============================================================

#define AIRCRAFT_BOMB_PLACE_WEIGHT 12  // weight of a bomb on the airframe for each place it takes
#define AIRCRAFT_BOMB_CARRY 0.2        // share of her speed a bomb keeps, over its whole fall
#define AIRCRAFT_BOMB_CARRY_MAX 8      // tiles ahead a bomb can land
#define AIRCRAFT_BOMB_FALL_RATE 0.9    // seconds of fall for the square root of the height
#define AIRCRAFT_BOMB_WIND 40          // metres a second of wind times seconds of fall that carry a bomb a tile
#define AIRCRAFT_BOMB_SCATTER 5        // levels of height for each tile of scatter by eye
#define AIRCRAFT_BOMB_SIGHT_SCATTER 15 // the same through a bombsight
#define AIRCRAFT_BOMB_GUIDANCE 7       // tiles a guided bomb can steer from where it would have fallen
#define AIRCRAFT_CLUSTER_BOMBLETS 8
#define AIRCRAFT_CLUSTER_SPREAD 3

// ---- The kinds ----

/obj/item/weapon/aircraft_bomb/light
	name = "empty light bomb casing"
	desc = "A small finned casing for an early aircraft bomb. Two hang where one standard bomb would."
	icon = 'icons/obj/aircraft_bombs.dmi'
	icon_state = "light"
	w_class = ITEM_SIZE_LARGE
	weight = 10
	bomb_name = "light bomb"
	bomb_key = "light"
	charge_units = 5
	store_size = 1
	blast = list(0, 1, 3, 2)

/obj/item/weapon/aircraft_bomb/light/filled
	filled = TRUE

/obj/item/weapon/aircraft_bomb/heavy
	name = "empty heavy bomb casing"
	desc = "A thick steel casing for a heavy bomb. It needs a big wing or a bomb bay."
	icon = 'icons/obj/aircraft_bombs.dmi'
	icon_state = "heavy"
	weight = 60
	bomb_name = "heavy bomb"
	bomb_key = "heavy"
	charge_units = 30
	store_size = 4
	blast = list(2, 4, 7, 5)

/obj/item/weapon/aircraft_bomb/heavy/filled
	filled = TRUE

/obj/item/weapon/aircraft_bomb/fire
	name = "empty incendiary bomb casing"
	desc = "A thin casing for an incendiary bomb. Fill it with napalm or another incendiary."
	icon = 'icons/obj/aircraft_bombs.dmi'
	icon_state = "fire"
	bomb_name = "incendiary bomb"
	bomb_key = "fire"
	charge_units = 20
	burns = TRUE

/obj/item/weapon/aircraft_bomb/fire/filled
	filled = TRUE

/obj/item/weapon/aircraft_bomb/cluster
	name = "empty cluster bomb casing"
	desc = "A casing that splits open in the air over a load of bomblets."
	icon = 'icons/obj/aircraft_bombs.dmi'
	icon_state = "cluster"
	bomb_name = "cluster bomb"
	bomb_key = "cluster"
	charge_units = 15
	bomblets = AIRCRAFT_CLUSTER_BOMBLETS

/obj/item/weapon/aircraft_bomb/cluster/filled
	filled = TRUE

/obj/item/weapon/aircraft_bomb/guided
	name = "empty guided bomb casing"
	desc = "A bomb casing with a seeker in its nose and steering fins. It flies to the spot the pilot marks."
	icon = 'icons/obj/aircraft_bombs.dmi'
	icon_state = "guided"
	bomb_name = "guided bomb"
	bomb_key = "guided"
	charge_units = 15
	store_size = 2
	weight = 35
	guided = TRUE
	blast = list(1, 3, 5, 3)

/obj/item/weapon/aircraft_bomb/guided/filled
	filled = TRUE

// A store weighs on the airframe by the room it takes: a standard bomb as
// much as a passenger.
/obj/item/weapon/aircraft_bomb/vehicle_carried_weight()
	return store_size * AIRCRAFT_BOMB_PLACE_WEIGHT

/// Returns the weight of the stores hung on the aircraft.
/obj/structure/vehicleparts/axis/aircraft/proc/hung_weight()
	. = 0
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in frames())
		if (!F.rack_room())
			continue
		for (var/obj/item/I in F.hung_stores())
			. += I.vehicle_carried_weight()

// What a filled bomb does where it lands.
/// Sets off the bomb's charge at turf T: a blast, a fire or a scatter of bomblets.
/obj/item/weapon/aircraft_bomb/proc/burst(turf/T)
	if (burns)
		charge_fire(T, 2)
		explosion(storey_of(src) ? src : T, -1, 0, 2, 1, sound = 'sound/weapons/Explosives/Dynamite.ogg')
		return
	if (bomblets > 0)
		var/storey = storey_of(src)
		for (var/i in 1 to bomblets)
			var/turf/hit = locate(clamp(T.x + rand(-AIRCRAFT_CLUSTER_SPREAD, AIRCRAFT_CLUSTER_SPREAD), 1, world.maxx), clamp(T.y + rand(-AIRCRAFT_CLUSTER_SPREAD, AIRCRAFT_CLUSTER_SPREAD), 1, world.maxy), T.z)
			explosion(hit, -1, 1, 2, 1, adminlog = FALSE, sound = 'sound/weapons/Explosives/Dynamite.ogg', storey = storey)
		return
	// The blast keeps the storey the bomb lies on (a carrier's magazine below
	// her flight deck): explosion() reads it now and goes off later.
	explosion(storey_of(src) ? src : T, blast[1], blast[2], blast[3], blast[4], sound = 'sound/weapons/Explosives/Dynamite.ogg')

// ---- The fall ----

/// The shadow and whistle of a bomb on its way down, at the tile it will hit.
/obj/effect/falling_bomb
	name = "falling bomb"
	desc = "Get away from here."
	icon = 'icons/obj/aircraft_bombs.dmi'
	icon_state = "falling"
	anchored = TRUE
	density = FALSE
	mouse_opacity = FALSE

/obj/effect/falling_bomb/New(loc, seconds = 1)
	..()
	alpha = 60
	transform = matrix(0.4, 0, 0, 0, 0.4, 0)
	animate(src, alpha = 200, transform = matrix(), time = seconds * 10)
	QDEL_IN(src, seconds * 10)

// Lets the bomb go toward T. Off the map while it falls, then back on it.
/// Drops the bomb onto turf T, to land after that many seconds.
/obj/item/weapon/aircraft_bomb/proc/fall_onto(turf/T, seconds = 1)
	if (!T || QDELETED(src))
		return FALSE
	forceMove(null)
	new /obj/effect/falling_bomb(T, seconds)
	if (seconds >= 2)
		playsound(T, 'sound/weapons/WW2/new_artillery_incoming01.ogg', 60, FALSE)
	addtimer(CALLBACK(src, PROC_REF(come_down), T), max(1, seconds * 10))
	return TRUE

/// Lands the falling bomb on turf T and sets it off.
/obj/item/weapon/aircraft_bomb/proc/come_down(turf/T)
	if (QDELETED(src) || loc || !T)
		return FALSE
	forceMove(T)
	return detonate()

/// Returns the seconds a bomb falls from that many levels above the ground.
/proc/aircraft_bomb_fall_time(height)
	return max(0.5, round(AIRCRAFT_BOMB_FALL_RATE * sqrt(max(0, height)), 0.1))

/// Returns the tiles ahead of the release that a bomb lands, for a fall of that many seconds at that ground speed.
/proc/aircraft_bomb_carry(seconds, tiles_per_second)
	return min(AIRCRAFT_BOMB_CARRY_MAX, round(max(0, tiles_per_second) * seconds * AIRCRAFT_BOMB_CARRY, 1))

/// Returns the tiles of scatter for a bomb let go at that height, by eye or through a sight.
/proc/aircraft_bomb_scatter(height, sighted = FALSE)
	return round(max(0, height) / (sighted ? AIRCRAFT_BOMB_SIGHT_SCATTER : AIRCRAFT_BOMB_SCATTER))

// ---- The racks ----

/// Returns the room a store takes on a rack. 2 for a rocket pod, missile or hopper.
/proc/aircraft_store_size(obj/item/I)
	if (istype(I, /obj/item/weapon/aircraft_bomb))
		var/obj/item/weapon/aircraft_bomb/B = I
		return B.store_size
	return AIRCRAFT_RACK_WING

/// Returns the room for stores on this frame, 0 when it has no rack.
/obj/structure/vehicleparts/frame/car/aircraft/proc/rack_room()
	if (bomb_bay_kit())
		return AIRCRAFT_RACK_BAY
	return is_hardpoint() ? AIRCRAFT_RACK_WING : 0

/obj/structure/vehicleparts/frame/car/aircraft/wing/twin_tip/rack_room()
	return AIRCRAFT_RACK_BIG_WING

/obj/structure/vehicleparts/frame/car/aircraft/wing/big_nacelle/rack_room()
	return AIRCRAFT_RACK_BIG_WING

/obj/structure/vehicleparts/frame/car/aircraft/wing/big_tip/rack_room()
	return AIRCRAFT_RACK_BIG_WING

/// Returns the room the hung stores take on this frame.
/obj/structure/vehicleparts/frame/car/aircraft/proc/rack_used()
	. = 0
	for (var/obj/item/I in hung_stores())
		. += aircraft_store_size(I)

/obj/item/aircraft_bomb_bay
	name = "bomb bay kit"
	desc = "Racks and folding doors for the belly of a plane. Fit it to an empty fuselage section to carry bombs inside her."
	icon = 'icons/obj/aircraft_bombs.dmi'
	icon_state = "bay_kit"
	w_class = ITEM_SIZE_HUGE
	weight = 20

/// Returns the bomb bay fitted in this section, or null.
/obj/structure/vehicleparts/frame/car/aircraft/proc/bomb_bay_kit()
	return locate(/obj/item/aircraft_bomb_bay) in src

/obj/structure/vehicleparts/frame/car/aircraft
	// TRUE when a bomb bay can go into this section's floor.
	var/takes_bay = FALSE

/obj/structure/vehicleparts/frame/car/aircraft/fuselage/center
	takes_bay = TRUE

// A bay needs the floor of its tile: no seat, engine or tank over it.
/// Returns what stands in the way of a bomb bay on this section, or null.
/obj/structure/vehicleparts/frame/car/aircraft/proc/bomb_bay_blocked()
	var/turf/T = get_turf(src)
	for (var/obj/O in T) // any storey: a vehicle's parts share its frame's tile
		if (istype(O, /obj/structure/bed/chair) || istype(O, /obj/structure/engine) || istype(O, /obj/structure/cargo_hold) || istype(O, /obj/item/weapon/reagent_containers/glass/barrel))
			return O
	return null

/obj/item/aircraft_bombsight
	name = "bombsight"
	desc = "A sighting telescope with scales for height and speed. Fit it to any section of a plane: it shows the pilot where the next bomb will land and keeps bombs from high up close together."
	icon = 'icons/obj/aircraft_bombs.dmi'
	icon_state = "bombsight"
	w_class = ITEM_SIZE_NORMAL
	weight = 4

/// Returns the bombsight fitted to the aircraft, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/bombsight()
	for (var/obj/structure/vehicleparts/frame/F in frames())
		for (var/obj/item/aircraft_bombsight/S in F)
			return S
	return null

// The kit, the sight and the flaps (aircraft_aero.dm) fit from fitting_attackby (aircraft_arming.dm).
/// Handles fitting a bomb bay kit, bombsight or flap kit W to this section by H. Returns TRUE when handled.
/obj/structure/vehicleparts/frame/car/aircraft/proc/bomb_fitting_attackby(obj/item/W, mob/living/human/H)
	var/obj/structure/vehicleparts/axis/aircraft/A = axis
	if (istype(W, /obj/item/aircraft_bomb_bay))
		if (!istype(A))
			to_chat(H, SPAN_WARNING("Fit it to a finished aircraft."))
			return TRUE
		if (!takes_bay)
			to_chat(H, SPAN_WARNING("A bomb bay goes into the belly behind the cockpit: the middle of the fuselage, or any cabin section of a large plane."))
			return TRUE
		if (bomb_bay_kit())
			to_chat(H, SPAN_WARNING("\The [src] already has a bomb bay."))
			return TRUE
		var/atom/blocked = bomb_bay_blocked()
		if (blocked)
			to_chat(H, SPAN_WARNING("Move \the [blocked] first: the bay takes up the whole floor."))
			return TRUE
	else if (istype(W, /obj/item/aircraft_bombsight))
		if (!istype(A))
			to_chat(H, SPAN_WARNING("Fit it to a finished aircraft."))
			return TRUE
		if (A.bombsight())
			to_chat(H, SPAN_WARNING("She already has a bombsight."))
			return TRUE
	else if (istype(W, /obj/item/aircraft_flaps))
		if (!istype(A) || !A.flies_on_wings())
			to_chat(H, SPAN_WARNING("Fit it to a finished plane with wings."))
			return TRUE
		if (A.flap_kit())
			to_chat(H, SPAN_WARNING("She already has flaps."))
			return TRUE
	else
		return FALSE
	if (!H.drop_from_inventory(W, src))
		return TRUE
	W.forceMove(src)
	A.refresh_skin()
	H.visible_message(SPAN_NOTICE("[H] fits \the [W] to \the [src]."), SPAN_NOTICE("You fit \the [W] to \the [src]."))
	return TRUE

/obj/structure/vehicleparts/frame/car/aircraft/fuselage/center/examine(mob/user)
	..()
	if (bomb_bay_kit())
		hardpoint_examine(user)

// ---- Aiming ----

/obj/structure/vehicleparts/axis/aircraft
	// How one press lets bombs go: "single", "pair", "train" or "salvo".
	var/bomb_release = "single"
	// The kind of bomb let go first (bomb_key), or null for whatever hangs first.
	var/bomb_choice = null
	// The tile a guided bomb steers for.
	var/tmp/turf/bomb_mark = null
	// Bombs still to go in train, one a tile.
	var/tmp/bomb_train_left = 0
	// What the pilot sees of the sight and the mark, and whose client has it.
	var/tmp/image/bomb_sight_image = null
	var/tmp/image/bomb_mark_image = null
	var/tmp/client/bomb_sight_client = null

/obj/structure/vehicleparts/axis/aircraft/persistence_runtime_var(key)
	return (key in list("bomb_mark", "bomb_train_left", "bomb_sight_image", "bomb_mark_image", "bomb_sight_client")) || ..(key)

/// Returns the aircraft's speed over the ground in tiles a second.
/obj/structure/vehicleparts/axis/aircraft/proc/bomb_ground_speed()
	if (!moving || currentspeed <= 0)
		return 0
	var/delay = aircraft_step_delay()
	return delay > 0 ? 10 / delay : 0

// Where a bomb let go now comes down, before any scatter.
/// Returns the turf a bomb released now would hit, or null over no ground.
/obj/structure/vehicleparts/axis/aircraft/proc/bomb_impact(extra = 0)
	var/ground = ground_z()
	var/turf/centre = footprint_centre()
	var/turf/T = (ground && centre) ? locate(centre.x, centre.y, ground) : null
	if (!T)
		return null
	var/height = max(0, clearance())
	var/seconds = aircraft_bomb_fall_time(height)
	var/heading = reverse ? OPPOSITE_DIR(dir) : dir
	var/turf/hit = aircraft_bomb_walk(T, heading, aircraft_bomb_carry(seconds, bomb_ground_speed()) + extra)
	var/drift = round(weather_wind_ms_at(T) * seconds / AIRCRAFT_BOMB_WIND)
	if (drift > 0)
		// The wind's name is where it comes from.
		hit = aircraft_bomb_walk(hit, turn(weather_wind_dir_at(T), 180), drift)
	return hit

/// Returns the turf that many steps from T toward heading, stopping at the edge of the map.
/proc/aircraft_bomb_walk(turf/T, heading, steps)
	for (var/i = 1, i <= steps, i++)
		var/turf/next = get_step(T, heading)
		if (!next)
			break
		T = next
	return T

// The room between the impact point and the mark is what the fins can fly.
/// Returns the turf bomb B lands on when it is aimed at T from that height: steered, scattered or as aimed.
/obj/structure/vehicleparts/axis/aircraft/proc/bomb_landing(obj/item/weapon/aircraft_bomb/B, turf/T, height)
	if (B.guided && bomb_mark && bomb_mark.z == T.z && get_dist(T, bomb_mark) <= AIRCRAFT_BOMB_GUIDANCE)
		return bomb_mark
	var/scatter = aircraft_bomb_scatter(height, !!bombsight())
	if (!scatter)
		return T
	return locate(clamp(T.x + rand(-scatter, scatter), 1, world.maxx), clamp(T.y + rand(-scatter, scatter), 1, world.maxy), T.z) || T

/// Returns the next bomb to let go: the chosen kind first, else the first one hung.
/obj/structure/vehicleparts/axis/aircraft/proc/next_bomb()
	var/list/hung = bombs()
	if (!hung.len)
		return null
	if (bomb_choice)
		for (var/obj/item/weapon/aircraft_bomb/B in hung)
			if (B.bomb_key == bomb_choice)
				return B
		return null
	return hung[1]

// One bomb leaves the plane. extra spreads a salvo along her heading.
/// Lets one bomb go toward where it would fall. Returns the turf it will hit, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/release_bomb(mob/living/user, extra = 0)
	var/obj/item/weapon/aircraft_bomb/B = next_bomb()
	var/turf/aim = B ? bomb_impact(extra) : null
	if (!aim)
		return null
	var/height = max(0, clearance())
	var/turf/T = bomb_landing(B, aim, height)
	if (!B.fall_onto(T, aircraft_bomb_fall_time(height)))
		return null
	log_game("[user ? key_name(user) : "Someone"] dropped \a [B] from [src] onto [T.x],[T.y],[T.z].")
	return T

/// Lets go the next bomb of a train as the aircraft moves on a tile.
/obj/structure/vehicleparts/axis/aircraft/proc/bomb_train_step()
	if (bomb_train_left <= 0)
		return
	if (!airborne() || !release_bomb(driver))
		bomb_train_left = 0
		return
	bomb_train_left--

// ---- What the pilot sees ----

// Called when the plane has moved a tile, changed height or lost her pilot.
/// Moves the bombsight's marker to where the next bomb would land, for the pilot's eyes only.
/obj/structure/vehicleparts/axis/aircraft/proc/update_bomb_sight()
	var/client/C = driver ? driver.client : null
	if (C != bomb_sight_client)
		clear_bomb_sight()
	if (!C || !airborne())
		clear_bomb_sight()
		return
	var/turf/T = (length(bombs()) && bombsight()) ? bomb_impact() : null
	bomb_sight_image = aircraft_sight_marker(C, bomb_sight_image, T, "aim")
	bomb_mark_image = aircraft_sight_marker(C, bomb_mark_image, bomb_mark, "mark")
	bomb_sight_client = (bomb_sight_image || bomb_mark_image) ? C : null

/// Puts marker image I on turf T for client C, making or removing it as needed. Returns the image, or null.
/proc/aircraft_sight_marker(client/C, image/I, turf/T, state)
	if (!T)
		if (I)
			C.images -= I
		return null
	if (!I)
		I = image('icons/obj/aircraft_bombs.dmi', T, state)
		I.layer = 1
		I.mouse_opacity = 0
		I.appearance_flags |= RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM
		C.images += I
	else
		I.loc = T
	I.plane = C.map_mark_plane()
	return I

/// Takes the sight and mark images off the pilot's screen.
/obj/structure/vehicleparts/axis/aircraft/proc/clear_bomb_sight()
	if (bomb_sight_client)
		bomb_sight_client.images -= bomb_sight_image
		bomb_sight_client.images -= bomb_mark_image
	bomb_sight_client = null
	bomb_sight_image = null
	bomb_mark_image = null

// The column clicked on the ground marks it for guided bombs.
/obj/item/vehicleparts/wheel/modular/aircraft/afterattack(atom/target, mob/living/user, proximity)
	var/obj/structure/vehicleparts/axis/aircraft/A = control && control.axis
	if (!istype(A) || !A.airborne() || loc != user)
		return ..()
	var/guided = FALSE
	for (var/obj/item/weapon/aircraft_bomb/B in A.bombs())
		if (B.guided)
			guided = TRUE
			break
	var/turf/T = guided ? get_turf(target) : null
	var/ground = A.ground_z()
	if (!T || !ground)
		return ..()
	if (flown_aircraft(user) == A)
		A.mark_bomb_target(locate(T.x, T.y, ground), user)

/// Sets the tile guided bombs steer for, telling user. Marking the same tile again clears it.
/obj/structure/vehicleparts/axis/aircraft/proc/mark_bomb_target(turf/T, mob/user)
	bomb_mark = (T && T != bomb_mark) ? T : null
	if (user)
		to_chat(user, bomb_mark ? SPAN_NOTICE("Target marked at [bomb_mark.x], [bomb_mark.y]. A guided bomb steers to it from up to [AIRCRAFT_BOMB_GUIDANCE] tiles off.") : SPAN_NOTICE("You clear the target mark."))
	update_bomb_sight()

// ---- The controls ----

/// Returns the ways a press of the release can let bombs go, as mode = label.
/proc/aircraft_bomb_modes()
	var/static/list/modes
	if (!modes)
		modes = list("single" = "one at a time", "pair" = "two together", "train" = "in train, one a tile", "salvo" = "all at once")
	return modes

/// Returns the kinds of bomb aboard as bomb_key = number.
/obj/structure/vehicleparts/axis/aircraft/proc/bomb_kinds()
	. = list()
	for (var/obj/item/weapon/aircraft_bomb/B in bombs())
		.[B.bomb_key] += 1

/obj/item/vehicleparts/wheel/modular/aircraft/verb/bomb_release_verb()
	set name = "Set bomb release"
	set category = null
	set src in usr
	var/obj/structure/vehicleparts/axis/aircraft/A = flown_aircraft(usr)
	if (!A)
		return
	var/list/modes = aircraft_bomb_modes()
	var/list/choices = list()
	for (var/mode in modes)
		choices["Drop [modes[mode]][A.bomb_release == mode ? " (set)" : ""]"] = mode
	var/pick = WWinput(usr, "How should one press let the bombs go?", "Bomb release", choices[1], choices)
	if (!pick || !choices[pick] || flown_aircraft(usr) != A)
		return
	A.bomb_release = choices[pick]
	to_chat(usr, SPAN_NOTICE("Bombs drop [modes[A.bomb_release]]."))

// ---- The WEAPONS page (aircraft_mfd.dm) ----

/// Works the named weapon for user from the display. Returns a refusal text or null.
/obj/structure/vehicleparts/axis/aircraft/proc/mfd_weapon(name, mob/living/user)
	switch (name)
		if ("bomb")
			return drop_bomb(user)
		if ("guns")
			return fire_guns(user)
		if ("rockets")
			return fire_rockets(user)
		if ("flares")
			return release_flares(user)
		if ("unmark")
			mark_bomb_target(null, user)
			return null
	return "There is no such control."

// A rack goes by where it hangs, seen from the cockpit.
/// Returns the WEAPONS page reading.
/obj/structure/vehicleparts/axis/aircraft/proc/mfd_weapons()
	var/list/racks = list()
	var/turf/centre = footprint_centre()
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in frames())
		var/room = F.rack_room()
		if (!room)
			continue
		var/list/stores = list()
		for (var/obj/item/I in F.hung_stores())
			stores[capitalize(I.name)] += 1
		var/list/held = list()
		for (var/name in stores)
			held += list(list(name, stores[name]))
		var/turf/T = get_turf(F)
		var/side = "BAY"
		if (!F.bomb_bay_kit())
			var/right = turn(dir, -90)
			var/off = (T && centre) ? (right & EAST ? T.x - centre.x : right & WEST ? centre.x - T.x : right & NORTH ? T.y - centre.y : centre.y - T.y) : 0
			side = off > 0 ? "RIGHT" : "LEFT"
		racks += list(list("side" = side, "used" = F.rack_used(), "room" = room, "held" = held))
	var/list/kinds = list()
	var/list/count = bomb_kinds()
	for (var/obj/item/weapon/aircraft_bomb/B in bombs())
		if (count[B.bomb_key])
			kinds += list(list("key" = B.bomb_key, "name" = capitalize(B.bomb_name), "count" = count[B.bomb_key]))
			count -= B.bomb_key
	var/obj/item/weapon/gun/projectile/automatic/G = forward_gun()
	var/rockets = 0
	for (var/obj/item/aircraft_rocket_pod/P in rocket_pods())
		rockets += P.rockets
	var/obj/item/flare_dispenser/D = flare_dispenser()
	var/obj/item/weapon/aircraft_bomb/next = next_bomb()
	var/list/R = list(
		"airborne" = airborne(),
		"high" = flight_state == AIRCRAFT_CRUISE,
		"racks" = racks,
		"kinds" = kinds,
		"choice" = bomb_choice,
		"mode" = bomb_release,
		"train" = bomb_train_left,
		"next" = next ? next.name : null,
		"sight" = !!bombsight(),
		"guns" = G ? G.getAmmo() : null,
		"rockets" = rockets,
		"missiles" = length(hung_missiles()),
		"flares" = D ? D.charges : null)
	if (airborne() && next)
		var/height = max(0, clearance())
		R["fall"] = aircraft_bomb_fall_time(height)
		R["ahead"] = aircraft_bomb_carry(R["fall"], bomb_ground_speed())
		R["scatter"] = aircraft_bomb_scatter(height, !!bombsight())
	if (bomb_mark)
		var/turf/hit = airborne() ? bomb_impact() : null
		R["mark"] = list(bomb_mark.x, bomb_mark.y, hit ? get_dist(hit, bomb_mark) : null, AIRCRAFT_BOMB_GUIDANCE)
	return R

#undef AIRCRAFT_BOMB_PLACE_WEIGHT
#undef AIRCRAFT_BOMB_CARRY
#undef AIRCRAFT_BOMB_CARRY_MAX
#undef AIRCRAFT_BOMB_FALL_RATE
#undef AIRCRAFT_BOMB_WIND
#undef AIRCRAFT_BOMB_SCATTER
#undef AIRCRAFT_BOMB_SIGHT_SCATTER
#undef AIRCRAFT_BOMB_GUIDANCE
#undef AIRCRAFT_CLUSTER_BOMBLETS
#undef AIRCRAFT_CLUSTER_SPREAD
