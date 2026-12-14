// Radar station cases (code/modules/1713/radar_station.dm), run by probe.dm
// after the ILS cases. The fixture has no cable grid, so the station's power
// is stood in for; the aircraft are bare axes put on the airborne list at
// the open-air level (z2) over the ground the station stands on (z1).

var/radar_probe_power = TRUE

/obj/structure/radar_station/radar_powered()
	return radar_probe_power

/proc/radar_probe_contact(x, y)
	var/obj/structure/vehicleparts/axis/aircraft/A = new(locate(x, y, 2))
	A.flight_state = AIRCRAFT_LOW
	airborne_aircraft |= A
	return A

// A transponder in a one-frame airframe on the axis's tile; radar_probe_move()
// keeps the frame under the axis, since the scope places a contact by its frames.
/proc/radar_probe_transponder(obj/structure/vehicleparts/axis/aircraft/A)
	var/obj/structure/vehicleparts/frame/car/aircraft/F = new(get_turf(A))
	F.axis = A
	A.components += F
	new /obj/item/aircraft_transponder(F)
	return F

/proc/radar_probe_move(obj/structure/vehicleparts/axis/aircraft/A, x, y)
	A.forceMove(locate(x, y, 2))
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		F.forceMove(locate(x, y, 2))

/proc/aircraft_radar_checks()
	var/obj/structure/radar_station/R = new(locate(10, 10, 1))
	aircraft_check(R.icon_state == "radar_off" && !R.on, "a new radar station is off")

	radar_probe_power = FALSE
	aircraft_check(!R.switch_on(null) && !R.on, "without power the station will not switch on")
	radar_probe_power = TRUE

	var/obj/structure/vehicleparts/axis/aircraft/near = radar_probe_contact(10, 40)
	var/obj/structure/vehicleparts/frame/near_frame = radar_probe_transponder(near)
	aircraft_check(R.switch_on(null) && R.on && R.icon_state == "radar_on", "powered, the station switches on and the array turns")
	aircraft_check(R.known_contacts && (near in R.known_contacts), "an aircraft already in range when it is switched on raises no alarm")
	var/list/contacts = R.radar_contacts()
	aircraft_check((near in contacts) && contacts[near] == 30, "an aircraft 30 tiles off shows on the scope")
	aircraft_check(findtext(R.scope_text(null), "30 tiles north"), "the scope reads its distance and bearing")

	var/obj/structure/vehicleparts/axis/aircraft/far = new(locate(10, 10, 2))
	far.flight_state = AIRCRAFT_LOW
	far.forceMove(locate(20, 60, 2)) // no frame yet
	airborne_aircraft |= far
	var/obj/structure/vehicleparts/frame/far_frame = radar_probe_transponder(far)
	aircraft_check(far in R.radar_contacts(), "a second aircraft in range shows too")
	R.radar_sweep()
	aircraft_check(R.alarm > 0 && R.icon_state == "radar_alert" && (far in R.known_contacts), "a new contact sets off the alarm lamp")
	R.radar_sweep()
	R.radar_sweep()
	aircraft_check(R.alarm == 0 && R.icon_state == "radar_on", "the lamp goes out after two quiet sweeps")

	aircraft_radar_scope_checks(R, near, far)

	airborne_aircraft -= near
	airborne_aircraft -= far
	aircraft_check(!R.radar_contacts().len && findtext(R.scope_text(null), "clear"), "with nothing in the air the scope is clear")

	radar_probe_power = FALSE
	R.radar_sweep()
	aircraft_check(!R.on && R.icon_state == "radar_off", "when the power fails the station switches itself off")
	aircraft_check(isnull(R.scope_tracks) && isnull(R.scope_viewers), "switched off, the scope forgets its tracks")
	radar_probe_power = TRUE

	// Off the map at once: the fixture has no garbage collector to clear them.
	for (var/atom/movable/AM in list(near, far, R, near_frame, far_frame))
		AM.loc = null
		qdel(AM)

// The scope picture (code/modules/1713/radar_scope.dm). R stands at 10, 10 and
// has swept three times with near at 10, 40 and far at 20, 60 (one sweep fewer for far).
/proc/radar_probe_blip(list/picture, name)
	for (var/list/blip in picture["c"])
		if (blip[5] == name)
			return blip
	return null

/proc/aircraft_radar_scope_checks(obj/structure/radar_station/R, obj/structure/vehicleparts/axis/aircraft/near, obj/structure/vehicleparts/axis/aircraft/far)
	near.name = "near plane"
	far.name = "far plane"
	far.flight_state = AIRCRAFT_CRUISE
	far.altitude = 18
	far.dir = EAST
	R.scope_record(R.radar_contacts()) // the scope shows what a sweep saw
	var/list/picture = R.scope_data(null)
	var/list/blips = picture["c"]
	var/list/near_blip = radar_probe_blip(picture, "near plane")
	var/list/far_blip = radar_probe_blip(picture, "far plane")
	aircraft_check(blips.len == 2 && near_blip && far_blip, "the scope picture shows both contacts by name")
	aircraft_check(near_blip && near_blip[1] == 0 && near_blip[2] == 30 && !near_blip[4], "a contact is placed in tiles from the mast and reads low")
	aircraft_check(far_blip && far_blip[1] == 10 && far_blip[2] == 50 && far_blip[3] == EAST && far_blip[4] == 1, "a cruising contact reads high with its heading")
	aircraft_check(near_blip && !near_blip[6] && findtext(near_blip[7], "30 tiles north"), "a contact carries the scope's readout and is not marked ours for a stranger")
	var/list/far_tag = far_blip ? far_blip[9] : null
	aircraft_check(far_tag && far_tag[1] == "aircraft" && far_tag[2] == 18 && far_tag[3] == 0, "a transponder's tag carries the type, height and speed")
	aircraft_check(far_blip && findtext(far_blip[7], "Far plane, aircraft: 50 tiles") && findtext(far_blip[7], "high at height 18, 0 tiles/s"), "its readout gives the type, height and speed")
	var/list/near_track = near_blip ? near_blip[8] : list()
	var/list/far_track = far_blip ? far_blip[8] : list()
	aircraft_check(near_track.len == 10 && far_track.len == 8, "each contact has one track point for every sweep it was seen on")

	radar_probe_move(far, 19, 58)
	R.scope_record(R.radar_contacts())
	far_blip = radar_probe_blip(R.scope_data(null), "far plane")
	far_track = far_blip ? far_blip[8] : list()
	aircraft_check(far_blip && far_blip[1] == 9 && far_blip[2] == 48 && far_track.len == 10 && far_track[1] == 10 && far_track[2] == 50, "a contact that moves draws a track from where it was")
	for (var/i in 1 to 30)
		R.scope_record(R.radar_contacts())
	far_blip = radar_probe_blip(R.scope_data(null), "far plane")
	far_track = far_blip ? far_blip[8] : list()
	aircraft_check(far_track.len == 48, "a track keeps its last 24 sweeps")

	airborne_aircraft -= near
	R.scope_record(R.radar_contacts())
	aircraft_check(!R.scope_tracks[near] && !radar_probe_blip(R.scope_data(null), "near plane"), "a contact that leaves the scope loses its track")
	airborne_aircraft |= near

	var/terrain = R.scope_terrain_text()
	aircraft_check(length(terrain) == 121 * 121, "the ground is sampled for the whole square the array covers")
	// Rows run from the south: the first tile is 60 west and south of the mast, off this map; the mast's own is the middle one.
	aircraft_check(copytext(terrain, 1, 2) == "0" && copytext(terrain, 60 * 121 + 61, 60 * 121 + 62) != "0", "tiles off the map are blank and the mast's own tile is drawn")
	var/sampled = R.scope_terrain
	aircraft_check(R.scope_terrain_text() == terrain && R.scope_terrain == sampled, "the ground is kept between readings")

	var/before = R.scope_runways().len
	var/list/strip = list()
	for (var/x in 12 to 19)
		for (var/y in 20 to 22)
			strip += new /obj/covers/roads/modern/runway(locate(x, y, 1))
	var/list/runways = R.scope_runways()
	var/list/east = null
	for (var/list/runway in runways)
		if (runway[6] == "09" && runway[2] == 11)
			east = runway
	aircraft_check(runways.len == before + 2, "a runway strip shows once for each landing heading")
	aircraft_check(east && east[1] == 9 && east[3] == 2 && east[4] == 11 && east[5] == 3, "a runway is drawn from its far end to its threshold, with its width and number")
	for (var/obj/covers/roads/modern/runway/C in strip)
		qdel(C)
		C.loc = null
	aircraft_check(R.scope_runways().len == before, "a runway that is lifted leaves the scope")

	// The blip and its readout come from the same sweep, even when the aircraft has moved since.
	radar_probe_move(far, 15, 20)
	far.dir = SOUTH
	far_blip = radar_probe_blip(R.scope_data(null), "far plane")
	aircraft_check(far_blip && far_blip[1] == 9 && far_blip[2] == 48 && far_blip[3] == EAST && findtext(far_blip[7], "48 tiles") && findtext(far_blip[7], "heading east"), "between sweeps the blip and its readout both stay where the last sweep saw the aircraft")
	var/obj/structure/radar_station/second = new(locate(11, 10, 1))
	aircraft_check(second.scope_window() != R.scope_window() && !findtext(R.scope_window(), "\["), "each station has a scope window of its own")
	second.loc = null
	qdel(second)

	var/page = R.scope_page(null, terrain)
	aircraft_check(findtext(page, "<canvas") && findtext(page, "far plane"), "the scope page carries the picture")

	// An aircraft with no transponder is a bare blip: no name, type, height or side.
	var/obj/structure/vehicleparts/axis/aircraft/bare = radar_probe_contact(18, 10)
	bare.name = "bare plane"
	bare.dir = NORTH
	bare.flight_state = AIRCRAFT_CRUISE
	bare.altitude = 20
	var/datum/craft/vehicle/ours_craft = new
	ours_craft.name = "bare plane"
	ours_craft.register = new /datum/craft_register
	ours_craft.register.party = "probe party"
	bare.craft = ours_craft
	var/datum/craft/vehicle/near_craft = new
	near_craft.name = "near plane"
	near_craft.register = new /datum/craft_register
	near_craft.register.party = "probe party"
	near.craft = near_craft
	R.scope_record(R.radar_contacts())
	var/list/bare_blip = null
	near_blip = null
	for (var/list/blip in R.scope_contacts(R.radar_contacts(), "probe party"))
		if (blip[1] == 8 && blip[2] == 0)
			bare_blip = blip
		if (blip[5] == "near plane")
			near_blip = blip
	aircraft_check(bare_blip && isnull(bare_blip[9]) && bare_blip[5] == "" && !bare_blip[4], "without a transponder the blip has no tag, no name and no height")
	aircraft_check(bare_blip && !bare_blip[6] && near_blip && near_blip[6], "only a transponder tells the scope an aircraft is ours")
	aircraft_check(bare_blip && bare_blip[7] == "Unidentified aircraft: 8 tiles east, heading north.", "its readout gives only where it is and its heading")
	aircraft_check(findtext(R.scope_text(null), "Unidentified aircraft: 8 tiles east") && !findtext(R.scope_text(null), "Bare plane"), "the text scope does not name it either")
	near.craft = null
	airborne_aircraft -= bare
	bare.loc = null
	qdel(bare)
