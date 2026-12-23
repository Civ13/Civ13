// Power point fixture (tests/power_points/run.py). The fixture replaces
// world/New, so map autolink is still held at start.
/world
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf/floor/plating
	area = /area/caribbean
	hub = ""
	hub_password = ""

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/turf/pp_wall
	density = TRUE
	opacity = TRUE

/obj/map_metadata/pp_test_map/New()
	return

/obj/structure/engine/pp_tester
	maxpower = 100
	on = TRUE
	anchored = TRUE

/obj/structure/engine/pp_tester/New()
	return

/obj/structure/pp_lamp
	powerneeded = 10
	anchored = TRUE
	density = FALSE

var/global/pp_failures = 0
/proc/pp_check(label, actual, expected)
	world.log << "POWER POINT CHECK [label]: [actual] expected [expected] [actual == expected ? "PASS" : "FAIL"]"
	if (actual != expected)
		pp_failures++

/proc/pp_lamp_at(x, y)
	return new /obj/structure/pp_lamp(locate(x, y, 1))

// Moves without movement events, which the fixture has no hub for.
/proc/pp_place(obj/O, x, y)
	O.loc = locate(x, y, 1)
	O.power_point_moved()

/world/New()
	OpenPort("none")
	sleep(1)
	try
		// forceMove raises the moved event; the fixture has no global setup.
		if (!GLOB.moved_event)
			GLOB.all_observable_events = list()
			GLOB.moved_event = new
			GLOB.dir_set_event = new
			GLOB.destroyed_event = new
		// Map placement: a secured transformer on a cable feeds a lamp once released.
		var/obj/structure/cable/mc = new(locate(10, 10, 1))
		var/obj/structure/engine/pp_tester/ME = new(locate(10, 10, 1))
		var/obj/structure/power_point/transformer/secured/MT = new(locate(10, 10, 1))
		var/obj/structure/pp_lamp/ML = pp_lamp_at(8, 9)
		pp_check("held: mapped lamp waits", ML.powersource ? 1 : 0, 0)
		release_cable_autolink()
		pp_check("mapped engine joined", (ME in mc.connections) ? 1 : 0, 1)
		pp_check("mapped transformer on its cable", MT.in_service() ? 1 : 0, 1)
		pp_check("mapped lamp fed", ML.draw_cable_power() ? 1 : 0, 1)

		// Engine and transformer on a two-cable run at 2,2 and 3,2.
		var/obj/structure/cable/c1 = new(locate(2, 2, 1))
		var/obj/structure/cable/c2 = new(locate(3, 2, 1))
		c2.link_end_neighbors()
		var/obj/structure/engine/pp_tester/E = new(locate(2, 2, 1))
		c1.connections |= E
		E.connections |= c1
		var/obj/structure/power_point/transformer/T = new(locate(3, 2, 1))
		var/obj/structure/pp_lamp/near = pp_lamp_at(6, 4)
		var/obj/structure/pp_lamp/behind_wall = pp_lamp_at(8, 2)
		var/obj/structure/pp_lamp/too_far = pp_lamp_at(3, 8)
		new /turf/pp_wall(locate(6, 2, 1))
		var/obj/structure/cable/own = new(locate(4, 7, 1))
		var/obj/structure/pp_lamp/cabled = pp_lamp_at(4, 7)
		cabled.powersource = own
		own.connections |= cabled
		pp_check("unsecured transformer serves nothing", T.serve_nearby(), 0)
		T.anchored = TRUE
		pp_check("secured transformer finds its cable", T.attach_cable() ? 1 : 0, 1)
		pp_check("serves the one clear lamp in reach", T.serve_nearby(), 1)
		pp_check("near lamp draws through the transformer", near.draw_cable_power() ? 1 : 0, 1)
		pp_check("lamp behind a wall is not fed", behind_wall.powersource ? 1 : 0, 0)
		pp_check("lamp six tiles away is not fed", too_far.powersource ? 1 : 0, 0)
		pp_check("cabled lamp keeps its own cable", cabled.powersource == own ? 1 : 0, 1)
		pp_check("grid demand counts the fed lamp", c1.currentflow, 10)

		// Built in reach after the transformer: joins by itself.
		var/obj/structure/pp_lamp/built = pp_lamp_at(4, 5)
		pp_check("lamp built in reach joins", built.power_point == T ? 1 : 0, 1)
		pp_check("built lamp draws", built.draw_cable_power() ? 1 : 0, 1)
		pp_check("grid demand counts both", c1.currentflow, 20)

		// Moving out of reach releases the reservation; back in rejoins.
		pp_place(built, 11, 4)
		pp_check("moved away: released", built.powersource ? 1 : 0, 0)
		pp_check("moved away: demand released", c1.rebuild_supply() ? c1.currentflow : -1, 10)
		pp_place(built, 4, 4)
		pp_check("moved back: rejoins", built.power_point == T ? 1 : 0, 1)
		pp_check("moved back: draws", built.draw_cable_power() ? 1 : 0, 1)

		// A draw past reach is refused even if the lamp still lists the cable.
		built.loc = locate(10, 2, 1)
		pp_check("stale lamp out of reach refused", built.draw_cable_power() ? 1 : 0, 0)
		pp_place(built, 4, 4)

		// Simulated reload: links on the machines survive, the transformer's are runtime.
		near.power_point = null
		built.power_point = null
		T.served = list()
		pp_check("before reload: near refused", near.draw_cable_power() ? 1 : 0, 0)
		T.after_load()
		pp_check("after reload: near adopted", near.power_point == T ? 1 : 0, 1)
		pp_check("after reload: near draws", near.draw_cable_power() ? 1 : 0, 1)

		// Unfastening drops every fed machine.
		T.detach_cable()
		T.anchored = FALSE
		pp_check("unfastened: near released", near.powersource ? 1 : 0, 0)
		pp_check("unfastened: built released", built.powersource ? 1 : 0, 0)
		pp_check("unfastened: no demand left", c1.rebuild_supply() ? c1.currentflow : -1, 0)

		// Secured again, then the cable under it is cut.
		T.anchored = TRUE
		T.attach_cable()
		pp_check("resecured serves both", T.serve_nearby(), 2)
		qdel(c2)
		pp_check("cut cable: near loses power", near.powersource ? 1 : 0, 0)
		pp_check("cut cable: transformer out of service", T.in_service() ? 1 : 0, 0)
		qdel(T)
		pp_check("destroyed transformer leaves the registry", (T in power_points) ? 1 : 0, 0)

		// Two equidistant points: coordinates, not link order, break the tie.
		var/obj/structure/cable/right_wire = new(locate(6, 8, 1))
		var/obj/structure/cable/left_wire = new(locate(2, 8, 1))
		var/obj/structure/power_point/outlet/secured/right = new(locate(6, 8, 1))
		var/obj/structure/power_point/outlet/secured/left = new(locate(2, 8, 1))
		right.attach_cable()
		left.attach_cable()
		var/obj/structure/pp_lamp/shared = pp_lamp_at(4, 8)
		pp_check("nearest tie resolves by coordinate", shared.power_point == left, TRUE)
		pp_check("fixture force-move succeeds", shared.forceMove(locate(5, 8, 1)), TRUE)
		pp_check("force-move picks nearer point", shared.power_point == right, TRUE)
		pp_check("force-move clears old ownership", shared in left.served, FALSE)
		pp_check("fixture force-move back succeeds", shared.forceMove(locate(4, 8, 1)), TRUE)
		pp_check("force-move back resolves nearest tie", shared.power_point == left, TRUE)

		var/obj/structure/power_point/outlet/secured/same = new(locate(2, 8, 1))
		same.attach_cable()
		pp_check("same-cable alternate may take ownership", same.attach(shared), TRUE)
		pp_check("same-cable handoff releases old list", shared in left.served, FALSE)
		left.release(shared)
		pp_check("stale old release preserves new owner", shared.power_point == same && shared.powersource == left_wire, TRUE)

		// Turf changes enqueue a local refresh. Drain synchronously here: this
		// isolated fixture excludes the production timer controller.
		var/turf/barrier_tile = locate(3, 8, 1)
		barrier_tile.ChangeTurf(/turf/pp_wall)
		power_point_flush_barriers()
		pp_check("new wall reroutes a powered machine", shared.power_point == right, TRUE)
		barrier_tile = locate(3, 8, 1)
		barrier_tile.ChangeTurf(/turf/floor/plating)
		power_point_flush_barriers()
		pp_check("wall removal reopens the nearer tie winner", shared.power_point == left, TRUE)
		map = new /obj/map_metadata/pp_test_map()
		var/obj/covers/jail/bars = new(locate(3, 8, 1))
		power_point_flush_barriers()
		pp_check("dense transparent wall covers interrupt service", shared.power_point == right, TRUE)
		qdel(bars)
		power_point_flush_barriers()
		pp_check("removed wall cover restores service", shared.power_point == left, TRUE)

		// Direct wiring beats an otherwise eligible automatic connection.
		var/obj/structure/cable/direct = new(locate(4, 8, 1))
		shared.power_point_forget_owner()
		shared.power_point_unlink_source()
		shared.powersource = direct
		direct.connections |= shared
		right.serve_nearby()
		left.serve_nearby()
		pp_check("direct cable survives automatic service scan", !shared.power_point && shared.powersource == direct, TRUE)
		pp_check("right wire stays connected", right.powersource == right_wire, TRUE)

		// A vehicle press draws only while it works, so it finds its supply
		// at each draw: a laid cable next to it, or a power point in reach.
		var/obj/structure/car_workshop/submarine_pen/pen = new(locate(3, 1, 1))
		pp_check("pen has its own art", ("submarine_pen" in icon_states(pen.icon)) && ("submarine_pen_on" in icon_states(pen.icon)) && pen.icon_state == "submarine_pen", TRUE)
		// Every vehicle press has its own art, idle and working.
		for (var/press_type in list(/obj/structure/car_workshop, /obj/structure/car_workshop/hangar, /obj/structure/car_workshop/shipyard, /obj/structure/car_workshop/airship_yard, /obj/structure/car_workshop/rover_bay, /obj/structure/car_workshop/submarine_pen, /obj/structure/rail_works, /obj/structure/rocket_works))
			var/obj/structure/press = press_type
			var/list/press_states = icon_states(initial(press.icon))
			pp_check("[press_type] art", initial(press.icon_state) != "workbench" && (initial(press.icon_state) in press_states) && ("[initial(press.icon_state)]_on" in press_states), TRUE)
		pp_check("idle press draws nothing", pen.draw_cable_power() ? 1 : 0, 0)
		pp_check("idle press joins no cable", pen.powersource ? 1 : 0, 0)
		pen.powerneeded = 20
		pp_check("press draws from the cable beside it, never dragged on", pen.draw_cable_power() ? 1 : 0, 1)
		pp_check("press joined that cable", pen.powersource == c1 && (pen in c1.connections), TRUE)
		pen.finish_work()
		pp_check("finished press releases its demand", c1.rebuild_supply() ? c1.currentflow : -1, 0)
		pen.after_load()
		pp_check("a loaded press has no link", pen.powersource ? 1 : 0, 0)
		pen.powerneeded = 20
		pp_check("a loaded press finds the cable again", pen.draw_cable_power() ? 1 : 0, 1)
		pen.finish_work()
		var/obj/structure/car_workshop/submarine_pen/bare = new(locate(8, 2, 1))
		bare.powerneeded = 20
		pp_check("press with no cable or point in reach is refused", bare.draw_cable_power() ? 1 : 0, 0)
		bare.finish_work()
		var/obj/structure/car_workshop/submarine_pen/pointed = new(locate(11, 7, 1))
		pp_check("idle press near a point is not served", pointed.powersource ? 1 : 0, 0)
		pointed.powerneeded = 20
		pp_check("press draws through a power point in reach", pointed.draw_cable_power() ? 1 : 0, 1)
		pp_check("press joined the point's cable", pointed.power_point == MT && pointed.powersource == mc, TRUE)
		pointed.finish_work()
		pointed.powerneeded = 20
		pp_check("press draws through the point again", pointed.draw_cable_power() ? 1 : 0, 1)
		pointed.finish_work()
		// A dead cable dragged onto the press gives way to the live one beside it, which it then keeps.
		var/obj/structure/cable/dead = new(locate(4, 1, 1))
		pen.power_point_unlink_source()
		pen.powersource = dead
		dead.connections |= pen
		pen.powerneeded = 20
		pp_check("a dead dragged cable gives way to the live one", pen.draw_cable_power() ? 1 : 0, 1)
		pp_check("the press joins the live cable", pen.powersource == c1 && (pen in c1.connections) && !(pen in dead.connections), TRUE)
		pp_check("the press keeps the live cable", pen.draw_cable_power() && pen.powersource == c1, TRUE)
		pen.finish_work()
	catch (var/exception/ex)
		world.log << "POWER POINT EXCEPTION: [ex.name] [ex.file]:[ex.line]"
		pp_failures++
	text2file("[pp_failures ? "FAIL" : "PASS"]: power points failures=[pp_failures]", "result.txt")
	shutdown()
