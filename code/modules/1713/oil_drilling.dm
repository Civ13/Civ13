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
#define DERRICK_BORE 1800 // seconds of hand work to strike oil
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
	var/working_state = "cable_derrick_working"
	var/tmp/working = FALSE

/obj/structure/oil_derrick/examine(mob/user, distance = -1)
	. = ..()
	if (bore >= bore_needed)
		to_chat(user, SPAN_NOTICE("The bore is finished. Take the derrick down and set it up elsewhere."))
	else
		to_chat(user, SPAN_NOTICE("The bore is about [round(bore * 100 / bore_needed)]% of the way down."))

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
	if (locate(/obj/structure/oil_spring) in T)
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

/// Ends the bore: strikes oil and leaves a wellhead, or reports a dry hole.
/obj/structure/oil_derrick/proc/finish_bore(mob/H)
	bore = bore_needed
	var/turf/T = loc
	var/richness = land_oil_richness_at(T)
	if (!richness)
		visible_message(SPAN_WARNING("\The [src]'s bit comes up dry. There is no oil under this ground."))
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
		if (!T.density && !(locate(/obj/effect/decal/cleanable/blood/oil) in T))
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
#undef GUSHER_TIME
#undef GUSHER_LOSS
