// ============================================================
// Wheel upgrades (docs/vehicle-maintenance.md, part 4b)
// ------------------------------------------------------------
// Each wheel or track carries at most one upgrade, each with a clear use and
// a cost:
//
// - snow chains (wheels): snow cover slows the wheel hardly at all, but on a
//   made road they cost a little speed and wear the tyre twice as fast. They
//   go on and come off by hand, without a jack.
// - mud tyres (wheels): mud, sand and flooded ground slow the wheel much
//   less; on a made road they cost a little speed. Swapping a tyre needs a
//   jacked corner.
// - run-flat tyres (wheels): the first time the tyre gives out, from wear or
//   a hit, the insert carries it on at failing condition instead of breaking
//   it; the insert is spent. Needs a jacked corner.
// - grousers (tracks): steel cleats that halve track wear on rough, muddy
//   and snowy ground. Bolted on with a wrench.
//
// Fit one: use it on the frame that carries the wheel or track (a wrench in
// the other hand for all but chains). Take one off with the wrench picker.
// The terrain sums are the car's own (halftracks.dm terrain_speed_factor()),
// which asks each wheel through upgrade_ground_factor().
// ============================================================

#define WHEEL_CHAINS_SNOW_FACTOR 1.1
#define WHEEL_MUD_SOFT_FACTOR 1.2
#define WHEEL_CHAINS_ROAD_FACTOR 1.08
#define WHEEL_MUD_ROAD_FACTOR 1.04
#define WHEEL_CHAINS_ROAD_WEAR 2
#define WHEEL_GROUSER_WEAR 0.5
#define WHEEL_RUNFLAT_CONDITION 15
#define WHEEL_UPGRADE_TIME (5 SECONDS)

/obj/item/wheel_upgrade
	name = "wheel upgrade"
	icon = 'icons/obj/vehicles/vehicle_maintenance.dmi'
	w_class = ITEM_SIZE_NORMAL
	var/upgrade_id = ""
	var/for_tracks = FALSE
	var/needs_jack = FALSE
	var/needs_wrench = TRUE

/obj/item/wheel_upgrade/snow_chains
	name = "snow chains"
	desc = "Steel chains to lace over a tyre. A wheel in chains keeps its pace on snow, but runs slower and wears faster on a made road. Use them on the frame that carries the wheel; no tools or jack needed."
	icon_state = "snow_chains"
	upgrade_id = "chains"
	needs_wrench = FALSE

/obj/item/wheel_upgrade/mud_tyre
	name = "mud tyre"
	desc = "A tyre with deep, blocky lugs. It keeps its grip in mud, sand and flooded ground, and runs a little slower on a made road. Fitting it needs a jacked corner and a wrench in your other hand."
	icon_state = "mud_tyre"
	upgrade_id = "mud"
	needs_jack = TRUE

/obj/item/wheel_upgrade/runflat_tyre
	name = "run-flat tyre"
	desc = "A tyre with a solid insert inside it. The first time the tyre gives out, the insert keeps the wheel turning, slowly, instead of leaving it broken. Fitting it needs a jacked corner and a wrench in your other hand."
	icon_state = "runflat_tyre"
	upgrade_id = "runflat"
	needs_jack = TRUE

/obj/item/wheel_upgrade/grousers
	name = "track grousers"
	desc = "Steel cleats bolted across track links. They halve the wear of rough, muddy and snowy ground on the track. Use them on the frame that carries the track with a wrench in your other hand."
	icon_state = "grousers"
	upgrade_id = "grousers"
	for_tracks = TRUE

/// Returns the item type of upgrade id, or null.
/proc/wheel_upgrade_type(id)
	switch (id)
		if ("chains")
			return /obj/item/wheel_upgrade/snow_chains
		if ("mud")
			return /obj/item/wheel_upgrade/mud_tyre
		if ("runflat")
			return /obj/item/wheel_upgrade/runflat_tyre
		if ("grousers")
			return /obj/item/wheel_upgrade/grousers
	return null

/// Returns the name of upgrade id, or null.
/proc/wheel_upgrade_name(id)
	var/obj/item/wheel_upgrade/path = wheel_upgrade_type(id)
	return path ? initial(path.name) : null

/obj/structure/vehicleparts/movement
	// "chains", "mud", "runflat", "grousers" or null.
	var/upgrade = null

/// Returns TRUE when a made road lies under T: firm ground that is neither rough nor soft.
/proc/vehicle_made_road(turf/T)
	return T && !T.vehicle_soft_ground() && vehicle_ground_wear(T) == 1

// terrain_speed_factor() (halftracks.dm) asks every wheel.
/// Returns this wheel's slowdown over T given base, what a plain wheel there would have.
/obj/structure/vehicleparts/movement/proc/upgrade_ground_factor(turf/T, base)
	if (!upgrade || !T)
		return base
	var/turf/floor/F = T
	var/snowy = istype(F) && F.has_snow_cover()
	switch (upgrade)
		if ("chains")
			if (snowy)
				return min(base, WHEEL_CHAINS_SNOW_FACTOR)
			if (vehicle_made_road(T))
				return WHEEL_CHAINS_ROAD_FACTOR
		if ("mud")
			if (!snowy && T.vehicle_soft_ground())
				return min(base, WHEEL_MUD_SOFT_FACTOR)
			if (vehicle_made_road(T))
				return WHEEL_MUD_ROAD_FACTOR
	return base

// wear_tile() (vehicle_wear.dm) multiplies the ground's wear by this.
/// Returns how much faster than plain this wheel or track wears over T.
/obj/structure/vehicleparts/movement/proc/upgrade_wear_factor(turf/T)
	switch (upgrade)
		if ("chains")
			if (vehicle_made_road(T))
				return WHEEL_CHAINS_ROAD_WEAR
		if ("grousers")
			if (vehicle_ground_wear(T) > 1)
				return WHEEL_GROUSER_WEAR
	return 1

// give_out() (vehicle_wear.dm) asks this first.
/// Spends a run-flat insert to keep the wheel turning. Returns TRUE when it did.
/obj/structure/vehicleparts/movement/proc/upgrade_limp()
	if (upgrade != "runflat")
		return FALSE
	upgrade = null
	broken = FALSE
	condition = WHEEL_RUNFLAT_CONDITION
	visible_message(SPAN_WARNING("The tyre of \the [src] goes flat, but its run-flat insert keeps it turning."))
	update_icon()
	if (connected)
		connected.update_icon()
	return TRUE

// add_wear_overlay() (vehicle_wear.dm) draws this over the wheel or track.
/// Adds the fitted upgrade's look to the wheel's drawn image I.
/obj/structure/vehicleparts/movement/proc/add_upgrade_overlay(image/I)
	if (!I || !upgrade || upgrade == "runflat")
		return
	var/image/O = image(icon='icons/obj/vehicles/vehicle_maintenance.dmi', icon_state="[upgrade == "chains" ? "chains" : upgrade]_on", dir=I.dir)
	O.appearance_flags = RESET_COLOR
	// Only over the wheel or track itself: a track end fills part of its tile.
	O.blend_mode = BLEND_INSET_OVERLAY
	I.overlays += O

/// Returns why upgrade item U cannot go on this frame's wheel now, or null.
/obj/structure/vehicleparts/frame/proc/wheel_upgrade_refusal(obj/item/wheel_upgrade/U)
	if (!mwheel)
		return "There is no wheel or track here."
	if (U.for_tracks != mwheel.is_track())
		return U.for_tracks ? "Grousers go on tracks." : "\The [U] go[U.upgrade_id == "chains" ? "" : "es"] on a wheel, not a track."
	if (mwheel.upgrade)
		return "\The [mwheel] already has [wheel_upgrade_name(mwheel.upgrade)]. Take them off with a wrench first."
	if (U.needs_jack && !jacked)
		return "Jack up this corner first."
	return null

/// Fits upgrade U to this frame's wheel. Returns TRUE when it went on.
/obj/structure/vehicleparts/frame/proc/fit_wheel_upgrade(obj/item/wheel_upgrade/U)
	if (wheel_upgrade_refusal(U))
		return FALSE
	mwheel.upgrade = U.upgrade_id
	update_icon()
	return TRUE

/// Takes the upgrade off this frame's wheel and returns it at loc, or null.
/obj/structure/vehicleparts/frame/proc/remove_wheel_upgrade(loc)
	if (!mwheel || !mwheel.upgrade)
		return null
	var/path = wheel_upgrade_type(mwheel.upgrade)
	var/obj/item/wheel_upgrade/U = path
	if (initial(U.needs_jack) && !jacked)
		return null
	mwheel.upgrade = null
	update_icon()
	return new path(loc)

/// H fits upgrade U to this frame's wheel. Returns TRUE when it went on.
/obj/structure/vehicleparts/frame/proc/fit_wheel_upgrade_by(obj/item/wheel_upgrade/U, mob/living/human/H)
	var/why = wheel_upgrade_refusal(U)
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return FALSE
	if (U.needs_wrench)
		var/obj/item/W = H.get_inactive_hand()
		if (!W || !is_tool(W, TOOL_WRENCH))
			to_chat(H, SPAN_WARNING("Hold a wrench in your other hand to fit \the [U]."))
			return FALSE
	H.visible_message(SPAN_NOTICE("[H] starts fitting \the [U] to \the [mwheel]."))
	if (!do_after(H, trade_time(H, WHEEL_UPGRADE_TIME, "mechanic"), src) || QDELETED(U) || U.loc != H)
		return FALSE
	if (!fit_wheel_upgrade(U))
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] fits \the [U] to \the [mwheel]."))
	qdel(U)
	return TRUE

#undef WHEEL_CHAINS_SNOW_FACTOR
#undef WHEEL_MUD_SOFT_FACTOR
#undef WHEEL_CHAINS_ROAD_FACTOR
#undef WHEEL_MUD_ROAD_FACTOR
#undef WHEEL_CHAINS_ROAD_WEAR
#undef WHEEL_GROUSER_WEAR
#undef WHEEL_RUNFLAT_CONDITION
#undef WHEEL_UPGRADE_TIME
