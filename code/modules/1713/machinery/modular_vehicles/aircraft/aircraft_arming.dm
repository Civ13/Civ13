// Arming the light plane: a machine gun fixed in the nose, bombs hung under
// the wings, and the bomb racks of a carrier's magazine.
//
// The forward gun is any light machine gun bolted into the nose section. The
// pilot fires it from the control column along the plane's heading; in low
// flight the burst goes down onto the ground ahead of the nose, so a plane
// can strafe, and at cruise height it is too high to aim. Bombs are steel
// casings filled with explosive, hung under the wings, and dropped from the
// column onto the ground ahead of the plane, where they burst. The kinds of
// bomb, the racks, the sight and the fall are in aircraft_bombs.dm. Bombs cook
// off when a blast reaches them, so a carrier's magazine racks are worth a hit.

#define AIRCRAFT_GUN_RANGE 7          // Tiles ahead of the nose the burst is aimed at.
#define AIRCRAFT_BOMB_MIN_STRENGTH 3  // Weakest explosive a casing takes (dynamite paste, amatol, TNT and up).
#define AIRCRAFT_BOMB_RACK_SLOTS 8

// ---- The bomb ----

/obj/item/weapon/aircraft_bomb
	name = "empty aircraft bomb casing"
	desc = "A finned steel casing for an aircraft bomb. Fill it with a high explosive such as TNT or nitroglycerin, then hang it under a wing."
	icon = 'icons/obj/grenade.dmi'
	icon_state = "aircraft_bomb"
	item_state = "bomb"
	w_class = ITEM_SIZE_HUGE
	weight = 25
	flags = NOBLUDGEON
	var/filled = FALSE
	var/tmp/going_off = FALSE
	/// What it is called once filled, and its kind on the stores page.
	var/bomb_name = "aircraft bomb"
	var/bomb_key = "standard"
	/// Units of filler the casing takes.
	var/charge_units = 10
	/// Room it takes on a rack (aircraft_bombs.dm).
	var/store_size = 2
	/// The devastation, heavy, light and flash ranges of its blast.
	var/list/blast = list(1, 2, 4, 3)
	/// Takes an incendiary filler and burns the ground instead of blasting it.
	var/burns = FALSE
	/// Bomblets it scatters instead of one blast.
	var/bomblets = 0
	/// Steers for the pilot's mark.
	var/guided = FALSE

/obj/item/weapon/aircraft_bomb/persistence_runtime_var(key)
	return key == "going_off" || ..()

/obj/item/weapon/aircraft_bomb/filled
	filled = TRUE

/obj/item/weapon/aircraft_bomb/New()
	..()
	update_names()

/// Updates the bomb's name and description depending on whether it is filled.
/obj/item/weapon/aircraft_bomb/proc/update_names()
	if (filled)
		name = bomb_name
		desc = "[burns ? "An incendiary bomb, filled and fused" : "A finned steel bomb, filled and fused"]. Hang it under a wing or in a bomb bay and drop it from the control column. It goes off if a blast reaches it."
	else
		name = initial(name)
		desc = initial(desc)

/obj/item/weapon/aircraft_bomb/examine(mob/user)
	..()
	to_chat(user, filled ? "It is filled and fused." : "It is empty: it takes [charge_units] units of [burns ? "napalm or another incendiary" : "TNT, nitroglycerin or another high explosive"].")
	to_chat(user, "It takes [store_size] of the [AIRCRAFT_RACK_WING] places under a small wing, the [AIRCRAFT_RACK_BIG_WING] under a big one or the [AIRCRAFT_RACK_BAY] in a bomb bay.")

/obj/item/weapon/aircraft_bomb/attackby(obj/item/W, mob/user)
	if (!filled && istype(W, /obj/item/weapon/reagent_containers))
		var/obj/item/weapon/reagent_containers/RG = W
		var/filler = bomb_filler(RG.reagents)
		if (!filler)
			to_chat(user, SPAN_WARNING("The casing takes [charge_units] units of [burns ? "napalm or another incendiary" : "TNT, nitroglycerin or another high explosive"]."))
			return
		if (!explosive_use_allowed(user, src))
			return
		RG.reagents.remove_reagent(filler, charge_units)
		filled = TRUE
		update_names()
		to_chat(user, SPAN_NOTICE("You fill \the [src] with the explosive charge."))
		return
	..()

/// Returns the id of a filler in R that fills this casing, or null when there is none or too little.
/obj/item/weapon/aircraft_bomb/proc/bomb_filler(datum/reagents/R)
	if (!R)
		return null
	for (var/datum/reagent/RG in R.reagent_list)
		if (RG.volume < charge_units)
			continue
		if (burns ? RG.incendiary : RG.blast_strength >= AIRCRAFT_BOMB_MIN_STRENGTH)
			return RG.id
	return null

// Bursts where it lies: a crater's worth on a deck, a breach's worth on a
// hull wall beside it. An empty casing just clangs.
/// Sets off the bomb at its turf. Returns FALSE if it is already going off.
/obj/item/weapon/aircraft_bomb/proc/detonate()
	if (going_off || QDELETED(src))
		return FALSE
	var/turf/T = get_turf(src)
	if (!T)
		return FALSE
	going_off = TRUE
	if (!filled)
		T.visible_message(SPAN_WARNING("\The [src] clangs onto \the [T]."))
		going_off = FALSE
		return FALSE
	T.visible_message(SPAN_DANGER("\The [src] bursts!"))
	// The blast is queued (aircraft_bombs.dm burst()): by the time it goes off
	// the bomb is lifted off the deck so the blast does not find it again.
	burst(T)
	forceMove(null)
	qdel(src)
	return TRUE

// A blast that reaches a filled bomb sets it off: magazines are dangerous.
/obj/item/weapon/aircraft_bomb/ex_act(severity)
	if (filled && severity <= 2)
		detonate()
		return
	..()

// ---- Bomb racks ----

// The carrier magazine's rack: it keeps the bombs in one place, which is also
// where a hit on the magazine finds them.
/obj/structure/shellrack/bombs
	name = "bomb rack"
	desc = "A steel rack for aircraft bombs. A blast that reaches it sets off every filled bomb in it."
	anchored = TRUE
	not_movable = TRUE

/obj/structure/shellrack/bombs/New()
	..()
	storage.storage_slots = AIRCRAFT_BOMB_RACK_SLOTS
	storage.max_storage_space = AIRCRAFT_BOMB_RACK_SLOTS * ITEM_SIZE_HUGE
	storage.can_hold = list(/obj/item/weapon/aircraft_bomb)

/// Returns the aircraft bombs held in the rack.
/obj/structure/shellrack/bombs/proc/bombs()
	. = list()
	if (storage)
		for (var/obj/item/weapon/aircraft_bomb/B in storage.contents)
			. += B

/obj/structure/shellrack/bombs/ex_act(severity)
	if (severity > 2)
		return
	var/turf/T = get_turf(src)
	var/list/stored = bombs()
	var/storey = storey_of(src)
	for (var/obj/item/weapon/aircraft_bomb/B in stored)
		B.forceMove(T)
		// They spill onto the rack's own storey (a magazine below deck).
		if (storey)
			B.loft_item_put_up(storey)
	for (var/obj/item/weapon/aircraft_bomb/B in stored)
		if (!QDELETED(B))
			B.ex_act(severity)
	update_icon()

/obj/structure/shellrack/bombs/update_icon()
	if (storage)
		icon_state = "shellrack[min(storage.contents.len, 16)]"

// ---- Mounting on the airframe ----

// The nose section holds the gun and the wings the bombs; both are found in
// the frames each time, so nothing on the axis has to be saved.
/// Returns the aircraft's nose frame, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/nose_frame()
	for (var/obj/structure/vehicleparts/frame/car/aircraft/nose/center/N in frames())
		return N
	return null

/// Returns the gun fitted in the nose, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/forward_gun()
	var/obj/structure/vehicleparts/frame/N = nose_frame()
	if (!N)
		return null
	for (var/obj/item/weapon/gun/projectile/automatic/G in N)
		return G
	return null

/// Returns the bombs hung on the aircraft's hardpoints.
/obj/structure/vehicleparts/axis/aircraft/proc/bombs()
	. = list()
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in frames())
		if (F.rack_room())
			for (var/obj/item/weapon/aircraft_bomb/B in F)
				. += B

// A hardpoint carries stores under it, as many as its rack has room for: bombs,
// a rocket pod or a missile (air_defence.dm), or a crop duster hopper (green_revolution.dm). Wings are hardpoints, and so are a helicopter's cabin sides.
/// Returns TRUE when this frame can carry hung stores. FALSE by default.
/obj/structure/vehicleparts/frame/car/aircraft/proc/is_hardpoint()
	return FALSE

/obj/structure/vehicleparts/frame/car/aircraft/wing/is_hardpoint()
	return TRUE

/// Returns TRUE when item I is a weapon store an aircraft can carry.
/proc/is_aircraft_store(obj/item/I)
	return istype(I, /obj/item/weapon/aircraft_bomb) || istype(I, /obj/item/aircraft_rocket_pod) || istype(I, /obj/item/guided_missile) || istype(I, /obj/item/crop_duster_hopper)

/// Returns the stores hung on this frame.
/obj/structure/vehicleparts/frame/car/aircraft/proc/hung_stores()
	. = list()
	for (var/obj/item/I in src)
		if (is_aircraft_store(I))
			. += I

// What W fits into on this section, if anything: a store under a hardpoint,
// taken down again with a wrench, or a fitting (air_defence.dm). TRUE when
// it was handled.
/// Handles item W used on the frame by H, such as hanging a store. Returns TRUE when handled.
/obj/structure/vehicleparts/frame/car/aircraft/proc/fitting_attackby(obj/item/W, mob/living/human/H)
	if (!W || !H)
		return FALSE
	if (air_defence_fitting_attackby(W, H))
		return TRUE
	if (bomb_fitting_attackby(W, H))
		return TRUE
	var/room = rack_room()
	if (!room)
		return FALSE
	var/list/hung = hung_stores()
	var/bay = !!bomb_bay_kit()
	if (is_aircraft_store(W))
		if (bay && !istype(W, /obj/item/weapon/aircraft_bomb))
			to_chat(H, SPAN_WARNING("The bomb bay only holds bombs."))
			return TRUE
		var/size = aircraft_store_size(W)
		if (size > room)
			to_chat(H, SPAN_WARNING("\The [W] is too big for \the [src]. It needs a bigger wing or a bomb bay."))
			return TRUE
		if (rack_used() + size > room)
			to_chat(H, SPAN_WARNING("\The [src] already carries \the [hung[1]][hung.len > 1 ? " and [hung.len - 1] more" : ""]: there is no room for \the [W]."))
			return TRUE
		if (!H.drop_from_inventory(W, src))
			return TRUE
		W.forceMove(src)
		H.visible_message(SPAN_NOTICE("[H] hangs \the [W] [bay ? "in the bomb bay" : "under \the [src]"]."), SPAN_NOTICE("You hang \the [W] [bay ? "in the bomb bay" : "under \the [src]"]. Use it from the control column in the air."))
		return TRUE
	if (hung.len && is_tool(W, TOOL_WRENCH))
		var/obj/item/I = hung[1]
		I.forceMove(get_turf(H))
		H.put_in_hands(I)
		H.visible_message(SPAN_NOTICE("[H] takes \the [I] down from \the [src]."), SPAN_NOTICE("You take \the [I] down from \the [src]."))
		return TRUE
	return FALSE

/// Tells user what hangs under this frame or what could be hung there.
/obj/structure/vehicleparts/frame/car/aircraft/proc/hardpoint_examine(mob/user)
	var/list/hung = hung_stores()
	var/bay = !!bomb_bay_kit()
	if (!hung.len)
		to_chat(user, bay ? "Its bomb bay is empty. It has room for [rack_room()] places of bombs." : "Bombs, a rocket pod, a missile or a crop duster hopper could be hung under \the [src].")
		return
	var/list/names = list()
	for (var/obj/item/I in hung)
		names[I.name] += 1
	var/list/words = list()
	for (var/name in names)
		words += names[name] > 1 ? "[names[name]] x [name]" : "\a [name]"
	to_chat(user, "[bay ? "In the bomb bay" : "Under \the [src]"]: [english_list(words)]. [rack_used()] of [rack_room()] places taken.")

// The nose section: a light machine gun bolts in, its magazines go in through
// the section, and a wrench takes it out again.
/obj/structure/vehicleparts/frame/car/aircraft/nose/center/attackby(obj/item/I, mob/living/human/H)
	if (!I || !H || !axis)
		return ..()
	var/obj/structure/vehicleparts/axis/aircraft/A = axis
	var/obj/item/weapon/gun/projectile/automatic/mounted = istype(A) ? A.forward_gun() : null
	if (istype(I, /obj/item/weapon/gun/projectile/automatic) && !istype(I, /obj/item/weapon/gun/projectile/automatic/stationary))
		if (mounted)
			to_chat(H, SPAN_WARNING("\The [mounted] is already mounted in the nose."))
			return
		if (!H.drop_from_inventory(I, src))
			return
		I.forceMove(src)
		var/obj/item/weapon/gun/projectile/automatic/G = I
		G.safetyon = FALSE
		H.visible_message(SPAN_NOTICE("[H] bolts \the [I] into \the [src]."), SPAN_NOTICE("You bolt \the [I] into the nose, safety off. Fire it from the control column with your free hand."))
		return
	if (mounted && istype(I, /obj/item/ammo_magazine))
		mounted.attackby(I, H)
		return
	if (mounted && is_tool(I, TOOL_WRENCH))
		mounted.forceMove(get_turf(H))
		H.put_in_hands(mounted)
		H.visible_message(SPAN_NOTICE("[H] unbolts \the [mounted] from \the [src]."), SPAN_NOTICE("You unbolt \the [mounted] from the nose."))
		return
	return ..()

/obj/structure/vehicleparts/frame/car/aircraft/nose/center/examine(mob/user)
	..()
	var/obj/structure/vehicleparts/axis/aircraft/A = axis
	var/obj/item/weapon/gun/projectile/automatic/G = istype(A) ? A.forward_gun() : null
	if (G)
		to_chat(user, "\A [G] is mounted in the nose, [G.getAmmo()] round\s left.")
	else
		to_chat(user, "A light machine gun could be bolted into the nose.")

// A wing: one store hangs under each, hung by hand and taken down with a wrench.
/obj/structure/vehicleparts/frame/car/aircraft/wing/examine(mob/user)
	..()
	hardpoint_examine(user)

// ---- Firing and bombing ----

// The turf the gun fires from: under the nose on the ground in low flight,
// the nose's own tile on the ground. Null at cruise height.
/// Returns the turf the nose gun fires from, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/gun_turf()
	var/obj/structure/vehicleparts/frame/N = nose_frame()
	var/turf/here = N ? get_turf(N) : null
	if (!here)
		return null
	if (!airborne())
		return here
	if (flight_state == AIRCRAFT_CRUISE)
		return null
	var/ground = ground_z()
	return ground ? locate(here.x, here.y, ground) : null

// Fires the forward gun along the heading. Returns null when it fired, else
// why not.
/// Fires the nose gun for user. Returns a refusal message when it cannot fire.
/obj/structure/vehicleparts/axis/aircraft/proc/fire_guns(mob/living/user)
	var/obj/item/weapon/gun/projectile/automatic/G = forward_gun()
	if (!G)
		return "There is no gun in the nose."
	if (flight_state == AIRCRAFT_CRUISE)
		return "Too high to strafe: descend to low flight first."
	var/turf/from = gun_turf()
	if (!from)
		return "There is nothing below to fire at."
	var/turf/target = from
	for (var/i = 1, i <= AIRCRAFT_GUN_RANGE, i++)
		var/turf/next = get_step(target, dir)
		if (!next)
			break
		target = next
	if (target == from)
		return "The nose points at the edge of the world."
	if (!G.getAmmo())
		return "\The [G] is empty: load a magazine through the nose section."
	var/obj/structure/vehicleparts/frame/N = nose_frame()
	G.forceMove(from)
	G.dir = dir
	G.recoil = 1
	G.Fire(target, user)
	G.forceMove(N)
	return null

// Lets bombs go the way the release is set (bomb_release, aircraft_bombs.dm).
// Returns null when at least one fell, else why not.
/// Drops hung bombs for user. Returns a refusal message when it cannot.
/obj/structure/vehicleparts/axis/aircraft/proc/drop_bomb(mob/living/user)
	var/list/hung = bombs()
	if (!hung.len)
		return "There are no bombs aboard."
	if (!airborne())
		return "Drop bombs from the air, not the ground."
	if (bomb_train_left > 0)
		bomb_train_left = 0
		return "You stop the train."
	if (!next_bomb())
		return "There are no bombs of that kind left. Choose another."
	var/count = 1
	switch (bomb_release)
		if ("pair")
			count = 2
		if ("salvo")
			count = hung.len
	var/turf/first = null
	var/dropped = 0
	for (var/i in 1 to count)
		// A salvo falls in a stick along her heading, a tile between bombs.
		var/turf/T = release_bomb(user, i - 1)
		if (!T)
			break
		if (!first)
			first = T
		dropped++
	if (!dropped)
		return "There is no ground below to bomb."
	if (bomb_release == "train")
		bomb_train_left = min(AIRCRAFT_BOMB_TRAIN, hung.len) - 1
	visible_message(SPAN_WARNING("[dropped > 1 ? "[dropped] bombs fall" : "A bomb falls"] away from \the [src]!"))
	if (user)
		to_chat(user, SPAN_NOTICE("[dropped > 1 ? "[dropped] bombs" : "Bomb"] away, toward [first.name] at [first.x], [first.y]."))
	message_admins("[user ? key_name_admin(user) : "Someone"] dropped [dropped] bomb\s from [src] at ([first.x],[first.y],[first.z] - <A HREF='?_src_=holder;adminplayerobservecoodjump=1;X=[first.x];Y=[first.y];Z=[first.z]'>JMP</a>)", user ? key_name(user) : null)
	update_bomb_sight()
	return null

/obj/item/vehicleparts/wheel/modular/aircraft/verb/fire_guns_verb()
	set name = "Fire guns"
	set category = null
	set src in usr
	var/obj/structure/vehicleparts/axis/aircraft/A = flown_aircraft(usr)
	if (!A)
		return
	var/refusal = A.fire_guns(usr)
	if (refusal)
		to_chat(usr, SPAN_WARNING(refusal))

/obj/item/vehicleparts/wheel/modular/aircraft/verb/drop_bomb_verb()
	set name = "Drop bomb"
	set category = null
	set src in usr
	var/obj/structure/vehicleparts/axis/aircraft/A = flown_aircraft(usr)
	if (!A)
		return
	var/refusal = A.drop_bomb(usr)
	if (refusal)
		to_chat(usr, SPAN_WARNING(refusal))

#undef AIRCRAFT_GUN_RANGE
#undef AIRCRAFT_BOMB_MIN_STRENGTH
#undef AIRCRAFT_BOMB_RACK_SLOTS
