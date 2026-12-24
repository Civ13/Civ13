// Shared by the plane probes: a small plane, a runway and the boards beside it.
#define HAUL_MAP_X 110
#define HAUL_MAP_Y 60
#define HAUL_SHEET vehicle_draught_from_rows("bare plane", "plane", "gasoline", 3000, list("aWE a.. aWT", "a.. a.D a..", "a.. a.. a..", "aW. a.. aW."))
#define HAUL_FUEL "gasoline"
#include "truck_fixture.dm"

/// Where the plane and its pilot are, for a failed check.
/proc/plane_out()
	var/mob/living/human/B = haul_body("botanner")
	var/obj/structure/vehicleparts/axis/aircraft/A = haul_truck()
	return "[A] at [A?.x],[A?.y] facing [A?.dir], [A?.flight_state], fuel [A?.fuel_left()], plan [json_encode(A?.flight_plan)]; [B] at [B?.x],[B?.y] with [B?.get_active_hand()] and [B?.get_inactive_hand()], errand [json_encode(B?.away_errand)]"

/// The runway in both lands.
/proc/plane_runway_laid()
	for (var/x in 40 to 72)
		for (var/y in 29 to 31)
			new /obj/covers/roads/modern/runway(locate(x, y, 1))
	shard_group.edge_travel_oceans = TRUE

/// Tells every land of the runway in the others.
/proc/plane_runway_known()
	for (var/id in shard_group.peers)
		shard_group.peers[id]["air_strips"] = aircraft_runway_clean_advert(aircraft_runway_advert())

/// The boards stand by the runway, for short walks.
/proc/plane_boards()
	haul_home_at = locate(40, 36, 1)
	haul_far_at = locate(52, 26, 1)
	haul_home_board.forceMove(haul_home_at)

/// Lets account's character work until the plane stands on the ground, or time is up.
/proc/plane_land(account, time)
	var/deadline = world.time + time
	var/obj/structure/vehicleparts/axis/aircraft/A = haul_truck()
	while (A?.airborne() && world.time < deadline)
		haul_run(account, 1 SECONDS, TRUE)
	return A && !A.airborne() && !A.landing_gear_broken()
