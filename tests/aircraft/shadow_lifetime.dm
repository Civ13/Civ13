// Exercise the render graph only: ground changes, frame removal and teardown.
#include "../probe_support/probe_guard.dm"

/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 10
	maxz = 2
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/shadow_lifetime_checks = 0
var/shadow_lifetime_failures = 0
var/shadow_lifetime_runtime = FALSE

/proc/shadow_lifetime_check(ok, label)
	shadow_lifetime_checks++
	if (!ok)
		shadow_lifetime_failures++
		probe_guard_fail(label)
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	shadow_lifetime_runtime = TRUE
	shadow_lifetime_check(FALSE, "runtime [e] [e.file]:[e.line]")

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		shadow_lifetime_probe()
		probe_guard_finish()
	catch(var/exception/e)
		shadow_lifetime_runtime = TRUE
		shadow_lifetime_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = shadow_lifetime_checks, "failures" = shadow_lifetime_failures + (!!probe_guard_verdict() && !shadow_lifetime_failures), "runtime_error" = shadow_lifetime_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

// Model the garbage collector's final deletion occurring before a visual tick.
/obj/structure/vehicleparts/frame/shadow_lifetime_probe/Destroy()
	..()
	return QDEL_HINT_HARDDEL_NOW

/proc/shadow_lifetime_probe()
	for (var/x in 2 to 7)
		new /turf/sky/building(locate(x, 4, 2))
	var/turf/sky/building/plane_site = locate(2, 4, 2)
	var/obj/structure/vehicleparts/frame/front = new(plane_site)
	var/obj/structure/vehicleparts/axis/aircraft/A = new(front)
	var/obj/structure/vehicleparts/frame/shadow_lifetime_probe/wing1 = new(locate(3, 4, 2))
	var/obj/structure/vehicleparts/frame/shadow_lifetime_probe/wing2 = new(locate(4, 4, 2))
	front.axis = A
	wing1.axis = A
	wing2.axis = A
	A.components = list(front, wing1, wing2)
	A.flight_state = AIRCRAFT_LOW
	A.update_shadows()
	var/turf/plane_ground = locate(2, 4, 1)
	var/turf/wing_ground1 = locate(3, 4, 1)
	var/turf/wing_ground2 = locate(4, 4, 1)
	var/obj/effect/aircraft_shadow/S = A.shadows?[front]
	var/obj/effect/aircraft_shadow/wing_shadow1 = A.shadows?[wing1]
	var/obj/effect/aircraft_shadow/wing_shadow2 = A.shadows?[wing2]
	shadow_lifetime_check(S && (S in plane_ground.vis_contents) && (wing_shadow1 in wing_ground1.vis_contents) && (wing_shadow2 in wing_ground2.vis_contents), "the three aircraft silhouettes attach below their frames")
	plane_ground = plane_ground.ChangeTurf(/turf/floor/grass)
	A.update_shadows()
	shadow_lifetime_check(S && (S in plane_ground.vis_contents) && A.shadow_turfs?[S] == plane_ground, "replacing the ground does not lose the aircraft silhouette")
	// Detach adjacent sections in a single refresh, as a footprint changes.
	wing1.axis = null
	wing2.axis = null
	A.update_shadows()
	shadow_lifetime_check(A.shadows?.len == 1 && !(wing_shadow1 in wing_ground1.vis_contents) && !(wing_shadow2 in wing_ground2.vis_contents), "a refresh removes all obsolete frame shadows")
	// Reintroduce both sections. If the GC finishes first, neither old frame
	// object is available as a key during the subsequent visual refresh.
	wing1.axis = A
	wing2.axis = A
	A.update_shadows()
	wing_shadow1 = A.shadows?[wing1]
	wing_shadow2 = A.shadows?[wing2]
	shadow_lifetime_check(wing_shadow1 && wing_shadow2, "both returned wings cast fresh silhouettes")
	qdel(wing1)
	shadow_lifetime_check(!wing1, "the first frame was fully retired before refreshing")
	A.update_shadows()
	shadow_lifetime_check(A.shadows.len == 2 && A.shadow_turfs.len == 2 && QDELETED(wing_shadow1) && !(wing_shadow1 in wing_ground1.vis_contents) && !(wing_shadow1 in A.shadow_turfs) && (wing_shadow2 in wing_ground2.vis_contents), "refresh forgets a retired wing without affecting a live wing")
	qdel(wing2)
	shadow_lifetime_check(!wing2, "the second frame was fully retired before teardown")
	A.Destroy()
	shadow_lifetime_check(!(S in plane_ground.vis_contents), "aircraft removal releases its remaining ground reference")
	shadow_lifetime_check(QDELETED(wing_shadow2) && !(wing_shadow2 in wing_ground2.vis_contents), "aircraft removal releases the silhouette even when its frame is already gone")

	var/turf/balloon_site = locate(6, 4, 2)
	var/obj/structure/vehicle/bicycle/airship/B = new(balloon_site)
	B.set_aloft(TRUE)
	B.update_flight_visuals()
	var/turf/balloon_ground = locate(6, 4, 1)
	var/obj/effect/aircraft_shadow/Bs = B.shadow
	shadow_lifetime_check(Bs && (Bs in balloon_ground.vis_contents), "the pedal airship silhouette attaches to ground")
	balloon_ground = balloon_ground.ChangeTurf(/turf/floor/grass)
	B.update_flight_visuals()
	shadow_lifetime_check(Bs && (Bs in balloon_ground.vis_contents) && B.shadow_turf == balloon_ground, "replacing the ground does not lose the pedal airship silhouette")
	B.Destroy()
	shadow_lifetime_check(!(Bs in balloon_ground.vis_contents), "pedal airship removal releases the ground reference")
