// Portable generators (Val 2026-12-14): "small portable generators you can
// carry with you for initial power setup". See docs/power-grid-service.md,
// "Portable generators".
//
// Each comes as an item. Used in hand it is set down on the tile in front,
// where it joins the cable already there or runs out its own short lead, and
// its built-in sockets feed the machines on the tiles around it, the same way
// a power point does. A power strip can plug into those sockets too. Drag it
// onto yourself to pack it up again; its lead goes with it.
//
// Hand-crank dynamo (DC): runs while someone keeps turning it.
// Petrol generator (AC): burns gasoline, about a litre an hour.
// Folding solar kit (DC): daylight under open sky, like a small panel.

#define PORTABLE_CRANK_OUTPUT 1 // kW while cranked
#define PORTABLE_CRANK_TURN 150 // deciseconds of output per turn of the handle
#define PORTABLE_CRANK_BANK 600 // most output a run of turns can store up
#define PORTABLE_PETROL_OUTPUT 5
#define PORTABLE_PETROL_TANK 10 // litres
#define PORTABLE_PETROL_BURN (1 / 3600) // litres a second at work
#define PORTABLE_SOCKET_REACH 1

/obj/structure/civ_generator/var/portable_item_type = null // set on portable kinds: what it packs up into
/obj/structure/civ_generator/var/portable_lead = FALSE // saved: the cable under it is its own lead
/obj/structure/civ_generator/var/tmp/obj/structure/power_point/portable_socket/portable_socket = null // owned

// ---------------------------------------------------------------- the item

/obj/item/portable_generator
	name = "portable generator"
	desc = "A generator small enough to carry. Use it in hand to set it down in front of you."
	icon = 'icons/obj/portable_generators.dmi' // tests/sprites/create_portable_generators.py
	w_class = ITEM_SIZE_LARGE
	flammable = FALSE
	var/deploy_type = null
	var/fuel = 0 // litres of gasoline in the tank (petrol generator only)

/obj/item/portable_generator/examine(mob/user)
	..()
	if (ispath(deploy_type, /obj/structure/civ_generator/portable_petrol))
		to_chat(user, "Its tank holds [round(fuel, 0.1)] of [PORTABLE_PETROL_TANK] litres of gasoline.")

/obj/item/portable_generator/attack_self(mob/user)
	set_down(user)

/// Sets this generator down on the tile in front of user. Returns the deployed generator, or null.
/obj/item/portable_generator/proc/set_down(mob/living/human/user)
	if (!istype(user) || user.incapacitated() || !isturf(user.loc) || !ispath(deploy_type, /obj/structure/civ_generator))
		return null
	var/turf/T = get_step(user, user.dir)
	if (!portable_generator_room(T, user))
		to_chat(user, SPAN_WARNING("There's no room to set \the [src] down there."))
		return null
	if (!do_after(user, 20, T))
		return null
	if (QDELETED(src) || !user.item_is_in_hands(src) || !portable_generator_room(T, user))
		return null
	user.remove_from_mob(src)
	var/obj/structure/civ_generator/G = new deploy_type(T)
	G.dir = user.dir
	G.portable_unpack_from(src)
	qdel(src)
	var/joined = G.portable_set_up(user)
	user.visible_message("[user] sets down \a [G].", "You set down \the [G][joined ? " and plug it into the cable there" : ", running out its lead"]. [G.portable_use_hint()]")
	return G

/// Returns TRUE when a portable generator can stand on turf T, next to user.
/proc/portable_generator_room(turf/T, mob/user)
	if (!T || T.density || T.z != user.z || get_dist(T, user) > 1)
		return FALSE
	for (var/obj/O in storey_contents(T, user))
		if (O.density && !istype(O, /obj/structure/cable))
			return FALSE
		if (istype(O, /obj/structure/civ_generator) || istype(O, /obj/structure/power_point))
			return FALSE
	return TRUE

/obj/item/portable_generator/hand_crank
	name = "hand-crank generator"
	desc = "A small dynamo in an iron-bound box, with a folding crank. Use it in hand to set it down in front of you, then turn the handle: it gives a little direct current for as long as someone keeps cranking."
	icon_state = "crank_item"
	slot_flags = SLOT_BACK
	deploy_type = /obj/structure/civ_generator/portable_crank

/obj/item/portable_generator/petrol
	name = "portable petrol generator"
	desc = "A small gasoline engine and alternator in a tubular frame with a carry handle. Fill it with gasoline, use it in hand to set it down in front of you and pull the cord: it gives alternating current for about ten hours on a full tank."
	icon_state = "petrol_item"
	w_class = ITEM_SIZE_HUGE
	deploy_type = /obj/structure/civ_generator/portable_petrol

/obj/item/portable_generator/petrol/attackby(obj/item/W, mob/user)
	if (portable_petrol_fill(W, user, src))
		return
	return ..()

/obj/item/portable_generator/solar
	name = "folding solar kit"
	desc = "Three solar modules that fold shut like a briefcase, with a small controller and sockets. Use it in hand to unfold it in front of you, out of doors: it gives a little direct current in daylight."
	icon_state = "solar_item"
	slot_flags = SLOT_BACK
	deploy_type = /obj/structure/civ_generator/solar/folding

/// Pours gasoline from container W into the tank of holder (an item or a generator) for user. Returns TRUE when it took the click.
/proc/portable_petrol_fill(obj/item/W, mob/user, datum/holder)
	if (!istype(W, /obj/item/weapon/reagent_containers) || !W.reagents)
		return FALSE
	var/fuel = holder.vars["fuel"]
	var/room = PORTABLE_PETROL_TANK - fuel
	var/have = W.reagents.get_reagent_amount("gasoline")
	if (have <= 0)
		to_chat(user, SPAN_WARNING("It runs on gasoline."))
		return TRUE
	if (room <= 0.05)
		to_chat(user, "The tank is full.")
		return TRUE
	var/poured = min(room, have)
	W.reagents.remove_reagent("gasoline", poured)
	holder.vars["fuel"] = fuel + poured
	to_chat(user, SPAN_NOTICE("You pour [round(poured, 0.1)] litres of gasoline into the tank."))
	return TRUE

// ---------------------------------------------------------------- shared generator side

/// Takes what the packed-up item I carried, such as fuel. Overridden by kinds that keep something.
/obj/structure/civ_generator/proc/portable_unpack_from(obj/item/portable_generator/I)
	return

/// Puts what this generator keeps, such as fuel, into the item I it packs into.
/obj/structure/civ_generator/proc/portable_pack_into(obj/item/portable_generator/I)
	return

/// One line telling a player how to work this portable generator.
/obj/structure/civ_generator/proc/portable_use_hint()
	return "Click it to switch it on."

/// Stands the generator on its tile: joins the cable there or lays its own lead, then opens its sockets. Returns TRUE when it joined a cable already there.
/obj/structure/civ_generator/proc/portable_set_up(mob/user)
	anchored = TRUE
	var/turf/T = loc
	if (!isturf(T))
		return FALSE
	var/joined = TRUE
	var/obj/structure/cable/CB = restored_port_cable(src, TRUE)
	if (!CB)
		joined = FALSE
		CB = portable_lay_lead(user)
		if (!CB)
			return FALSE
	SET_LAZY(powersource, CB)
	CB.connections |= src
	portable_open_socket()
	CB.rebuild_supply()
	portable_socket?.serve_nearby()
	return joined

/// Lays this generator's own short lead on its tile and returns it.
/obj/structure/civ_generator/proc/portable_lay_lead(mob/user)
	var/turf/T = loc
	var/obj/structure/vehicleparts/frame/mount = modular_wiring_frame(T)
	var/storey = storey_of(src)
	var/end_a = (dir == NORTH || dir == SOUTH) ? NORTH : EAST
	var/end_b = cable_reverse_dir(end_a)
	if (!cable_endpoints_available(T, end_a, end_b, mount, storey))
		end_a = turn(end_a, 90)
		end_b = cable_reverse_dir(end_a)
		if (!cable_endpoints_available(T, end_a, end_b, mount, storey))
			return null
	var/obj/structure/cable/C = new /obj/structure/cable(T)
	if (storey && C.storey_fitting != storey)
		C.storey_fitting_put(storey)
	SET_LAZY_ON(C, wiring_frame, mount)
	C.set_cable_shape(end_a, end_b)
	C.link_end_neighbors(user, FALSE)
	portable_lead = TRUE
	return C

/// Opens the generator's built-in sockets on its tile.
/obj/structure/civ_generator/proc/portable_open_socket()
	if (!portable_socket || QDELETED(portable_socket))
		portable_socket = storey_locate(/obj/structure/power_point/portable_socket, loc, src)
	if (!portable_socket)
		portable_socket = new /obj/structure/power_point/portable_socket(loc)
	var/obj/structure/power_point/portable_socket/S = portable_socket
	S.owner = src
	S.anchored = TRUE
	var/storey = storey_of(src)
	if (storey_of(S) != storey)
		S.storey_fitting_put(storey)
	SET_LAZY_ON(S, powersource, powersource)
	S.attach_cable()

/// Closes the sockets: the machines on them lose this generator.
/obj/structure/civ_generator/proc/portable_close_socket()
	for (var/obj/structure/power_point/portable_socket/S in storey_contents(loc, src))
		if (!S.owner || S.owner == src)
			S.owner = null
			qdel(S)
	portable_socket = null

/// Packs the generator back up into its item for user, taking its lead with it.
/obj/structure/civ_generator/proc/portable_pack_up(mob/living/human/user)
	if (!portable_item_type || QDELETED(src))
		return
	var/obj/structure/cable/lead = portable_lead ? powersource : null
	portable_close_socket()
	disconnect_generation()
	if (lead && !QDELETED(lead) && lead.loc == loc)
		qdel(lead)
	portable_lead = FALSE
	var/obj/item/portable_generator/I = new portable_item_type(get_turf(src))
	portable_pack_into(I)
	user.visible_message("[user] packs up \the [src].", "You pack up \the [src][lead ? " and coil its lead" : ""].")
	user.put_in_hands(I)
	qdel(src)

/// Handles a drag of the generator onto user: packs it up. Returns TRUE when it did.
/obj/structure/civ_generator/proc/portable_drag_to(atom/over)
	var/mob/living/human/H = usr
	if (!portable_item_type || over != H || !istype(H) || H.incapacitated() || !H.can_use_hands() || !Adjacent(H))
		return FALSE
	if (!do_after(H, 20, src))
		return TRUE
	if (!QDELETED(src) && Adjacent(H))
		portable_pack_up(H)
	return TRUE

/// Shared examine lines for portable generators.
/obj/structure/civ_generator/proc/portable_examine(mob/user)
	to_chat(user, "[portable_use_hint()] Its sockets feed machines on the tiles around it. Drag it onto yourself to pack it up.")

/// After a load, finds the sockets again.
/obj/structure/civ_generator/proc/portable_after_load()
	addtimer(CALLBACK(src, PROC_REF(portable_relink_socket)), 10)

/// Rejoins the sockets on this tile after a load.
/obj/structure/civ_generator/proc/portable_relink_socket()
	if (QDELETED(src) || !anchored || !isturf(loc))
		return
	if (!powersource)
		SET_LAZY(powersource, restored_port_cable(src))
	if (!powersource)
		return
	portable_open_socket()
	powersource.rebuild_supply()
	portable_socket?.serve_nearby()

/// Removes the sockets when the generator itself goes.
/obj/structure/civ_generator/proc/portable_gone()
	if (portable_item_type && isturf(loc))
		portable_close_socket()

// ---------------------------------------------------------------- sockets

// The built-in sockets: a power point on the generator's tile, fed by the
// generator's cable, reaching only the tiles next to it. It is not drawn,
// can't be clicked, and goes with its generator.
/obj/structure/power_point/portable_socket
	name = "generator sockets"
	desc = "The sockets of a portable generator."
	icon = null
	mouse_opacity = 0
	density = FALSE
	anchored = TRUE
	not_movable = TRUE
	not_disassemblable = TRUE
	reach = PORTABLE_SOCKET_REACH
	var/tmp/obj/structure/civ_generator/owner = null // holder

/obj/structure/power_point/portable_socket/in_service()
	return owner && !QDELETED(owner) && owner.loc == loc && ..()

/obj/structure/power_point/portable_socket/attackby(obj/item/W, mob/user)
	return

/obj/structure/power_point/portable_socket/attack_hand(mob/user)
	return

/obj/structure/power_point/portable_socket/after_load()
	..()
	// Its generator finds it again shortly; one that never does is gone.
	addtimer(CALLBACK(src, PROC_REF(drop_if_orphaned)), 50)

/// Deletes these sockets when no generator came back for them.
/obj/structure/power_point/portable_socket/proc/drop_if_orphaned()
	if (!QDELETED(src) && (!owner || QDELETED(owner) || owner.loc != loc))
		qdel(src)

// ---------------------------------------------------------------- hand crank

/obj/structure/civ_generator/portable_crank
	name = "hand-crank generator"
	desc = "A small dynamo in an iron-bound box. Turn the handle and it gives a little direct current for as long as someone keeps cranking."
	icon = 'icons/obj/portable_generators.dmi'
	icon_state = "crank"
	min_age = 5
	power_current = POWER_DC
	flammable = FALSE
	portable_item_type = /obj/item/portable_generator/hand_crank
	var/tmp/cranked_until = 0

/obj/structure/civ_generator/portable_crank/portable_use_hint()
	return "Click it to turn the handle."

/obj/structure/civ_generator/portable_crank/rated_output()
	return world.time < cranked_until ? PORTABLE_CRANK_OUTPUT : 0

/obj/structure/civ_generator/portable_crank/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.incapacitated() || !Adjacent(H))
		return
	if (!registered || !connected() || !operating_era_allowed())
		return ..()
	to_chat(H, "You start turning the handle.")
	while (do_after(H, 30, src))
		if (QDELETED(src) || !connected())
			return
		enabled = TRUE
		cranked_until = min(world.time + PORTABLE_CRANK_BANK, max(world.time, cranked_until) + PORTABLE_CRANK_TURN)
		H.nutrition = max(0, H.nutrition - 1)
		update_icon()
		if (cranked_until >= world.time + PORTABLE_CRANK_BANK)
			to_chat(H, "The dynamo is spinning as fast as it goes; you can let go for a minute.")
			return

/obj/structure/civ_generator/portable_crank/update_icon()
	icon_state = (enabled && world.time < cranked_until) ? "crank_on" : "crank"

/obj/structure/civ_generator/portable_crank/settle_generation()
	..()
	update_icon()

/obj/structure/civ_generator/portable_crank/stop_generation()
	..()
	update_icon()

/obj/structure/civ_generator/portable_crank/examine(mob/user)
	..()
	portable_examine(user)

/obj/structure/civ_generator/portable_crank/MouseDrop(over_object, src_location, over_location)
	if (portable_drag_to(over_object))
		return
	..()

/obj/structure/civ_generator/portable_crank/after_load()
	..()
	portable_after_load()

/obj/structure/civ_generator/portable_crank/Destroy()
	portable_gone()
	return ..()

// ---------------------------------------------------------------- petrol

/obj/structure/civ_generator/portable_petrol
	name = "portable petrol generator"
	desc = "A small gasoline engine and alternator in a tubular frame. It gives alternating current, about a litre of gasoline an hour."
	icon = 'icons/obj/portable_generators.dmi'
	icon_state = "petrol"
	min_age = 6
	power_current = POWER_AC
	flammable = FALSE
	portable_item_type = /obj/item/portable_generator/petrol
	var/fuel = 0 // litres of gasoline

/obj/structure/civ_generator/portable_petrol/portable_use_hint()
	return "Fill it with gasoline and click it to pull the cord."

/obj/structure/civ_generator/portable_petrol/portable_unpack_from(obj/item/portable_generator/petrol/I)
	fuel = I.fuel
	if (istype(I))
		condition = I.condition

/obj/structure/civ_generator/portable_petrol/portable_pack_into(obj/item/portable_generator/petrol/I)
	I.fuel = fuel
	if (istype(I))
		I.condition = condition

/obj/structure/civ_generator/portable_petrol/rated_output()
	return fuel > 0 ? PORTABLE_PETROL_OUTPUT : 0

/obj/structure/civ_generator/portable_petrol/settle_generation()
	var/fresh = output_epoch != round(world.time / 10)
	..()
	if (fresh && output_power > 0)
		fuel = max(0, fuel - PORTABLE_PETROL_BURN)
	update_icon()

/obj/structure/civ_generator/portable_petrol/stop_generation()
	..()
	update_icon()

/obj/structure/civ_generator/portable_petrol/update_icon()
	icon_state = (enabled && fuel > 0) ? "petrol_on" : "petrol"

/obj/structure/civ_generator/portable_petrol/attack_hand(mob/user)
	var/was = enabled
	var/problem = outbreak_start_problem(user) // outbreak/generators.dm
	if (problem)
		to_chat(user, SPAN_WARNING(problem))
		return
	if (!outbreak_toggle(user))
		..()
	if (!was && enabled)
		playsound(loc, 'sound/machines/gasoline_starting.ogg', 50, TRUE)
		if (fuel <= 0)
			to_chat(user, SPAN_WARNING("The engine coughs and dies: the tank is empty."))
	outbreak_switched()
	update_icon()

/obj/structure/civ_generator/portable_petrol/attackby(obj/item/W, mob/user)
	if (outbreak_mend(W, user))
		return
	if (portable_petrol_fill(W, user, src))
		update_icon()
		return
	return ..()

/obj/structure/civ_generator/portable_petrol/examine(mob/user)
	..()
	to_chat(user, "Its tank holds [round(fuel, 0.1)] of [PORTABLE_PETROL_TANK] litres of gasoline.")
	outbreak_words(user)
	portable_examine(user)

/obj/structure/civ_generator/portable_petrol/MouseDrop(over_object, src_location, over_location)
	if (portable_drag_to(over_object))
		return
	..()

/obj/structure/civ_generator/portable_petrol/after_load()
	..()
	portable_after_load()

/obj/structure/civ_generator/portable_petrol/Destroy()
	portable_gone()
	return ..()

// ---------------------------------------------------------------- folding solar

/obj/structure/civ_generator/solar/folding
	name = "folding solar kit"
	desc = "Three hinged solar modules on a kickstand, with a small controller and sockets. Out of doors it gives a little direct current in daylight; nothing at night."
	icon = 'icons/obj/portable_generators.dmi'
	icon_state = "solar"
	density = FALSE
	min_age = 8
	peak_output = 3
	flammable = FALSE
	portable_item_type = /obj/item/portable_generator/solar

/obj/structure/civ_generator/solar/folding/update_icon()
	icon_state = (enabled && output_power > 0) ? "solar_on" : "solar"

/obj/structure/civ_generator/solar/folding/settle_generation()
	..()
	update_icon()

/obj/structure/civ_generator/solar/folding/stop_generation()
	..()
	update_icon()

/obj/structure/civ_generator/solar/folding/examine(mob/user)
	..()
	portable_examine(user)

/obj/structure/civ_generator/solar/folding/MouseDrop(over_object, src_location, over_location)
	if (portable_drag_to(over_object))
		return
	..()

/obj/structure/civ_generator/solar/folding/after_load()
	..()
	update_icon()
	portable_after_load()

/obj/structure/civ_generator/solar/folding/Destroy()
	portable_gone()
	return ..()

/obj/structure/civ_generator/solar/folding/attack_hand(mob/user)
	..()
	update_icon()

#undef PORTABLE_CRANK_OUTPUT
#undef PORTABLE_CRANK_TURN
#undef PORTABLE_CRANK_BANK
#undef PORTABLE_PETROL_OUTPUT
#undef PORTABLE_PETROL_TANK
#undef PORTABLE_PETROL_BURN
#undef PORTABLE_SOCKET_REACH
