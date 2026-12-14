// ============================================================
// The orbit chart (docs/craft-core.md, docs/orbital-stations-plan.md)
// ------------------------------------------------------------
// An orbit world has one steered chart (craft/chart.dm): a square of
// ORBIT_CHART_SIZE squares with the arrival beacon in the middle. Every
// party that owns planes in the plane registry has a station token on it,
// at a spot the registry keeps as plain numbers, so stations lie apart and
// stay where they are across restarts.
//
// Spacecraft fly between them (spacecraft.dm), and to the derelicts and
// asteroid fields scattered round them (orbit_sites.dm). Until an orbit region runs,
// the probes are what exercises this.
// ============================================================

#define ORBIT_CHART_SIZE 100
#define ORBIT_CHART_SENSOR_RANGE 15
#define ORBIT_CHART_EDGE 5
#define ORBIT_CHART_FIELDS 4
#define ORBIT_CHART_HARBOUR_REACH 6

var/global/datum/chart/orbit/orbit_chart_made = null

/datum/chart/orbit
	name = "orbit chart"
	mode = CHART_MODE_STEERED
	width = ORBIT_CHART_SIZE
	height = ORBIT_CHART_SIZE
	var/datum/chart_token/station/arrival
	var/list/stations = list()    // owner id = /datum/chart_token/station

/datum/chart/orbit/Destroy()
	if (orbit_chart_made == src)
		orbit_chart_made = null
	arrival = null
	stations.Cut()
	return ..()

/datum/chart_token/station
	kind = "station"
	sensor_range = ORBIT_CHART_SENSOR_RANGE
	var/owner = ""

// The chart of this orbit world, with its stations brought up to date, or
// null off an orbit world.
/// Returns the orbit chart, creating and syncing it when needed, or null outside the orbit world.
/proc/orbit_chart()
	if (!orbit_world() || !orbit_get_registry())
		return null
	if (!orbit_chart_made || QDELETED(orbit_chart_made))
		orbit_chart_made = new /datum/chart/orbit
	orbit_chart_made.sync_stations()
	orbit_chart_made.ready_sites()
	return orbit_chart_made

// Where the nth station to be charted lies: a spiral out from the beacon, so
// neighbours are never on top of each other. list(x, y).
/// Returns the chart coordinates for the nth station spot.
/proc/orbit_chart_spot(n)
	var/middle = ORBIT_CHART_SIZE / 2
	var/radius = min(12 + 6 * sqrt(n), middle - ORBIT_CHART_EDGE)
	var/angle = n * 137.5
	return list(round(middle + sin(angle) * radius), round(middle + cos(angle) * radius))

// ---------------------------------------------------------------- chart and map

// The chart is the orbit map seen from afar (orbit_world.dm): each chart
// square is a square of orbit_chart_tiles() tiles a side.
/// Returns how many tiles a side one chart square covers on the orbit map.
/proc/orbit_chart_tiles()
	return max(1, round(world.maxx / ORBIT_CHART_SIZE))

/// Returns the turf in the middle of chart square cx, cy.
/proc/orbit_chart_turf(cx, cy)
	var/n = orbit_chart_tiles()
	return locate(clamp(round((cx - 0.5) * n), 1, world.maxx), clamp(round((cy - 0.5) * n), 1, world.maxy), 1)

/// Returns the lot under chart square cx, cy, or 0.
/proc/orbit_chart_lot(cx, cy)
	return orbit_lot_of(orbit_chart_turf(cx, cy))

/// Returns the chart square list(x, y) turf or atom A lies under.
/proc/orbit_chart_square(atom/A)
	var/turf/T = get_turf(A)
	if (!T)
		return null
	var/n = orbit_chart_tiles()
	return list(clamp(round((T.x - 1) / n) + 1, 1, ORBIT_CHART_SIZE), clamp(round((T.y - 1) / n) + 1, 1, ORBIT_CHART_SIZE))

// The lot a new station is founded in: the free lot nearest the next spot of
// the spiral out from the beacon, so stations lie well apart.
/// Returns the lot the next new station should take, or 0 for any.
/proc/orbit_station_lot_choice()
	var/obj/structure/orbit_registry/R = orbit_get_registry()
	if (!R)
		return 0
	var/list/spot = orbit_chart_spot(length(R.chart_spots) + 1)
	return orbit_chart_lot(spot[1], spot[2])

// Makes the station tokens match the lot registry: one for every party
// that holds a lot, none for a party that holds none. A station's token lies
// over the middle of its first lot.
/// Syncs the chart tokens with the stations in the registry. Returns 0 when there is no registry.
/datum/chart/orbit/proc/sync_stations()
	var/obj/structure/orbit_registry/R = orbit_get_registry()
	if (!R)
		return 0
	if (!islist(R.chart_spots))
		R.chart_spots = list()
	if (!arrival)
		arrival = new /datum/chart_token/station
		arrival.kind = "harbour"
		arrival.name = "arrival beacon"
		arrival.owner = "arrival"
		add_token(arrival, round(width / 2), round(height / 2))
	var/list/owners = list()
	for (var/key in R.owners)
		var/owner = R.owners[key]
		// Only stations: not the lanes, capsules or loaded sites.
		if (istext(owner) && findtext(owner, "station:") == 1)
			owners |= owner
	for (var/owner in stations.Copy())
		if (!(owner in owners))
			qdel(stations[owner])
			stations -= owner
			R.chart_spots -= owner
	for (var/owner in owners)
		var/datum/chart_token/station/T = stations[owner]
		if (!T)
			T = new /datum/chart_token/station
			T.owner = owner
			stations[owner] = T
		T.name = "[party_train_party_name(copytext(owner, 9))] station"
		var/list/lots = orbit_owned_lots(owner)
		var/list/spot = orbit_chart_square(orbit_lot_centre(lots[1]))
		R.chart_spots[owner] = "[spot[1]],[spot[2]]"
		if (T.chart != src || T.x != spot[1] || T.y != spot[2])
			add_token(T, spot[1], spot[2])
	return stations.len

// The token of a party's station, or null.
/// Returns the chart token of the station owned by owner, or null.
/proc/orbit_chart_station(owner)
	var/datum/chart/orbit/C = orbit_chart()
	return C ? C.stations[owner] : null

// The token of whatever holds a lot: the arrival beacon, a station, or a
// loaded site (orbit_sites.dm), or null for the lanes and for a lot nobody
// holds.
/// Returns the chart token for owner, which may be the arrival beacon, a site or a station.
/datum/chart/orbit/proc/place_of_owner(owner)
	if (owner == "arrival")
		return arrival
	if (!istext(owner) || !length(owner))
		return null
	if (findtext(owner, "site:") == 1)
		var/datum/chart_site/orbit/S = orbit_site(copytext(owner, 6))
		return S ? S.token : null
	return stations[owner]

// The helm of a spacecraft (spacecraft.dm).
/obj/structure/chart_helm/orbit
	name = "orbital helm"
	desc = "The orbit chart and the engine controls of a spacecraft. Set on the floor of a habitat module, it flies that module and every module docked to it."

/obj/structure/chart_helm/orbit/chart()
	return orbit_chart()

// ---------------------------------------------------------------- hazards

// Asteroid fields lie where they always lay; solar storms and wormhole pairs
// come and go (craft/chart_hazards.dm). The space round the arrival beacon
// is a harbour sector: no hazard lies or drifts there.
/datum/chart/orbit/standing_hazards()
	. = list()
	for (var/n = 1, n <= ORBIT_CHART_FIELDS, n++)
		var/list/spot = standing_spot(n, 200)
		. += list(list(/datum/chart_hazard/field, spot[1], spot[2], 3))

/datum/chart/orbit/passing_table()
	return list(/datum/chart_hazard/storm/solar = 3, /datum/chart_hazard/wormhole = 1)

/datum/chart/orbit/lay_standing()
	if (!standing_laid && hazards_on && !chart_hazards_off)
		var/mx = round(width / 2)
		var/my = round(height / 2)
		add_sector(new /datum/chart_sector/harbour("the beacon's space", mx - ORBIT_CHART_HARBOUR_REACH, my - ORBIT_CHART_HARBOUR_REACH, mx + ORBIT_CHART_HARBOUR_REACH, my + ORBIT_CHART_HARBOUR_REACH))
	return ..()
