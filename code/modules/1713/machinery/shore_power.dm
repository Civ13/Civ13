// A plug spends a metered slice of station generation and publishes it on the
// vehicle. The two cable components never share edges or storage.
#define SHORE_POWER_RATING 30

/obj/structure/vehicleparts/axis
	var/tmp/obj/structure/civ_generator/shore_port/inlet/shore_inlet

/obj/structure/civ_generator/shore_port
	name = "shore power port"
	icon = 'icons/obj/machines/power.dmi'
	icon_state = "connector"
	min_age = 8
	anchored = FALSE
	density = FALSE
	LAZY_VAR(/obj/structure/vehicleparts/frame, wiring_frame)
	var/tmp/obj/structure/civ_generator/shore_port/peer
	var/tmp/image/shore_tether_image

/obj/structure/civ_generator/shore_port/inlet
	name = "vehicle power inlet"
	desc = "Wrench this inlet onto an assembled vehicle's frame and cable it. Drag a nearby shore outlet onto it while the vehicle is parked. Click either end to unplug."
	var/tmp/obj/structure/vehicleparts/axis/docked_axis

/obj/structure/civ_generator/shore_port/outlet
	name = "shore power outlet"
	density = TRUE
	desc = "Wrench this outlet down beside a parking spot and cable it to a generator's grid. Drag it onto a parked vehicle's power inlet. Click either end to unplug."

/obj/structure/civ_generator/shore_port/outlet/register_generator()
	// The passive outlet never produces output or needs a scheduler slot.
	registered = !retired
	return registered

/obj/structure/civ_generator/shore_port/inlet/rated_output()
	return SHORE_POWER_RATING

/obj/structure/civ_generator/shore_port/modular_cargo_on(obj/structure/vehicleparts/frame/F)
	return !anchored || wiring_frame == F

/obj/structure/civ_generator/shore_port/connected()
	return ..() && powersource.wiring_frame == wiring_frame && powersource.conducts()

/// Returns the assembled vehicle that carries this inlet and its lead.
/obj/structure/civ_generator/shore_port/proc/shore_axis()
	if (!connected() || !wiring_frame || modular_wiring_frame(loc) != wiring_frame)
		return null
	return powersource.mounted_axis()

/// Returns TRUE when this inlet can take power from the given outlet.
/obj/structure/civ_generator/shore_port/proc/can_plug_shore(obj/structure/civ_generator/shore_port/outlet/O)
	if (!istype(src, /obj/structure/civ_generator/shore_port/inlet) || QDELETED(O) || !O.connected() || O.wiring_frame || modular_wiring_frame(O.loc))
		return FALSE
	var/obj/structure/vehicleparts/axis/A = shore_axis()
	if (!A || (A.shore_inlet && A.shore_inlet != src) || A.moving || A.currentspeed || A.offset_coast || A.offset_mover?.ox || A.offset_mover?.oy || A.transforming_vehicle || A.ground_edge_asking)
		return FALSE
	if (z != O.z || get_dist(src, O) != 1)
		return FALSE
	var/obj/structure/vehicleparts/axis/aircraft/plane = A
	return !istype(plane) || (!plane.airborne() && !plane.air_crossing_asking)

/// Releases the partner and discards any unused import from this interval.
/obj/structure/civ_generator/shore_port/proc/unplug_shore()
	var/obj/structure/civ_generator/shore_port/P = peer
	if (!P)
		return
	peer = null
	P.peer = null
	update_shore_tether()
	P.update_shore_tether()
	var/obj/structure/civ_generator/shore_port/inlet/I = istype(src, /obj/structure/civ_generator/shore_port/inlet) ? src : P
	if (I.docked_axis?.shore_inlet == I)
		SET_WEAK_ON(I.docked_axis, shore_inlet, null)
	SET_WEAK_ON(I, docked_axis, null)
	I.enabled = FALSE
	I.output_power = 0
	I.output_until = 0
	I.powersource?.rebuild_supply()

// Each plugged port draws its half of the lead, using the cable's half-span
// art, so the two halves meet at the shared tile edge.
/// Shows the lead to the partner port while plugged in and removes it otherwise.
/obj/structure/civ_generator/shore_port/proc/update_shore_tether()
	if (shore_tether_image)
		overlays -= shore_tether_image
		shore_tether_image = null
	if (!peer || QDELETED(peer) || !isturf(loc) || !isturf(peer.loc) || peer.z != z || storey_blocks(src, peer) || get_dist(src, peer) != 1)
		return
	shore_tether_image = image('icons/obj/machines/cables.dmi', "0-[get_dir(src, peer)]")
	shore_tether_image.color = "#303030"
	shore_tether_image.appearance_flags = RESET_COLOR
	shore_tether_image.mouse_opacity = 0
	overlays += shore_tether_image

/obj/structure/civ_generator/shore_port/stop_generation()
	unplug_shore()
	return ..()

/obj/structure/civ_generator/shore_port/craft_carried(list/aboard)
	unplug_shore()
	return ..()

/obj/structure/civ_generator/shore_port/forceMove(atom/destination, special_event)
	if (destination != loc)
		unplug_shore()
	return ..()

// A plug never survives a reload (peer is runtime state), so neither does its lead.
/obj/structure/civ_generator/shore_port/persistence_runtime_var(key)
	return key == "overlays" || ..()

/obj/structure/civ_generator/shore_port/after_load()
	..()
	// A stowed inlet cannot use the normal turf lookup. Keep only a lead
	// still recorded by its own frame's cable, and keep the inlet idle.
	if (!powersource && anchored && istype(src, /obj/structure/civ_generator/shore_port/inlet) && istype(loc, /obj/structure/boathouse_stored_tile) && wiring_frame?.loc == loc)
		for (var/obj/structure/cable/C in storey_contents(loc, src))
			if (C.wiring_frame == wiring_frame && (src in C.connections))
				SET_LAZY(powersource, C)
				break
	if (!powersource || powersource.wiring_frame != wiring_frame)
		disconnect_generation()

/obj/structure/civ_generator/shore_port/map_cable_attach(obj/structure/cable/C)
	if (C.wiring_frame == wiring_frame)
		return ..()

/obj/structure/civ_generator/shore_port/examine(mob/user)
	..()
	to_chat(user, peer ? "Connected to [peer]." : "Unplugged.")

/obj/structure/civ_generator/shore_port/attack_hand(mob/living/human/H)
	if (!istype(H) || H.stat != CONSCIOUS || !H.can_use_hands() || !Adjacent(H))
		return
	if (peer)
		unplug_shore()
		to_chat(H, "You unplug [src].")
	else
		to_chat(H, connected() ? "Drag the shore outlet onto the parked vehicle's inlet to plug it in." : "Fasten and cable this port first.")

/obj/structure/civ_generator/shore_port/attackby(obj/item/W, mob/living/human/H)
	if (!istype(H) || H.stat != CONSCIOUS || !H.can_use_hands() || !H.item_is_in_hands(W) || !Adjacent(H) || !isturf(loc))
		return
	if (is_tool(W, TOOL_WRENCH))
		if (anchored)
			disconnect_generation()
			SET_LAZY(wiring_frame, null)
			anchored = FALSE
			to_chat(H, "You unfasten [src].")
			return
		var/obj/structure/vehicleparts/frame/F = modular_wiring_frame(loc)
		if (!!F != istype(src, /obj/structure/civ_generator/shore_port/inlet))
			to_chat(H, F ? "Fasten the outlet on shore." : "Fasten the inlet to an assembled vehicle.")
			return
		SET_LAZY(wiring_frame, F)
		anchored = TRUE
		to_chat(H, "You fasten [src].")
		return
	if (istype(W, /obj/item/stack/cable_coil))
		if (!anchored || powersource || wiring_frame != modular_wiring_frame(loc))
			return
		// The same local lead may already be on the tile after reinstalling.
		SET_LAZY(powersource, restored_port_cable(src))
		if (powersource)
			powersource.rebuild_supply()
			to_chat(H, "You connect [src] to the cable.")
			return
	return ..()

/obj/structure/civ_generator/shore_port/inlet/MouseDrop_T(atom/dropping, mob/living/human/H)
	var/obj/structure/civ_generator/shore_port/outlet/O = dropping
	if (!istype(O) || !istype(H) || H.stat != CONSCIOUS || !H.can_use_hands() || !O.CanMouseDrop(src, H))
		return
	if (peer || O.peer || !map || (!persistence_era_gate_waived() && map.ordinal_age < min_age) || !can_plug_shore(O))
		to_chat(H, "Use two free, cabled ports next to one another while the vehicle is parked.")
		return
	peer = O
	O.peer = src
	SET_WEAK(docked_axis, shore_axis())
	SET_WEAK_ON(docked_axis, shore_inlet, src)
	enabled = TRUE
	update_shore_tether()
	O.update_shore_tether()
	settle_generation()
	to_chat(H, "You plug in [src].[available_output() ? "" : " The outlet is waiting for available generation."]")

/obj/structure/civ_generator/shore_port/inlet/settle_generation()
	if (!peer)
		return
	if (peer.peer != src || !can_plug_shore(peer))
		unplug_shore()
		return
	var/epoch = round(world.time / 10)
	if (output_epoch == epoch)
		return
	output_epoch = epoch
	charge_power = 0
	// Prepay using the same nonrefundable generation ledger as batteries.
	// Unplugging or plugging another vehicle cannot spend that slice again.
	output_power = peer.powersource.reserve_battery_charge(SHORE_POWER_RATING)
	output_until = (epoch + 2) * 10 // a second's leeway, see /obj/structure/civ_generator/proc/settle_generation()
	peer.powersource.rebuild_supply()
	powersource.rebuild_supply()

/obj/structure/civ_generator/shore_port/inlet/available_output()
	if (!peer || peer.peer != src || !can_plug_shore(peer))
		return 0
	return ..()

#undef SHORE_POWER_RATING
