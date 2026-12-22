// The vehicles a faction has built for itself, and still owns. A vehicle gets a
// row when it rolls out of a workshop where it was laid down for the faction
// (craft/vehicle_sheet_projects.dm), as away workers do
// (agent_control/faction_away_vehicles.dm), or when a ship posted on
// its work board is launched from a slipway (naval/slipway.dm); such a row has
// "ship" set and no "reg". An airship built from a posted sheet has "ship" and
// "air" set, and her helm's voyage_hull_id for "id"; a train has "ship" and
// "train" set. A row is a record, not a claim: who
// drives the vehicle is settled by its key.
//
// State lives in map.faction_recruitment["vehicles"] (durable, renamed with the
// faction in recruitment_rename_faction()):
//   faction -> list of list("id", "name", "reg", "code", "builder", "built",
//   "x", "y", "z")
// "id" is the vehicle's keyed_vehicle_id, which its keys carry and which holds
// through saves. "built" is world.realtime as text; x, y, z is where it was
// last known to stand.

#define FACTION_VEHICLES_MAX 40

/// The faction's vehicle rows, oldest first.
/obj/map_metadata/proc/faction_vehicles(faction)
	if (!istext(faction) || !length(faction) || faction == "none")
		return list()
	var/list/S = recruitment_state()
	if (!islist(S["vehicles"]))
		S["vehicles"] = list()
	var/list/all = S["vehicles"]
	if (!islist(all[faction]))
		all[faction] = list()
	return all[faction]

/// Records a vehicle built for faction by H. Returns its row, or null when it has no id or is recorded already.
/obj/map_metadata/proc/record_faction_vehicle(faction, obj/structure/vehicleparts/axis/A, mob/living/human/H)
	if (QDELETED(A) || !A.keyed_vehicle_id || !istext(faction) || !(faction in custom_civs))
		return null
	var/list/rows = faction_vehicles(faction)
	for (var/list/row in rows)
		if (row["id"] == A.keyed_vehicle_id)
			return null
	var/list/made = list("id" = A.keyed_vehicle_id, "name" = "[A.name]", "reg" = "[A.reg_number]", "code" = A.vehicle_sheet_code, "builder" = H ? "[H.real_name]" : null, "built" = num2text(world.realtime, 20), "x" = A.x, "y" = A.y, "z" = A.z)
	rows += list(made)
	if (rows.len > FACTION_VEHICLES_MAX)
		rows.Cut(1, 2)
	return made

/// Adds the row of something built from the sheet code for faction by H that has no keys: kind is "air", "train" or null for a ship. Returns the row, or null.
/obj/map_metadata/proc/record_faction_hull(faction, id, name, atom/place, code, mob/living/human/H, kind = null)
	if (!istext(faction) || !(faction in custom_civs))
		return null
	var/list/made = list("id" = id, "ship" = TRUE, "name" = "[name]", "reg" = null, "code" = code, "builder" = H ? "[H.real_name]" : null, "built" = num2text(world.realtime, 20), "x" = place.x, "y" = place.y, "z" = place.z)
	if (kind)
		made[kind] = TRUE
	var/list/rows = faction_vehicles(faction)
	rows += list(made)
	if (rows.len > FACTION_VEHICLES_MAX)
		rows.Cut(1, 2)
	return made

/// Records the ship of tiller, launched from the sheet code for faction by H. Returns its row, or null.
/obj/map_metadata/proc/record_faction_ship(faction, obj/structure/hull_tiller/tiller, code, mob/living/human/H)
	if (QDELETED(tiller) || !tiller.craft)
		return null
	if (!tiller.faction_ship_id)
		tiller.faction_ship_id = "ship-[world.realtime]-[rand(1, 1000000)]"
	return record_faction_hull(faction, tiller.faction_ship_id, tiller.craft.name, tiller, code, H)

/// Records the airship of helm, built from the sheet code for faction by H. Returns its row, or null.
/obj/map_metadata/proc/record_faction_airship(faction, obj/structure/airship_helm/helm, code, mob/living/human/H)
	if (QDELETED(helm) || !helm.craft)
		return null
	helm.airship_voyage_hull_id()
	return record_faction_hull(faction, helm.voyage_hull_id, helm.craft.name, helm, code, H, "air")

/obj/structure/trains
	var/faction_train_id = null // saved: the row of the train this was built as the front car of

/// Records the train called name whose front car is head, built from the sheet code for faction by H. Returns its row, or null.
/obj/map_metadata/proc/record_faction_train(faction, obj/structure/trains/head, name, code, mob/living/human/H)
	if (QDELETED(head))
		return null
	if (!head.faction_train_id)
		head.faction_train_id = "train-[world.realtime]-[rand(1, 1000000)]"
	return record_faction_hull(faction, head.faction_train_id, name, head, code, H, "train")

/// The car a recorded train was built behind when it stands within dist of its last known place, or null. Updates the place.
/proc/faction_train_car(list/row, dist = 20)
	for (var/obj/structure/trains/car in range(dist, locate(row["x"], row["y"], row["z"])))
		if (car.faction_train_id == row["id"] && !QDELETED(car))
			row["x"] = car.x
			row["y"] = car.y
			row["z"] = car.z
			return car
	return null

/// The helm of the recorded airship when she is in this land, or null. Updates her place.
/proc/faction_airship_helm(list/row)
	for (var/datum/craft/air/C in crafts)
		var/obj/structure/airship_helm/helm = C.air_approach_helm()
		if (helm && helm.voyage_hull_id == row["id"])
			row["name"] = "[C.name]"
			row["x"] = helm.x
			row["y"] = helm.y
			row["z"] = helm.z
			return helm
	return null

/// The tiller of the recorded ship when she is afloat in this land, or null. Updates her place.
/proc/faction_ship_tiller(list/row)
	for (var/datum/craft/C in crafts)
		var/obj/structure/hull_tiller/tiller = berth_breakup_tiller(C)
		if (tiller && tiller.faction_ship_id == row["id"])
			row["name"] = "[C.name]"
			row["x"] = tiller.x
			row["y"] = tiller.y
			row["z"] = tiller.z
			return tiller
	return null

/// The recorded vehicle itself when it stands within dist of its last known place or of near, or null. Updates the place.
/proc/faction_vehicle_axis(list/row, atom/near, dist = 10)
	if (row["ship"])
		return null
	for (var/turf/T in list(locate(row["x"], row["y"], row["z"]), get_turf(near)))
		for (var/obj/structure/vehicleparts/axis/A in range(dist, T))
			if (A.keyed_vehicle_id == row["id"] && !QDELETED(A))
				row["x"] = A.x
				row["y"] = A.y
				row["z"] = A.z
				return A
	return null

/// Verb: the vehicles built for the faction.
/mob/living/human/proc/faction_vehicles_menu()
	set name = "Faction Vehicles"
	set category = "Faction"
	set desc = "See the vehicles built for your faction, who built them and where they were last known to stand."
	if (!map || !civilization || civilization == "none")
		to_chat(src, SPAN_NOTICE("You belong to no faction."))
		return
	var/list/rows = map.faction_vehicles(civilization)
	if (!rows.len)
		to_chat(src, SPAN_NOTICE("No vehicle has been built for [civilization] yet."))
		return
	var/list/lines = list("<b>Vehicles of [civilization]</b>")
	for (var/list/row in rows)
		if (row["air"])
			faction_airship_helm(row)
		else if (row["train"])
			faction_train_car(row)
		else if (row["ship"])
			faction_ship_tiller(row)
		else
			faction_vehicle_axis(row)
		var/turf/T = locate(row["x"], row["y"], row["z"])
		var/area/place = get_area(T)
		lines += "[row["name"]][row["reg"] ? ", number [row["reg"]]" : ""][row["builder"] ? ", built by [row["builder"]]" : ""]. Last known at [T ? "[T.x], [T.y][place ? " ([place.name])" : ""]" : "an unknown place"]."
	to_chat(src, jointext(lines, "<br>"))

#undef FACTION_VEHICLES_MAX
