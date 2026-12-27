// Building a rocket (code/modules/space/rocket_works.dm, docs/rocket-plans.md):
// the rocket works builds a sheet's sections from its stock, in order and
// in the sheet's frame; the launch stand mounts them in order, refuses the
// wrong section, mounts upper storeys only from a floor of that storey
// beside it (where a hoist would set them), never from the levels above even
// where the map has them, and raises the rocket's body as storeys of the
// stand's own tile; the finished
// rocket takes the sheet's propellant and seats, carries the launch planner,
// flies only to orbit, and takes its storeys and sections with it.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 3
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/rocket_works_probe
	ordinal_age = 7
/obj/map_metadata/rocket_works_probe/New()
	return
/obj/map_metadata/rocket_works_probe/is_node_done(faction, node_id)
	return TRUE
/obj/map_metadata/rocket_works_probe/book_research_enabled()
	return FALSE
var/rw_failures = 0
var/rw_runtime_error = FALSE
/proc/rw_check(condition, label)
	if (!condition)
		rw_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	rw_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/// Returns TRUE when every picture O shows is in its icon sheets and none is the nuclear missile's.
/proc/rw_drawn(obj/structure/O)
	if ("[O.icon]" == "icons/obj/decals_wider.dmi" || (O.tilt_icon && O.tilt_icon != 'icons/obj/rocket_stack.dmi' && !("[O.tilt_state]-0" in icon_states(O.tilt_icon))))
		return FALSE
	var/list/states = icon_states(O.icon)
	if (!(O.icon_state in states))
		return FALSE
	for (var/A in O.overlays)
		var/mutable_appearance/I = new(A)
		if (I.icon && !(I.icon_state in icon_states(I.icon)))
			return FALSE
	return TRUE

/// Returns the pictures rocket O is stacked from, from the pad up, as one text.
/proc/rw_stack(obj/O)
	var/list/pieces = list()
	for (var/A in O.overlays)
		var/mutable_appearance/I = new(A)
		pieces += "[I.icon_state]@[I.pixel_x],[I.pixel_y]"
	return jointext(pieces, " ")

/proc/rw_checks()
	if (!research_nodes.len)
		build_research_tree()
	// The map has open sky on both levels above the stand; the rocket never
	// uses them.
	new /turf/sky/building(locate(10, 10, 2))
	new /turf/sky/building(locate(10, 10, 3))
	var/obj/structure/region_gate/trail_marker/launch_pad/pad = new(locate(11, 10, 1))
	var/obj/structure/rocket_stand/stand = new(locate(10, 10, 1))
	rw_check(stand.find_pad() == pad, "the stand finds the pad beside it")

	rw_check(get_recipe_node_req("/obj/structure/rocket_works") == "orbital_flight" && get_recipe_node_req("/obj/structure/rocket_stand") == "orbital_flight", "the works and the stand are Orbital Flight recipes")
	rw_check(findtext(file2text("config/crafting/material_recipes_global.txt"), ",two-stage rocket,") == 0, "the fixed two-stage rocket is no longer a recipe")
	rw_check(/obj/structure/rocket_section in hoist_only_types, "sections need a hoist between levels")

	var/datum/rocket_plan/D = rocket_plan_examples()[1]
	var/code = D.to_code()

	// ---- The works ----
	var/obj/structure/rocket_works/W = new(locate(5, 5, 1))
	W.order_code = code
	rw_check(!W.build_next(null), "an empty works builds nothing")
	for (var/key in rocket_works_stock_types())
		W.stock[key] = 400
	var/list/sections = list()
	for (var/i in 1 to D.stack.len)
		var/obj/structure/rocket_section/S = W.build_next(null)
		if (!S)
			break
		sections += S
		S.forceMove(locate(1, 1, 1)) // out of the way
	rw_check(sections.len == D.stack.len && W.built == D.stack.len, "the works builds every piece of the sheet ([sections.len]/[D.stack.len])")
	rw_check(!W.build_next(null), "and then stops")
	var/list/costs = D.costs()
	rw_check(W.stock["aluminium"] == 400 - costs["aluminium"] && W.stock["electronics"] == 400 - costs["electronics"], "it spends what the sheet costs ([json_encode(W.stock)] for [json_encode(costs)])")
	var/obj/structure/rocket_section/tank = sections[2]
	rw_check(tank.piece == "T" && tank.frame == "a" && tank.name == "aluminium propellant tank", "a tank comes out in the sheet's frame ([tank.name])")
	var/obj/structure/rocket_section/engine = sections[1]
	rw_check(engine.piece == "E" && !engine.frame, "an engine has no frame")
	rw_check(tank.icon_state == "section_t_a" && engine.icon_state == "section_e", "sections show their piece and frame ([tank.icon_state], [engine.icon_state])")
	var/list/states = icon_states('icons/obj/rocket_sections.dmi')
	for (var/key in rocket_plan_pieces())
		var/obj/structure/rocket_section/drawn = new(null, key, rocket_plan_pieces()[key]["framed"] ? "s" : null)
		rw_check(drawn.icon_state in states, "the [drawn.name] has a sprite ([drawn.icon_state])")
		qdel(drawn)
	rw_check((stand.icon_state in states) && ("overhaul_kit" in states), "the stand and the overhaul kit have sprites")

	// ---- The stand ----
	var/turf/beside = locate(9, 10, 1)
	rw_check(findtext(stand.mount_refusal(null, engine), "rocket sheet"), "a stand with no sheet mounts nothing")
	stand.plan_code = code
	tank.forceMove(beside)
	rw_check(findtext(stand.mount_refusal(null, tank), "sea-level engine"), "the wrong section is refused and the right one named")
	engine.forceMove(locate(1, 1, 1))
	rw_check(findtext(stand.mount_refusal(null, engine), "beside"), "a section far from the stand is refused")
	var/obj/structure/rocket_section/steel_engine = new(beside, "E")
	steel_engine.condition = 10
	rw_check(findtext(stand.mount_refusal(null, steel_engine), "too worn"), "a worn section is refused")
	qdel(steel_engine)
	var/obj/structure/loft/beside1 = new /obj/structure/loft(beside)
	beside1.storey = 1
	var/obj/structure/loft/beside2 = new /obj/structure/loft(beside)
	beside2.storey = 2
	var/mounted = 0
	for (var/i in 1 to D.stack.len)
		var/obj/structure/rocket_section/S = sections[i]
		var/s = stand.column_storey(rocket_storey_of(D, i))
		S.forceMove(beside)
		if (s > 0)
			// Left on the ground, an upper storey's section is refused.
			if (!stand.mount_refusal(null, S))
				rw_check(FALSE, "section [i] on storey [s] mounts from the ground")
			S.storey_fitting_put(s)
		if (stand.mount(null, S))
			mounted++
		else
			rw_check(FALSE, "section [i] mounts: [stand.mount_refusal(null, S)]")
	rw_check(mounted == D.stack.len, "every section mounts in order across three storeys")
	rw_check(stand.storey_column() && stand.storey_turf(2) == get_turf(stand) && stand.storey_turf(3) == get_turf(stand), "with levels above, storeys 2 and 3 still mount over the stand's own tile")
	rw_check(rocket_storey_at(get_turf(stand), 1) && rocket_storey_at(get_turf(stand), 2), "the rocket's body rises as storeys 1 and 2 of the stand's tile")
	rw_check(!(locate(/obj/structure/rocket_storey) in locate(10, 10, 2)) && !(locate(/obj/structure/rocket_storey) in locate(10, 10, 3)), "nothing of it stands on the levels above")
	var/obj/structure/crewed_lander/modular_rocket/R = stand.rocket()
	rw_check(R && R.complete(), "the stack is a finished rocket on the stand's tile")
	rw_check(R.propellant_needed == D.propellant_units() && R.seats == 3, "it takes the sheet's propellant ([R.propellant_needed]) and seats three")
	rw_check(findtext(R.planner_text(), "Come home from orbit: yes"), "its launch planner shows the legs")
	rw_check(findtext(R.vehicle_refusal("nowhere"), "flies to orbit"), "it flies only to orbit")
	rw_check(R.find_pad() == pad, "it stands beside the pad")

	// What it looks like: its own sections one over the other, the same from every storey.
	var/look = rw_stack(R)
	rw_check(rw_drawn(R) && findtext(look, "stack_e@0,0 stack_t_a@0,16 ") == 1, "the rocket is drawn from its sections, the engine lowest ([look])")
	rw_check(R.overlays.len == D.stack.len + 1 && findtext(look, "stack_nose"), "one picture for each, and a nose cap over the service module on top ([R.overlays.len] for [D.stack.len])")
	for (var/s in 1 to 2)
		var/obj/structure/rocket_storey/body = rocket_storey_at(get_turf(stand), s)
		rw_check(body && rw_drawn(body) && body.icon_state == R.icon_state && rw_stack(body) == look, "its body looks the same from storey [s]")
	R.icon = 'icons/obj/decals_wider.dmi'
	R.icon_state = "rocket"
	R.pixel_x = 0
	R.overlays.Cut()
	R.after_load()
	rw_check(rw_drawn(R) && R.pixel_x == -16 && rw_stack(R) == look, "a rocket saved with the missile's picture gets its own back on load ([rw_stack(R)])")
	for (var/T in list(/obj/structure/crewed_lander, /obj/structure/crewed_lander/orbital_rocket, /obj/structure/crewed_lander/orbital_rocket/reusable, /obj/structure/crewed_lander/freighter, /obj/structure/crewed_lander/satellite_launcher, /obj/structure/crewed_lander/kettle, /obj/structure/orbit_thruster, /obj/structure/region_gate/station_hatch))
		var/obj/structure/ship = new T(locate(18, 18, 1))
		var/list/own = list(ship.icon, ship.icon_state, ship.pixel_x, ship.pixel_y)
		rocket_ship_look(ship)
		rw_check(rw_drawn(ship) && ship.icon == own[1] && ship.icon_state == own[2] && ship.pixel_x == own[3] && ship.pixel_y == own[4], "[T] has its own picture, flat and tilted ([ship.icon] [ship.icon_state], [ship.tilt_state])")
		if (T == /obj/structure/orbit_thruster)
			var/list/model = tilt_model(ship)
			rw_check(model && model[5], "the thruster's dir turns it in the tilted view")
		qdel(ship)

	var/obj/structure/crewed_lander/modular_rocket/twin = new(locate(18, 16, 1))
	twin.plan_code = code
	for (var/key in list("E", "E", "T", "R", "M"))
		new /obj/structure/rocket_section(twin, key, key == "T" ? "s" : null)
	twin.refresh()
	rw_check(rw_drawn(twin) && rw_stack(twin) == "stack_e2@0,0 stack_t_s@0,16 stack_r2@0,32 stack_m@0,39", "two engines share the foot of a stage, and struts hold what stands over parachutes ([rw_stack(twin)])")
	qdel(twin)

	// Taking the top section down and putting it back.
	var/obj/structure/rocket_section/top = stand.take_down(null)
	rw_check(top && top.loc == beside && storey_of(top) == 2 && !R.complete(), "the top section comes down onto the floor of its storey")
	rw_check(R.overlays.len == D.stack.len - 1, "and is gone from the picture with its nose cap")
	rw_check(stand.mount(null, top) && R.complete(), "and goes back up")

	// ---- Boosters and titanium frames ----
	new /obj/structure/region_gate/trail_marker/launch_pad(locate(6, 16, 1))
	var/obj/structure/rocket_stand/stand2 = new(locate(5, 16, 1))
	var/datum/rocket_plan/B = rocket_plan_make("Strapped", "t", 2, "ETTDVTQ")
	rw_check(!length(B.problems()), "a titanium rocket with two boosters is buildable ([json_encode(B.problems())])")
	var/obj/structure/rocket_works/W2 = new(locate(5, 12, 1))
	W2.order_code = B.to_code()
	for (var/key in W2.stock)
		W2.stock[key] = 400
	var/list/built2 = list()
	for (var/i in 1 to 20)
		var/obj/structure/rocket_section/S = W2.build_next(null)
		if (!S)
			break
		built2 += S
		S.forceMove(locate(4, 16, 1))
	var/list/order2 = B.build_list()
	var/obj/structure/rocket_section/last = built2.len ? built2[built2.len] : null
	rw_check(built2.len == order2.len && last && last.piece == "B" && last.name == "strap-on booster" && last.icon_state == "section_b", "the works builds the stack, then the boosters ([built2.len]/[order2.len])")
	var/list/costs2 = B.costs()
	rw_check(W2.stock["titanium"] == 400 - costs2["titanium"] && W2.stock["steel"] == 400 - costs2["steel"] && !costs2["aluminium"], "it spends titanium for the frame and steel for the boosters ([json_encode(W2.stock)])")
	var/obj/structure/rocket_section/ti_tank = built2[2]
	rw_check(ti_tank.name == "titanium propellant tank" && ti_tank.icon_state == "section_t_t" && (ti_tank.icon_state in states), "a titanium tank has its own sprite ([ti_tank.icon_state])")
	var/obj/structure/rocket_section/cf_tank = new(null, "T", "c")
	rw_check(cf_tank.icon_state == "section_t_c" && (cf_tank.icon_state in states), "so does a composite tank")
	qdel(cf_tank)
	var/obj/item/weapon/reagent_containers/glass/beaker/pot = new(locate(5, 13, 1))
	pot.reagents.add_reagent("titanium", 20)
	var/had = W2.stock["titanium"]
	W2.take_titanium(pot, null)
	rw_check(W2.stock["titanium"] == had + 20 && !pot.reagents.has_reagent("titanium"), "purified titanium pours into the works")
	stand2.plan_code = B.to_code()
	var/obj/structure/rocket_section/b1 = built2[order2.len - 1]
	var/obj/structure/rocket_section/b2 = built2[order2.len]
	rw_check(findtext(stand2.mount_refusal(null, b1), "bottom engine"), "a booster waits for the bottom engine")
	rw_check(stand2.mount(null, built2[1]), "the bottom engine mounts")
	rw_check(stand2.mount(null, b1), "then a booster straps on beside it: [stand2.mount_refusal(null, b1)]")
	var/obj/structure/loft/side2 = new /obj/structure/loft(locate(4, 16, 1))
	side2.storey = 1
	for (var/i in 2 to B.stack.len)
		var/s2 = stand2.column_storey(rocket_storey_of(B, i))
		var/obj/structure/rocket_section/S2 = built2[i]
		if (s2 > 0)
			S2.storey_fitting_put(s2)
		if (!stand2.mount(null, S2))
			rw_check(FALSE, "section [i] mounts: [stand2.mount_refusal(null, built2[i])]")
	var/obj/structure/crewed_lander/modular_rocket/R2 = stand2.rocket()
	rw_check(R2.sections().len == B.stack.len && !R2.complete() && findtext(R2.planner_text(), "1 booster still"), "without every booster the rocket is not complete")
	rw_check(stand2.mount(null, b2) && R2.complete() && R2.boosters_mounted().len == 2, "with both boosters it is")
	rw_check(findtext(rw_stack(R2), "stack_b@18,0") && findtext(rw_stack(R2), "stack_b@-18,0"), "one stands on each side of it in the picture ([rw_stack(R2)])")
	var/obj/structure/rocket_section/extra = new(locate(4, 16, 1), "B")
	rw_check(findtext(stand2.mount_refusal(null, extra), "strapped on"), "a third booster is refused")
	qdel(extra)
	var/obj/structure/rocket_section/off = stand2.take_off_booster(null)
	rw_check(off && off.piece == "B" && isturf(off.loc) && !R2.complete(), "a booster comes off again")
	rw_check(!findtext(rw_stack(R2), "stack_b@-18,0"), "and leaves the picture")
	stand2.mount(null, off)
	qdel(R2)
	qdel(B)

	// The rocket leaves with its storeys and sections.
	qdel(R)
	rw_check(!rocket_storey_at(locate(10, 10, 1), 1) && !rocket_storey_at(locate(10, 10, 1), 2), "a launched rocket takes its storeys with it")
	var/left = 0
	for (var/obj/structure/rocket_section/S in world)
		if (!QDELETED(S))
			left++
	rw_check(!left, "and its sections ([left] left)")

	// On the top level too, every storey rises over the stand's own tile.
	var/obj/structure/rocket_stand/low = new(locate(15, 15, 3))
	rw_check(low.storey_turf(3) == locate(15, 15, 3), "on the top level every storey rises over the stand's own tile")

	// ---- A storey column (every Nomads land: storeys stand in for levels) ----
	map.storeys_replace_levels = TRUE
	new /obj/structure/region_gate/trail_marker/launch_pad(locate(16, 4, 1))
	var/obj/structure/rocket_stand/col = new(locate(15, 4, 1))
	var/turf/stand_turf = get_turf(col)
	rw_check(col.storey_column() && col.storey_turf(3) == stand_turf && col.column_storey(1) == 0 && col.column_storey(3) == 2, "where storeys replace levels the rocket rises through the storeys of the stand's tile")
	col.plan_code = code
	var/obj/structure/rocket_works/W3 = new(locate(3, 18, 1))
	W3.order_code = code
	for (var/key in rocket_works_stock_types())
		W3.stock[key] = 400
	var/list/sections3 = list()
	for (var/i in 1 to D.stack.len)
		var/obj/structure/rocket_section/S = W3.build_next(null)
		if (!S)
			break
		sections3 += S
		S.forceMove(locate(1, 2, 1))
	var/turf/side = locate(14, 4, 1)
	var/obj/structure/loft/floor1 = new /obj/structure/loft(side)
	floor1.storey = 1
	var/obj/structure/loft/floor2 = new /obj/structure/loft(side)
	floor2.storey = 2
	var/mounted3 = 0
	var/checked_ground = FALSE
	var/checked_roof = FALSE
	for (var/i in 1 to sections3.len)
		var/obj/structure/rocket_section/S = sections3[i]
		var/s = col.column_storey(rocket_storey_of(D, i))
		S.forceMove(side)
		if (s > 0)
			if (!checked_ground)
				checked_ground = TRUE
				rw_check(findtext(col.mount_refusal(null, S), "storey [s]"), "an upper section left on the ground is sent up to its storey ([col.mount_refusal(null, S)])")
			if (!checked_roof)
				checked_roof = TRUE
				var/obj/structure/loft/over = new /obj/structure/loft(stand_turf)
				over.storey = s
				S.storey_fitting_put(s)
				rw_check(findtext(col.mount_refusal(null, S), "open air"), "a floor built over the stand stops the rocket rising ([col.mount_refusal(null, S)])")
				qdel(over)
			S.storey_fitting_put(s)
		if (col.mount(null, S))
			mounted3++
		else
			rw_check(FALSE, "storey column section [i] mounts: [col.mount_refusal(null, S)]")
	rw_check(mounted3 == sections3.len, "every section mounts up the storey column ([mounted3]/[sections3.len])")
	var/obj/structure/rocket_storey/up1 = rocket_storey_at(stand_turf, 1)
	var/obj/structure/rocket_storey/up2 = rocket_storey_at(stand_turf, 2)
	rw_check(up1 && up2 && up1.invisibility == storey_hide_level(1), "the rocket's body stands on storeys 1 and 2 of the stand's tile")
	rw_check(up2 && up2.stand() == col, "a body storey finds its stand on its own tile")
	var/obj/structure/crewed_lander/modular_rocket/R3 = col.rocket()
	rw_check(R3 && R3.complete(), "the storey column stacks a finished rocket")
	var/obj/structure/rocket_section/top3 = col.take_down(null)
	rw_check(top3 && top3.loc == side && storey_of(top3) == 2 && !R3.complete(), "the top section comes down onto the floor of its storey")
	rw_check(col.mount(null, top3) && R3.complete() && !top3.storey_fitting, "and goes back up")
	qdel(R3)
	rw_check(!rocket_storey_at(stand_turf, 1) && !rocket_storey_at(stand_turf, 2), "a launched rocket takes its body storeys with it")
	map.storeys_replace_levels = FALSE

/proc/rw_run()
	try
		rw_checks()
	catch(var/exception/e)
		rw_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = rw_failures, "runtime_error" = rw_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/rocket_works_probe
	catch(var/exception/e)
		rw_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		rw_run()
