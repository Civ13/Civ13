// Runways ordered on the faction's work board (faction_plans.dm). A runway needs
// no sheet: its plan's code is "C13RUNWAY/<across>x<long>", its kind "building",
// and its pegs ask for one runway tile each (game/objects/build_markers.dm). A
// member working while away chooses open ground for it and drives the pegs
// (agent_control/faction_away_sites.dm); then anyone in the faction may lay it.

#define RUNWAY_WANT "runway=runway tile"

/// The runways that can be ordered: key -> list(tiles across, tiles long, what it is for).
/proc/faction_runway_sizes()
	var/static/list/sizes
	if (!sizes)
		sizes = list(
			"small" = list(3, 16, "light planes"),
			"large" = list(5, 24, "airliners and jets"),
			"long" = list(5, 32, "loaded airliners"))
	return sizes

/// list(tiles across, tiles long) of the runway a plan's code orders, or null.
/proc/faction_runway_size(code)
	if (design_code_kind(code) != "RUNWAY")
		return null
	for (var/key in faction_runway_sizes())
		var/list/R = faction_runway_sizes()[key]
		if (code == "C13RUNWAY/[R[1]]x[R[2]]")
			return R.Copy(1, 3)
	return null

/// Posts an order for a runway with no site. Returns why not, or null once posted.
/obj/structure/noticeboard/proc/plans_order_runway(mob/living/human/H, size)
	var/list/R = faction_runway_sizes()[size]
	if (!R)
		return "Choose a size for the runway."
	var/list/row = map.add_faction_plan(work_order_faction, "runway-[build_marker_key(H)]-[world.realtime]-[rand(1000, 9999)]", "runway, [R[1]] by [R[2]]", "C13RUNWAY/[R[1]]x[R[2]]", 0, 0, 0, 1, map.can_manage_plans(H, work_order_faction), H.real_name, H.persistence_owner_ckey)
	if (!islist(row))
		return row
	row["seek"] = TRUE
	map.count_faction_plan(work_order_faction, row)
	map.announce_faction_plan(work_order_faction, row)
	return null

/// The board's form that orders a runway.
/proc/faction_runway_form(manager)
	var/list/sizes = list()
	for (var/key in faction_runway_sizes())
		var/list/R = faction_runway_sizes()[key]
		sizes += list(panel_option(key, "[R[1]] by [R[2]] tiles, for [R[3]]"))
	return panel_form("Order a runway", "plan_runway", 1, list(panel_field("size", "Size", "small", "select", sizes)), manager ? "Order" : "Propose")

/// Pegs row's runway out across wide tiles and up high tiles from its south-west tile T. Returns TRUE when every peg stands.
/proc/faction_runway_peg_out(list/row, turf/T, wide, high)
	. = TRUE
	for (var/turf/tile as anything in block(T, locate(T.x + wide - 1, T.y + high - 1, T.z)))
		if (!build_marker_place(tile, list(RUNWAY_WANT), row["id"], row["name"]) && !aircraft_runway_at(tile))
			. = FALSE
			break
	if (!.)
		build_markers_pull(row["id"])

#undef RUNWAY_WANT
