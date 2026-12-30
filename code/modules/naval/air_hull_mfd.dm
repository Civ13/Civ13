// ============================================================
// The helm displays of a player-built airship (docs/vehicle-mfd.md)
// ------------------------------------------------------------
// The pages a commissioned airship helm offers the shared multi-function
// display frame (code/modules/mfd/mfd.dm) for whoever stands at it. "Helm
// displays" in the helm's menu opens one; a second opens from the first.
//
// - HELM: the telegraph and her best step, her heading and a turn under way,
//   whether she holds position, stands on the ground or is changing height,
//   the wind, her engines with their fuel, and a key for every telegraph
//   step, heading, cast off or hold, and lift off or land. Every key orders
//   through helm_choice() with the menu's own words, so its refusals stand.
// - GAS: what her gas cells hold up against what she weighs, and each cell
//   with its gas, how full it is, its holes and what it lifts.
//
// Nothing here changes how an airship flies, and nothing is saved.
// ============================================================

/obj/structure/airship_helm/mfd_kind()
	return "airship"

/obj/structure/airship_helm/mfd_pages(mob/user)
	if (!craft)
		return null
	return list("HELM", "GAS")

/obj/structure/airship_helm/mfd_usable(mob/user)
	var/mob/living/human/H = user
	return istype(H) && craft && H.z == z && within_reach(H, src)

/obj/structure/airship_helm/mfd_title(mob/user)
	return craft ? "[craft.name]" : "[name]"

/obj/structure/airship_helm/mfd_reading(page, mob/user, datum/mfd/view)
	if (!craft)
		return list()
	switch (page)
		if ("HELM")
			return mfd_helm()
		if ("GAS")
			return mfd_gas()
	return list()

/obj/structure/airship_helm/mfd_order(page, order, value, mob/user, datum/mfd/view)
	var/mob/living/human/H = user
	if (!istype(H) || H.lying || H.incapacitated() || !H.can_use_hands())
		return "You cannot work the helm like this."
	if (order != "control")
		return "The display makes nothing of that."
	if (page != "HELM")
		return null
	if (!craft)
		return "She is not commissioned."
	if (!istext(value) || !(value in mfd_helm_controls()))
		return "That order is not to hand at the helm."
	if (voyage_pending)
		return "She is setting out on a voyage: nobody steers her until she is gone."
	if (travel_hold_refuses(H, src))
		return "Nobody steers her just now."
	helm_choice(H, value)
	return null

// The orders the HELM keys give, as the menu words them.
/// Returns the helm orders the HELM page offers now, as the airship helm menu words them.
/obj/structure/airship_helm/proc/mfd_helm_controls()
	. = list()
	if (!craft)
		return
	var/best = craft.max_speed()
	if (best >= VESSEL_SPEED_FULL)
		. += "Full ahead"
	if (best >= VESSEL_SPEED_HALF)
		. += "Half ahead"
	. += list("Slow ahead", "All stop", "Head north", "Head east", "Head south", "Head west")
	. += craft.anchored ? "Cast off" : "Hold position"
	var/datum/craft_body/built/air/B = craft.body
	if (istype(B))
		. += B.landed() ? "Lift off" : "Land"

/// Returns the HELM page reading of this airship helm.
/obj/structure/airship_helm/proc/mfd_helm()
	var/datum/craft_body/built/air/B = craft.body
	var/turf/at = (istype(B) && B.placed()) ? B.origin() : get_turf(src)
	var/heading = istype(B) ? B.heading() : dir
	var/list/R = list(
		"telegraph" = craft.speed,
		"best" = craft.max_speed(),
		"heading" = dir2text(heading),
		"turning" = craft.turning_to ? dir2text(craft.turning_to) : null,
		"holding" = craft.anchored,
		"landed" = istype(B) ? B.landed() : TRUE,
		"changing_level" = craft.changing_level,
		"voyage" = voyage_pending,
		"refusal" = craft.last_refusal ? "[craft.last_refusal]" : null)
	var/wind_from = at ? weather_wind_dir_at(at) : null
	R["wind_from"] = wind_from ? dir2text(wind_from) : null
	R["wind"] = at ? weather_wind_beaufort_at(at) : 0
	R["wind_word"] = at ? weather_wind_word(weather_wind_at(at)) : null
	R["wind_ms"] = at ? round(weather_wind_ms_at(at), 0.1) : 0
	R["pressure"] = (at && weather_air) ? round(weather_pressure_at(at), 0.1) : null
	R["speed_tps"] = (craft.speed > 0 && !craft.anchored) ? round(10 / max(world.tick_lag, craft.sail_interval()), 0.1) : 0
	var/drift = (istype(B) && !B.landed() && at) ? vehicle_crosswind_drift_dir(heading, at, 5) : 0
	R["crosswind_dir"] = drift ? dir2text(drift) : null
	var/list/drives = list()
	for (var/datum/craft_drive/D in craft.drives)
		var/cap = D.fuel_capacity()
		drives += list(list(
			"name" = "[D.name]",
			"kind" = "[D.kind]",
			"ready" = D.ready(),
			"push" = D.push(),
			"fuel" = cap ? round(D.fuel_left() / cap, 0.01) : null))
	R["drives"] = drives
	R["lift"] = istype(B) ? B.lift() : 0
	R["load"] = istype(B) ? B.load() : 0
	R["controls"] = mfd_helm_controls()
	R["summary"] = strip_html_properly(status_text())
	return R

/// Returns the GAS page reading: her lift against her load and every gas cell.
/obj/structure/airship_helm/proc/mfd_gas()
	var/datum/craft_body/built/air/B = craft.body
	var/list/R = list("lift" = 0, "load" = 0, "tiles" = 0, "cells" = list())
	if (!istype(B) || !B.placed())
		return R
	var/lift = B.lift()
	var/load = B.load()
	R["lift"] = lift
	R["load"] = load
	R["tiles"] = B.tile_count()
	R["landed"] = B.landed()
	R["sinking"] = !B.landed() && lift < load
	R["falling"] = !B.landed() && lift * 2 < load
	var/turf/at = get_turf(src)
	var/heading = B.heading()
	var/list/cells = list()
	var/hydrogen = 0
	for (var/turf/T in B.cells())
		for (var/obj/structure/airship_gas_cell/G in T) // any storey: cargo_rides() leaves out what is not aboard
			if (G.loc != T || !B.cargo_rides(G))
				continue
			// Where it hangs from the helm, bow up.
			var/dx = T.x - at.x
			var/dy = T.y - at.y
			var/across = dx
			var/along = dy
			switch (heading)
				if (SOUTH)
					across = -dx
					along = -dy
				if (EAST)
					across = -dy
					along = dx
				if (WEST)
					across = dy
					along = -dx
			if (G.flammable_gas())
				hydrogen++
			cells += list(list(
				"name" = "[G.name]",
				"gas" = G.gas_amount > 0 ? "[G.gas]" : null,
				"fill" = round(G.gas_share(), 0.01),
				"holes" = G.holes,
				"burnt" = G.burnt,
				"lift" = G.lift(),
				"max_lift" = G.max_lift,
				"across" = across,
				"along" = along))
	R["cells"] = cells
	R["hydrogen"] = hydrogen
	return R
