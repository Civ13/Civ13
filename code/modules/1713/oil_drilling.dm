// Drilling for land oil (Val, 2026-12-06; plan PR 3). A cable-tool derrick
// bores into the ground under it. When the bore is done:
//
// - over a live field (land_oil_fields.dm) it strikes oil and leaves a wellhead,
//   which is a spring for every purpose: a wooden oil well builds on it and
//   draws on the field, and buckets fill from it;
// - over no field it is a dry hole, and the crew moves on.
//
// A rich field gushes when struck: oil sprays round the wellhead for a minute,
// is lost from the field, and catches fire if a flame is near.
//
// Work: someone works the derrick's spring pole by hand. A prime mover driving
// it (mechanical_power.dm) makes each stroke bore further, like any driven
// workshop machine. Progress is saved; nothing ticks while nobody works.

#define DERRICK_STROKE 50 // a stroke of the spring pole, in deciseconds
#define DERRICK_BORE 1800 // seconds of hand work to strike oil (old bores begun before reservoirs had depth)
#define DERRICK_BORE_PER_STOREY 150 // seconds of hand work to bore one storey deeper
#define GUSHER_TIME 600
#define GUSHER_LOSS 1000

/obj/structure/oil_derrick
	name = "cable-tool derrick"
	desc = "A timber derrick that bores for oil by dropping a heavy bit on a rope, over and over. Work its spring pole, or drive it with a prime mover, until it strikes oil or proves the ground dry."
	icon = 'icons/obj/oil_drilling.dmi'
	icon_state = "cable_derrick"
	anchored = TRUE
	density = TRUE
	flammable = TRUE
	not_movable = TRUE
	not_disassemblable = FALSE
	var/bore = 0 // seconds of work done
	var/bore_needed = DERRICK_BORE
	var/stroke_gain = 5 // seconds of bore per stroke at hand speed
	var/reach = 12 // storeys down this rig can bore (land_oil_cell_depth)
	var/bore_depth = 0 // storeys down this bore aims for, set at its first stroke; 0 on old bores
	var/working_state = "cable_derrick_working"
	var/tmp/working = FALSE

/obj/structure/oil_derrick/examine(mob/user, distance = -1)
	. = ..()
	if (bore >= bore_needed)
		to_chat(user, SPAN_NOTICE("The bore is finished. Take the derrick down and set it up elsewhere."))
	else if (bore_depth)
		to_chat(user, SPAN_NOTICE("The bore is about [round(bore / DERRICK_BORE_PER_STOREY, 1)] storeys down."))
	else
		to_chat(user, SPAN_NOTICE("The bore is about [round(bore * 100 / bore_needed)]% of the way down."))
	to_chat(user, SPAN_NOTICE("It can bore about [reach] storeys down."))

// Why the derrick cannot bore here, or null.
/// Returns the reason the derrick cannot bore at its tile, or null when it can.
/obj/structure/oil_derrick/proc/bore_refusal()
	var/turf/T = loc
	if (!isturf(T))
		return "The derrick must stand on the ground."
	if (!land_oil_enabled())
		return "The springs of this land never run dry. There is no need to drill."
	if (land_oil_ground_class(T) <= 0)
		return "The derrick needs open natural ground under it."
	if ((storey_locate_at(/obj/structure/oil_spring, T, 0)) || (storey_locate_at(/obj/structure/gas_works/gas_wellhead, T, 0)))
		return "There is already a spring or wellhead here."
	if (bore >= bore_needed)
		return "The bore is finished. Take the derrick down and set it up elsewhere."
	return null

/obj/structure/oil_derrick/attack_hand(mob/living/human/H)
	if (!istype(H))
		return ..()
	var/refusal = bore_refusal()
	if (refusal)
		to_chat(H, SPAN_WARNING(refusal))
		return
	if (working)
		to_chat(H, SPAN_WARNING("Someone is already working \the [src]."))
		return
	working = TRUE
	icon_state = working_state
	H.visible_message(SPAN_NOTICE("[H] starts working \the [src]."), SPAN_NOTICE("You start working \the [src]. Keep at it to bore deeper."))
	if (!bore)
		bore_aim()
	while (do_after(H, DERRICK_STROKE, src))
		if (QDELETED(src) || bore_refusal())
			break
		bore += stroke_gain / max(0.2, mechanical_drive_factor(src)) // mechanical_power.dm
		if (bore >= bore_needed)
			finish_bore(H)
			break
	working = FALSE
	if (!QDELETED(src))
		icon_state = initial(icon_state)

// A new bore goes down to the field under it, or as deep as the rig reaches
// when there is none or it lies deeper (land_oil_fields.dm). With no field in
// reach it goes down to the shallowest gas pocket instead (natural_gas_wells.dm).
/// Sets how deep this bore goes and the work that takes.
/obj/structure/oil_derrick/proc/bore_aim()
	var/depth = isturf(loc) ? land_oil_depth_at(loc) : 0
	if ((!depth || depth > reach) && isturf(loc))
		var/gas = rock_gas_depth_at(loc, reach)
		if (gas)
			depth = gas
	bore_depth = depth ? min(depth, reach) : reach
	bore_needed = bore_depth * DERRICK_BORE_PER_STOREY

/// Ends the bore: strikes oil and leaves a wellhead, or reports a dry hole.
/obj/structure/oil_derrick/proc/finish_bore(mob/H)
	bore = bore_needed
	var/turf/T = loc
	var/richness = land_oil_richness_at(T)
	if (!richness)
		if (!strike_gas())
			visible_message(SPAN_WARNING("\The [src]'s bit comes up dry. There is no oil under this ground."))
		return
	if (bore_depth && land_oil_depth_at(T) > bore_depth)
		if (strike_gas())
			return
		visible_message(SPAN_WARNING("\The [src]'s bit comes up dry from [bore_depth] storeys down, as deep as it can bore, but the cuttings smell of oil. Something lies deeper: a rig that bores deeper may reach it."))
		return
	var/obj/structure/oil_spring/wellhead/W = new(T)
	visible_message(SPAN_NOTICE("\The [src] strikes oil! A wellhead now caps the bore. Take the derrick down and build an oil well on it."))
	if (richness >= 3 && gusher_risk())
		W.gush()

/// Returns TRUE when a strike here would gush. Overridden by rigs that case the bore.
/obj/structure/oil_derrick/proc/gusher_risk()
	return TRUE

/obj/structure/oil_derrick/get_saved_vars()
	var/list/saved = ..()
	saved -= "working"
	return saved

// The capped bore a derrick leaves. A spring for wells and buckets, but it
// never claims a field for itself: the field was there when it was drilled.
/obj/structure/oil_spring/wellhead
	name = "wellhead"
	desc = "A capped oil bore with a valve. Build an oil well on it, or open the valve to fill a container."
	icon = 'icons/obj/oil_wellhead.dmi'
	icon_state = "wellhead"
	claims_field = FALSE
	var/tmp/gushing = FALSE

/obj/structure/oil_spring/wellhead/update_icon()
	icon_state = gushing ? "wellhead_gusher" : "wellhead"

/// Makes the wellhead gush oil for a minute, losing oil from the field and catching fire near flames.
/obj/structure/oil_spring/wellhead/proc/gush()
	if (gushing)
		return
	gushing = TRUE
	update_icon()
	visible_message(SPAN_DANGER("Oil gushes out of \the [src] in a black column!"))
	land_oil_draw(get_turf(src), GUSHER_LOSS)
	for (var/turf/T in range(1, src))
		if (!T.density && !(storey_locate_at(/obj/effect/decal/cleanable/blood/oil, T, 0)))
			new /obj/effect/decal/cleanable/blood/oil(T)
	if (gusher_flame_near())
		oil_explode()
	spawn(GUSHER_TIME)
		if (!QDELETED(src))
			gushing = FALSE
			update_icon()
			visible_message(SPAN_NOTICE("\The [src] stops gushing and settles."))

/// Returns TRUE when an open flame or fire is within two tiles of the wellhead.
/obj/structure/oil_spring/wellhead/proc/gusher_flame_near()
	for (var/obj/effect/fire/F in range(2, src))
		return TRUE
	for (var/obj/item/flashlight/torch/L in range(2, src))
		if (L.on)
			return TRUE
	return FALSE

/obj/structure/oil_spring/wellhead/get_saved_vars()
	var/list/saved = ..()
	saved -= "gushing"
	return saved

#undef DERRICK_STROKE
#undef DERRICK_BORE
#undef DERRICK_BORE_PER_STOREY
#undef GUSHER_TIME
#undef GUSHER_LOSS

// Rotary rig (Combustion Engine; plan PR 4): a steel mast that turns the
// drill pipe, boring three times as fast as a cable-tool derrick. A casing
// pipe run down the bore (5 steel sheets) stops a rich strike gushing.
/obj/structure/oil_derrick/rotary
	name = "rotary drilling rig"
	desc = "A steel mast and rotary table that turn a string of drill pipe into the ground. Work its controls, or drive it with a prime mover, until it strikes oil. Fit a casing pipe with steel sheets to keep a rich strike from gushing."
	icon_state = "rotary_rig"
	working_state = "rotary_rig_working"
	flammable = FALSE
	stroke_gain = 15
	reach = 33
	var/cased = FALSE

/obj/structure/oil_derrick/rotary/gusher_risk()
	return !cased

/obj/structure/oil_derrick/rotary/examine(mob/user, distance = -1)
	. = ..()
	to_chat(user, SPAN_NOTICE(cased ? "A casing pipe lines the bore." : "The bore has no casing pipe. Use 5 steel sheets on it to fit one."))

/obj/structure/oil_derrick/rotary/attackby(obj/item/I, mob/user)
	if (istype(I, /obj/item/stack/material/steel) && !cased)
		var/obj/item/stack/material/steel/S = I
		if (S.amount < 5)
			to_chat(user, SPAN_WARNING("You need 5 steel sheets to case the bore."))
			return
		if (!do_after(user, 50, src) || cased || QDELETED(S) || !S.use(5))
			return
		cased = TRUE
		user.visible_message(SPAN_NOTICE("[user] runs a casing pipe down \the [src]'s bore."), SPAN_NOTICE("You case the bore. A rich strike will not gush now."))
		return
	return ..()

// Pump jack (Combustion Engine): a steel pump for a spring or wellhead that
// pumps half as much again as a wooden well, but only on cable power.
/obj/structure/oilwell/pump_jack
	name = "pump jack"
	desc = "A steel nodding pump for a wellhead or spring. It pumps faster than a wooden well, but needs cable power."
	icon = 'icons/obj/oil_drilling.dmi'
	icon_state = "pump_jack"
	flammable = FALSE
	batch_amount = 30
	powerneeded = 2

/obj/structure/oilwell/pump_jack/pump_batch()
	if (!draw_cable_power())
		icon_state = "pump_jack"
		return
	icon_state = "pump_jack_working"
	..()

/obj/structure/oilwell/pump_jack/stop_extraction()
	..()
	icon_state = "pump_jack"
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)

/obj/structure/oilwell/pump_jack/field_examine_text()
	. = ..()
	// Read-only: the grid must have room for this jack's share, counting what it already holds.
	if (!(powersource && !smart_power_cut() && (src in powersource.connections) && cable_reach(powersource) && powersource.powerflow - powersource.currentflow + (powersource.power_consumers[src] || 0) >= powerneeded))
		. = "[. ? "[.] " : ""]It has no cable power."

// Taken down for steel, not the wooden well's planks.
/obj/structure/oilwell/pump_jack/attackby(obj/item/weapon/W, mob/user)
	if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(user, W)
		return
	if (is_tool(W, TOOL_HAMMER))
		hammer_action(user, W, 270, list("/obj/item/stack/material/steel"), list(10))
		return
	return ..()
