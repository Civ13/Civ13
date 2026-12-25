// Power strips and plug-in adapters (Val 2026-12-14): "power strips that can
// be turned on and off, and machines that can plug into them having their own
// wall adapters for converting AC/DC as needed, like real appliances do."
// See docs/power-grid-service.md, "Power strips and adapters".
//
// A power strip plugs into a power point (a wall outlet, pole or
// distribution transformer) within that point's reach and feeds the machines
// on the tiles around it from the point's cable. Its switch cuts them all at
// once. A secured strip claims the machines beside it, so switched off they
// stay off instead of falling back to the outlet. Strips never plug into
// other strips. With no strip in the world nothing changes.
//
// Appliances run on AC, DC or either (power_current_need). Nearly all run on
// either, and those keep working as before. A plug-in adapter used on one
// that runs on one kind only lets it run on the other too, drawing a tenth
// more while it does (cable_power_need, power_current.dm).

#define POWER_STRIP_REACH 1

/obj/structure/power_point/power_strip
	name = "power strip"
	desc = "A strip of sockets on a short cord, with a switch. Set it down within reach of a wall outlet and secure it with a wrench: machines on the tiles around it plug into it, and its switch turns them all on or off at once. Click it to work the switch."
	icon = 'icons/obj/power_distribution.dmi'
	icon_state = "power_strip"
	base_state = "power_strip"
	density = FALSE
	layer = 2.95
	reach = POWER_STRIP_REACH
	var/switched_on = TRUE // saved
	var/tmp/obj/structure/power_point/feed = null

/obj/structure/power_point/power_strip/update_icon()
	if (!switched_on)
		icon_state = "power_strip_off"
	else
		icon_state = live_power() ? "power_strip_live" : "power_strip"

/// Returns TRUE when power point P can feed this strip: secured on cable, not a strip, in reach with a clear line, and on a tier machines can use.
/obj/structure/power_point/power_strip/proc/feed_ok(obj/structure/power_point/P)
	if (!P || QDELETED(P) || istype(P, /obj/structure/power_point/power_strip) || !P.in_service())
		return FALSE
	if (P.z != z || storey_blocks(P, src) || get_dist(P, src) > P.reach || !P.line_clear(src))
		return FALSE
	return P.powersource.voltage_tier == POWER_TIER_LV || P.steps_down_from(P.powersource.voltage_tier)

/// Finds the nearest power point that can feed this strip and takes its cable. Returns TRUE when fed.
/obj/structure/power_point/power_strip/proc/find_feed()
	if (!feed_ok(feed))
		SET_WEAK(feed, null)
		var/best_dist = 0
		for (var/obj/structure/power_point/P in power_points)
			if (P.z != z)
				continue
			var/distance = get_dist(P, src)
			if (feed && distance >= best_dist)
				continue
			if (feed_ok(P))
				SET_WEAK(feed, P)
				best_dist = distance
	SET_LAZY(powersource, feed ? feed.powersource : null)
	return feed ? TRUE : FALSE

// Kept cheap: only the remembered outlet is checked here. find_feed() looks
// for a new one when the strip is secured, switched on or checked by hand.
/obj/structure/power_point/power_strip/in_service()
	if (QDELETED(src) || !registered || !anchored || !isturf(loc) || !switched_on || !feed_ok(feed))
		return FALSE
	if (powersource != feed.powersource)
		SET_LAZY(powersource, feed.powersource)
	return TRUE

/obj/structure/power_point/power_strip/attach_cable()
	if (!anchored || !isturf(loc))
		return FALSE
	find_feed()
	update_icon()
	return TRUE

/obj/structure/power_point/power_strip/detach_cable()
	var/list/previous = served.Copy()
	release_all()
	SET_WEAK(feed, null)
	SET_LAZY(powersource, null)
	update_icon()
	for (var/obj/O in previous)
		if (!QDELETED(O) && !O.power_point && !O.powersource)
			O.power_point_moved()

/obj/structure/power_point/power_strip/after_load()
	..()
	// A strip never stands on a cable of its own: drop any the base load took.
	release_all()
	if (powersource)
		powersource.connections -= src
	SET_WEAK(feed, null)
	SET_LAZY(powersource, null)
	update_icon()
	// Outlets come back on load too; plug in once they have.
	addtimer(CALLBACK(src, PROC_REF(plug_in_after_load)), 10)

/// Plugs a loaded strip back into its outlet.
/obj/structure/power_point/power_strip/proc/plug_in_after_load()
	if (QDELETED(src))
		return
	if (anchored && isturf(loc) && switched_on && find_feed())
		serve_nearby()
	update_icon()

/obj/structure/power_point/power_strip/attackby(obj/item/W, mob/user)
	var/mob/living/human/H = user
	if (!is_tool(W, TOOL_WRENCH))
		if (istype(W, /obj/item/stack/cable_coil))
			to_chat(user, "It plugs into a wall outlet: set it down within reach of one.")
			return
		return ..()
	if (!istype(H) || H.stat != CONSCIOUS || !within_reach(H, src))
		return
	playsound(loc, 'sound/items/Ratchet.ogg', 100, TRUE)
	if (anchored)
		detach_cable()
		anchored = FALSE
		to_chat(user, "You unplug \the [src]; the machines on it lose power.")
		return
	if (!isturf(loc))
		return
	anchored = TRUE
	attach_cable()
	release_claimed()
	if (!feed)
		to_chat(user, "You set \the [src] down, but no wall outlet is in reach of it.")
		return
	var/count = switched_on ? serve_nearby() : 0
	to_chat(user, "You plug \the [src] into \the [feed].[count ? " It now feeds [count] machine\s." : ""]")

/obj/structure/power_point/power_strip/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.incapacitated() || !within_reach(H, src))
		return
	if (!anchored)
		return ..()
	switched_on = !switched_on
	playsound(loc, 'sound/machines/click.ogg', 50, TRUE)
	var/obj/structure/cable/old_cable = feed?.powersource
	if (switched_on)
		find_feed()
		serve_nearby()
	else
		release_all()
	update_icon()
	if (old_cable && !QDELETED(old_cable))
		old_cable.rebuild_supply()
	var/obj/structure/cable/new_cable = feed?.powersource
	if (new_cable && new_cable != old_cable && !QDELETED(new_cable))
		new_cable.rebuild_supply()
	to_chat(H, "You switch \the [src] [switched_on ? "on" : "off"].")

/// Releases machines beside a newly secured strip from other points, so they plug into it.
/obj/structure/power_point/power_strip/proc/release_claimed()
	for (var/obj/O in range(reach, src))
		if (O.power_point && O.power_point != src && power_strip_claims(O, O.power_point))
			var/obj/structure/power_point/P = O.power_point
			P.release(O)

/obj/structure/power_point/power_strip/examine(mob/user)
	. = ..()
	if (!anchored)
		return
	to_chat(user, "It is switched [switched_on ? "on" : "off"].")
	if (switched_on && !feed_ok(feed))
		to_chat(user, SPAN_WARNING("It has no wall outlet in reach to plug into."))

/// Returns the secured power strip beside O that claims it, other than point, or null. Only a strip may serve the machines beside it.
/proc/power_strip_claims(obj/O, obj/structure/power_point/point)
	var/turf/center = get_turf(O)
	if (!center)
		return null
	for (var/turf/T in range(POWER_STRIP_REACH, center))
		for (var/obj/structure/power_point/power_strip/S in T) // any storey: storey_blocks() checks the storey
			if (S != point && S.anchored && S.registered && !QDELETED(S) && !storey_blocks(S, O))
				return S
	return null

// ---------------------------------------------------------------- adapter

/obj/item/power_adapter
	name = "plug-in adapter"
	desc = "A small mains adapter. Use it on an appliance that runs on only one kind of current, such as an electrolysis tank, so it can run on the other kind too. It wastes a tenth of the power while it converts, and stays fitted."
	icon = 'icons/obj/power_distribution.dmi'
	icon_state = "power_adapter"
	w_class = ITEM_SIZE_SMALL
	flammable = FALSE

/// Fits adapter W to appliance A for user. Returns TRUE when it took the click.
/proc/power_adapter_attackby(obj/item/W, atom/A, mob/living/user)
	if (!istype(W, /obj/item/power_adapter) || !isobj(A))
		return FALSE
	var/obj/O = A
	if (O.powerneeded <= 0 && O.power_current_need == POWER_ANY)
		return FALSE
	if (O.power_current_need == POWER_ANY)
		to_chat(user, "\The [O] already runs on either kind of current.")
		return TRUE
	if (O.power_adapter)
		to_chat(user, "\The [O] already has an adapter fitted.")
		return TRUE
	O.power_adapter = TRUE
	qdel(W)
	to_chat(user, "You fit the adapter to \the [O]. It can now run on [power_current_text(POWER_ANY)].")
	var/obj/structure/cable/C = O.powersource
	if (istype(C) && !QDELETED(C))
		C.rebuild_supply()
	return TRUE

#undef POWER_STRIP_REACH
