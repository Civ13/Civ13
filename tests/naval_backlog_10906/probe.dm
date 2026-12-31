// Deterministic native BYOND test probe for PR #10906 backlog completions:
// 2b. Maritime tug towing (/obj/structure/tug_winch), azimuth thruster pods (/obj/structure/engine/internal/diesel/azimuth), and small-craft waterjet drives (/obj/structure/engine/internal/turbine/waterjet)
// 3.  Ship draught engines > 2000 cc (MD, HD, MT, AZ, WJ), heavy-bed checks, and draught_size_engine() scaling
// 4.  Elevated bridge wheelhouse controls (/obj/structure/bridge_helm, /obj/structure/bridge_helm/telegraph) on upper decks (storey >= 1) and multi-deck roof collapse hardening
// 6.  Automated shipboard plumbing and electric seawater desalination (/obj/structure/sea_desalinator) with moving-hull pipe continuity and shore-pipe severing
#include "../probe_support/probe_guard.dm"

/world
	hub = ""
	hub_password = ""
	tick_lag = 0.4
	maxx = 80
	maxy = 80
	maxz = 2
	turf = /turf/floor/beach/water/deep/saltwater
	area = /area/caribbean/nomads/ocean
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/nb_probe
	age = "Modern"

/obj/map_metadata/nb_probe/New()
	return

/mob/living/human/nb_probe/human_subtile_authority(client/owner)
	return TRUE

/mob/living/human/nb_probe/adjustOxyLoss(amount)
	return TRUE

var/nb_probe_watched = TRUE
/datum/vehicle_offset/hull/watched()
	return nb_probe_watched

var/nb_checks = 0
var/nb_failures = 0
var/list/nb_failed_labels = list()
var/nb_runtime_error = FALSE

/world/Error(exception/e)
	nb_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
	return ..()

/proc/nb_check(condition, label)
	nb_checks++
	if (!condition)
		nb_failures++
		nb_failed_labels += label
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/proc/nb_lay(x, y, z = 2)
	var/turf/T = locate(x, y, z)
	var/obj/covers/repairedfloor/ship/C = new(T)
	C.updateturf()
	return C

/proc/nb_build_hull(x0, y0, length_x, beam_y, hull_name, heading = EAST)
	for (var/x = x0, x < x0 + length_x, x++)
		for (var/y = y0, y < y0 + beam_y, y++)
			nb_lay(x, y, 2)
	var/obj/structure/hull_tiller/T = new(locate(x0, y0, 2))
	var/err = T.commission(hull_name, heading)
	nb_check(isnull(err) && T.craft, "commissioned [hull_name] ([length_x]x[beam_y]): [err || "ok"]")
	return T

/proc/nb_fit_scaled_engine(path, cc, turf/at, fuel_id = "diesel", fuel_units = 400)
	var/obj/structure/engine/internal/E = new path(at)
	draught_size_engine(E, cc)
	E.anchored = TRUE
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank/K = new(at)
	K.anchored = TRUE
	if (fuel_units > 0)
		K.reagents.add_reagent(fuel_id, fuel_units, safety = TRUE)
	E.fueltank = K
	E.on = TRUE
	return E

/proc/nb_setup_world()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	initialize_chemical_reagents()
	initialize_chemical_reactions()
	map = new /obj/map_metadata/nb_probe
	map.age = "Modern"
	naval_test_tide_vector = null
	weather_air = null

/proc/nb_test_tug_towing()
	// Powered harbour tug (5x3, 6000cc MD diesel) ahead of an engineless 7x3 freighter 2 tiles astern.
	var/obj/structure/hull_tiller/freighter_tiller = nb_build_hull(12, 20, 7, 3, "DeadFreighter", EAST)
	var/datum/craft/freighter = freighter_tiller.craft
	freighter.set_anchor(FALSE)

	var/obj/structure/hull_tiller/tug_tiller = nb_build_hull(21, 20, 5, 3, "HarbourTug", EAST)
	var/datum/craft/tug = tug_tiller.craft
	var/obj/structure/engine/internal/diesel/tug_eng = nb_fit_scaled_engine(/obj/structure/engine/internal/diesel, 6000, locate(23, 21, 2))
	var/obj/structure/tug_winch/winch = new(locate(21, 21, 2))
	winch.anchored = TRUE

	var/gap = craft_hull_gap(tug, freighter)
	var/list/cands = tug.nearby_tow_candidates()
	nb_check(gap == 3 && (freighter in cands), "tug detects nearby unpowered freighter within hawser gap ([gap] tiles)")

	var/solo_mass = tug.mass()
	var/err = tug.pass_tow_hawser(freighter, winch)
	nb_check(isnull(err) && tug.tow_out && freighter.tow_in == tug.tow_out && winch.icon_state == "sweep_reel_on", "tug passes towing hawser to dead freighter ([err || "ok"])")
	nb_check(abs(tug.effective_hull_mass() - (solo_mass + freighter.mass())) < 0.01, "tug effective hull mass pools tug + towed vessel ([tug.effective_hull_mass()])")

	var/tug_x0 = tug_tiller.x
	var/fr_x0 = freighter_tiller.x
	tug.set_anchor(FALSE)
	tug.set_speed(VESSEL_SPEED_HALF)
	for (var/i = 1 to 140)
		tug.offset_tick()
	nb_check(tug_tiller.x >= tug_x0 + 3 && freighter_tiller.x >= fr_x0 + 3, "powered tug hauls engineless freighter across multiple ocean tiles without hull self-collision (tug dx=[tug_tiller.x - tug_x0], tow dx=[freighter_tiller.x - fr_x0])")

	tug.set_speed(VESSEL_SPEED_STOP)
	tug.v_rel = 0
	var/slew_err = tug.tug_slew_tow(90)
	if (freighter.turning_to)
		freighter.finish_turn()
	nb_check(isnull(slew_err) && freighter.body.heading() == SOUTH, "tug slews unpowered freighter 90 degrees to starboard ([slew_err || dir2text(freighter.body.heading())])")

	tug.tow_out.release("Cast off after berthing.")
	nb_check(isnull(tug.tow_out) && isnull(freighter.tow_in) && winch.icon_state == "sweep_reel", "casting off clears tow state on tug, towed hull and winch")

	qdel(tug_eng.fueltank)
	qdel(tug_eng)
	qdel(winch)
	qdel(tug_tiller)
	qdel(freighter_tiller)

/proc/nb_test_azimuth_and_waterjet()
	// ---- Azimuth thruster pod (zero-speed pivot, 1.0x astern steering, lateral crabbing) ----
	var/obj/structure/hull_tiller/az_tiller = nb_build_hull(18, 38, 5, 3, "AzimuthTender", EAST)
	var/datum/craft/az = az_tiller.craft
	var/obj/structure/engine/internal/diesel/azimuth/pod = nb_fit_scaled_engine(/obj/structure/engine/internal/diesel/azimuth, 4000, locate(20, 39, 2))
	az.set_anchor(FALSE)
	az.fit_drives()

	nb_check(!az.can_dock_warp() && az.has_active_azimuth_thruster(), "azimuth tender stands in open water away from any dock with active pod")
	az.set_speed(VESSEL_SPEED_STOP)
	az.v_rel = 0
	var/zero_rate = az.course_turn_rate(2)
	nb_check(zero_rate > 20, "azimuth pod delivers zero-speed yaw rate in open water ([round(zero_rate, 0.1)] deg/s at v_rel=0)")

	az.set_rudder(2)
	for (var/i = 1 to 40)
		az.course_update(2)
		if (az.turning_to)
			az.finish_turn()
		if (az.body.heading() == SOUTH)
			break
	nb_check(az.body.heading() == SOUTH && az.v_rel == 0, "azimuth pod pivots stopped hull 90 degrees in place without forward way (heading=[dir2text(az.body.heading())])")
	az.set_rudder(0)
	az.course_square()

	// Compare astern turn rate against an identical standard-diesel hull.
	var/obj/structure/hull_tiller/std_tiller = nb_build_hull(35, 38, 5, 3, "StandardDiesel", SOUTH)
	var/datum/craft/std = std_tiller.craft
	var/obj/structure/engine/internal/diesel/std_eng = nb_fit_scaled_engine(/obj/structure/engine/internal/diesel, 4000, locate(37, 39, 2))
	std.set_anchor(FALSE)
	std.fit_drives()

	az.astern = TRUE
	az.hydro_active = TRUE
	az.v_rel = -1.6
	std.astern = TRUE
	std.hydro_active = TRUE
	std.v_rel = -1.6
	var/az_astern_rate = az.course_turn_rate(2)
	var/std_astern_rate = std.course_turn_rate(2)
	nb_check(az_astern_rate > std_astern_rate * 1.9, "azimuth pod preserves full 1.0x astern steering vs 0.45x conventional rudder ([round(az_astern_rate, 0.1)] vs [round(std_astern_rate, 0.1)] deg/s)")
	az.astern = FALSE
	az.v_rel = 0
	std.astern = FALSE
	std.v_rel = 0

	// Lateral crabbing: hull heading SOUTH crabs to starboard (WEST, -x) while keeping bow SOUTH.
	var/az_x0 = az_tiller.x
	var/az_y0 = az_tiller.y
	var/crab_err = az.set_crab_order(1)
	nb_check(isnull(crab_err) && az.crab_dir == 1 && az.commanded_crab_speed() > 0.5, "azimuth pod accepts starboard crabbing order ([crab_err || round(az.commanded_crab_speed(), 0.01)])")
	for (var/i = 1 to 100)
		az.offset_tick()
	nb_check(az_tiller.x <= az_x0 - 2 && az_tiller.y == az_y0 && az.body.heading() == SOUTH, "lateral crabbing translates hull sideways onto berth without changing bow heading (dx=[az_tiller.x - az_x0], dy=[az_tiller.y - az_y0])")
	az.set_crab_order(0)

	qdel(pod.fueltank)
	qdel(pod)
	qdel(az_tiller)
	qdel(std_eng.fueltank)
	qdel(std_eng)
	qdel(std_tiller)

	// ---- Small-craft waterjet drive (thrust scaling, high-speed turn, 3.5x braking, Half Astern) ----
	var/obj/structure/hull_tiller/jet_tiller = nb_build_hull(18, 52, 4, 2, "JetLaunch", EAST)
	var/datum/craft/jet = jet_tiller.craft
	var/obj/structure/engine/internal/turbine/waterjet/wj = nb_fit_scaled_engine(/obj/structure/engine/internal/turbine/waterjet, 2500, locate(20, 52, 2))
	jet.set_anchor(FALSE)
	jet.fit_drives()

	var/obj/structure/hull_tiller/prop_tiller = nb_build_hull(32, 52, 4, 2, "PropLaunch", EAST)
	var/datum/craft/prop = prop_tiller.craft
	var/obj/structure/engine/internal/turbine/turb = nb_fit_scaled_engine(/obj/structure/engine/internal/turbine, 2500, locate(34, 52, 2))
	prop.set_anchor(FALSE)
	prop.fit_drives()

	nb_check(jet.body.tile_count() <= HULL_SMALL_MAX_TILES && abs(wj.craft_push_factor(jet) - 1.30) < 0.01, "waterjet gets 1.30x push bonus on <=12-tile small craft ([wj.craft_push_factor(jet)])")

	jet.set_speed(VESSEL_SPEED_FULL)
	prop.set_speed(VESSEL_SPEED_FULL)
	jet.hydro_active = TRUE
	prop.hydro_active = TRUE
	jet.v_rel = jet.commanded_water_speed()
	prop.v_rel = prop.commanded_water_speed()
	var/jet_turn = jet.course_turn_rate(2)
	var/prop_turn = prop.course_turn_rate(2)
	nb_check(jet_turn > prop_turn * 1.4, "waterjet steering nozzle turns faster at full speed without rudder stiffening ([round(jet_turn, 0.1)] vs [round(prop_turn, 0.1)] deg/s)")

	// Reverse-bucket crash stop from full speed over 1.0 second.
	jet.set_speed(VESSEL_SPEED_STOP)
	prop.set_speed(VESSEL_SPEED_STOP)
	for (var/i = 1 to 20)
		jet.hydro_step(0.05)
		prop.hydro_step(0.05)
	nb_check(jet.v_rel < prop.v_rel * 0.65, "waterjet 3.5x reverse bucket brakes much faster than conventional coast-down (jet v_rel=[round(jet.v_rel, 0.02)] vs prop v_rel=[round(prop.v_rel, 0.02)])")

	jet.v_rel = 0
	nb_check(jet.max_astern_speed() == VESSEL_SPEED_HALF && prop.max_astern_speed() == VESSEL_SPEED_SLOW, "waterjet unlocks Half Astern while conventional prop caps at Slow Astern")
	nb_check(jet.go_astern(VESSEL_SPEED_HALF) && jet.astern && jet.speed == VESSEL_SPEED_HALF, "waterjet launch rings Half Astern cleanly")

	qdel(wj.fueltank)
	qdel(wj)
	qdel(jet_tiller)
	qdel(turb.fueltank)
	qdel(turb)
	qdel(prop_tiller)

/proc/nb_test_large_draught_engines()
	var/list/pieces = ship_draught_pieces()
	var/ed_pwr = ship_draught_engine_power(pieces["ED"])
	var/md_pwr = ship_draught_engine_power(pieces["MD"])
	var/hd_pwr = ship_draught_engine_power(pieces["HD"])
	var/mt_pwr = ship_draught_engine_power(pieces["MT"])
	nb_check(md_pwr == ed_pwr * 3 && hd_pwr == ed_pwr * 8 && mt_pwr > hd_pwr, "ship draught >2000cc engines scale power accurately (ED=[ed_pwr], MD=[md_pwr], HD=[hd_pwr], MT=[mt_pwr])")

	// Small 3x3 craft attempting to fit 16,000cc HD must fail design check; 5x6 ship with adjacent tank must pass and round-trip code.
	var/datum/ship_draught/tiny = new
	for (var/x = 0, x < 3, x++)
		for (var/y = 0, y < 3, y++)
			tiny.set_floor(x, y, "s")
	tiny.set_piece(1, 0, "T")
	tiny.set_piece(1, 1, "HD")
	tiny.set_piece(2, 1, "FX")
	var/datum/design_report/tiny_rep = tiny.check_design()
	nb_check(length(tiny_rep.texts(DESIGN_ERROR)) >= 1, "16,000cc HD heavy diesel is rejected on <=12-tile small craft ([jointext(tiny_rep.texts(DESIGN_ERROR), "; ")])")
	qdel(tiny_rep)
	qdel(tiny)

	var/datum/ship_draught/freighter = new
	freighter.name = "coastal motorship"
	for (var/x = 0, x < 5, x++)
		for (var/y = 0, y < 7, y++)
			freighter.set_floor(x, y, "s")
	freighter.set_piece(2, 0, "T")
	freighter.set_piece(2, 6, "A")
	freighter.set_piece(2, 3, "HD")
	freighter.set_piece(3, 3, "FX")
	freighter.set_piece(1, 1, "TW", SOUTH)
	freighter.set_piece(3, 1, "DS")
	freighter.set_piece(1, 2, "X")
	freighter.set_piece(3, 2, "S")
	for (var/x = 1, x < 4, x++)
		for (var/y = 1, y < 3, y++)
			freighter.set_deck(1, x, y, TRUE)
	freighter.set_deck_piece(1, 2, 2, "BH", NORTH)
	var/datum/design_report/fr_rep = freighter.check_design()
	nb_check(!length(fr_rep.texts(DESIGN_ERROR)), "35-tile motorship with HD diesel, FX tank, TW winch, DS desalinator and deck-1 BH bridge helm passes design checks ([jointext(fr_rep.texts(DESIGN_ERROR), "; ")])")
	var/code = freighter.to_code()
	var/datum/ship_draught/decoded = ship_draught_from_code(code)
	nb_check(decoded && decoded.piece_count("HD") == 1 && decoded.piece_count("TW") == 1 && decoded.piece_count("DS") == 1 && decoded.piece_count("BH") == 1, "design code round-trips HD, TW, DS and upper-deck BH cleanly")
	qdel(fr_rep)
	qdel(decoded)
	qdel(freighter)

	// Verify draught_size_engine() weight fix for efficient gasoline (40/L) vs standard diesel (20/L).
	var/obj/structure/engine/internal/gasoline/efficient/eff = new(locate(5, 5, 2))
	draught_size_engine(eff, 3000)
	var/obj/structure/engine/internal/diesel/dsl = new(locate(6, 5, 2))
	draught_size_engine(dsl, 6000)
	nb_check(eff.weight == 120 && dsl.weight == 120 && dsl.enginesize == 6000, "draught_size_engine sets 40/1000cc weight on efficient gasoline and 20/1000cc on marine diesel")
	qdel(eff)
	qdel(dsl)

/proc/nb_test_bridge_helm_and_roof_drop()
	var/obj/structure/hull_tiller/tiller = nb_build_hull(50, 20, 5, 3, "BridgeCruiser", EAST)
	var/datum/craft/ship = tiller.craft
	var/obj/structure/engine/internal/diesel/eng = nb_fit_scaled_engine(/obj/structure/engine/internal/diesel, 6000, locate(52, 21, 2))
	ship.set_anchor(FALSE)
	ship.fit_drives()

	// Build an upper bridge deck (storey 1) over (53, 21, 2) and (54, 21, 2).
	var/turf/bridge_turf = locate(53, 21, 2)
	var/turf/wing_turf = locate(54, 21, 2)
	hull_storey_roof_build(bridge_turf, 1, /obj/roof/wood)
	hull_storey_roof_build(wing_turf, 1, /obj/roof/wood)
	var/obj/structure/loft/upper_deck/deck1 = loft_at(bridge_turf, 1)
	var/obj/structure/loft/upper_deck/wing1 = loft_at(wing_turf, 1)
	nb_check(istype(deck1) && istype(wing1), "built storey-1 upper bridge deck above hull")

	var/obj/structure/bridge_helm/bhelm = new(bridge_turf)
	bhelm.anchored = TRUE
	bhelm.storey_fitting_put(1)

	var/obj/structure/bridge_helm/telegraph/tele = new(wing_turf)
	tele.anchored = TRUE
	tele.storey_fitting_put(1)

	var/mob/living/human/nb_probe/captain = new(wing_turf)
	captain.loft_board(wing1)
	var/mob/living/human/nb_probe/seaman = new(tiller.loc)

	nb_check(storey_of_own(bhelm) == 1 && bhelm.linked_tiller() == tiller && within_reach(captain, bhelm), "captain on storey 1 reaches storey-1 bridge wheelhouse helm linked to main-deck tiller")
	nb_check(ship.ledger.at_helm_or_oar(captain, tiller), "watchkeeping counts captain at elevated storey-1 bridge helm")

	// Captain on storey 1 rings Half Ahead and sets course via bridge helm.
	tiller.helm_choice(captain, "Half ahead", bhelm)
	nb_check(ship.speed == VESSEL_SPEED_HALF, "captain on storey-1 bridge helm rings Half Ahead on vessel below ([ship.speed])")
	var/spot_ok = steer_spot_from_helm(captain, locate(60, 26, 2))
	nb_check(spot_ok && isnum(ship.steer_to), "Ctrl+click steer_spot_from_helm works from storey-1 bridge helm (steer_to=[ship.steer_to])")

	// Topside conn lockout: seaman on storey 0 cannot override tiller while captain mans operational upper bridge.
	nb_check(craft_manned_upper_bridge(ship, seaman) == bhelm, "craft_manned_upper_bridge detects manned storey-1 bridge helm")
	tiller.helm_choice(seaman, "All stop", tiller)
	nb_check(ship.speed == VESSEL_SPEED_HALF, "topside conn priority blocks accidental storey-0 tiller override while bridge is manned")

	// Flood storey 1 to trip bridge breaker -> emergency control reverts to storey-0 tiller!
	var/pkey = ship.ledger.pressure_key(bridge_turf, 1)
	if (!ship.ledger.storey_water)
		ship.ledger.storey_water = list()
	ship.ledger.storey_water[pkey] = 0.40
	nb_check(!bhelm.hull_breaker_closed() && bhelm.breaker_tripped && isnull(craft_manned_upper_bridge(ship, seaman)), "flooding storey 1 trips bridge helm breaker and releases topside conn lockout")
	tiller.helm_choice(seaman, "All stop", tiller)
	nb_check(ship.speed == VESSEL_SPEED_STOP, "emergency steering reverts immediately to storey-0 main-deck tiller when upper bridge shorts")

	// Dry storey 1 and test multi-deck collapse drop: fittings and items on storey 1 must drop cleanly to storey 0.
	ship.ledger.storey_water.Cut()
	bhelm.breaker_tripped = FALSE
	var/obj/item/weapon/wrench/loose_wrench = new(bridge_turf)
	loose_wrench.loft_item_put_up(1)
	nb_check(storey_of_own(bhelm) == 1 && loose_wrench.loft_item, "before upper-deck collapse, bridge helm and wrench are on storey 1")
	hull_storey_roof_drop(bridge_turf, 1)
	nb_check(storey_of_own(bhelm) == 0 && !loose_wrench.loft_item, "collapsing upper deck drops storey-1 bridge helm and loose item cleanly to storey 0 instead of leaving them floating")

	qdel(loose_wrench)
	qdel(captain)
	qdel(seaman)
	qdel(bhelm)
	qdel(tele)
	qdel(eng.fueltank)
	qdel(eng)
	qdel(tiller)

/proc/nb_test_shipboard_desalination()
	// Lay a stationary dockside pier pipe at (49, 45, 2) immediately west of a 5x3 ship at (50..54, 44..46, 2).
	var/turf/pier_turf = locate(49, 45, 2)
	pier_turf.ChangeTurf(/turf/floor/wood)
	var/obj/structure/fluid_pipe/shore_pipe = new(pier_turf)
	shore_pipe.anchored = TRUE

	var/obj/structure/hull_tiller/tiller = nb_build_hull(50, 44, 5, 3, "DesalShip", EAST)
	var/datum/craft/ship = tiller.craft
	ship.set_anchor(FALSE)

	// Shipboard power generator at (52, 46, 2) cabled to sea_desalinator at (51, 45, 2).
	var/turf/gen_turf = locate(51, 46, 2)
	var/turf/desal_turf = locate(51, 45, 2)
	var/obj/structure/engine/internal/diesel/gen = nb_fit_scaled_engine(/obj/structure/engine/internal/diesel, 4000, gen_turf)
	var/obj/structure/sea_desalinator/desal = new(desal_turf)
	desal.anchored = TRUE

	var/obj/structure/cable/c_gen = new(gen_turf)
	var/obj/structure/cable/c_desal = new(desal_turf)
	gen.connections |= c_gen
	c_gen.connections |= list(gen, c_desal)
	c_desal.connections |= list(c_gen, desal)
	desal.powersource = c_desal
	c_gen.rebuild_supply()

	// Shipboard plumbing line: (50,45) pipe [touching shore_pipe at (49,45)] -> (51,45) desal + pipe -> (52,45) pipe + wrenched barrel -> (53,45) fluid_tank -> (54,45) water_tap.
	var/obj/structure/fluid_pipe/p0 = new(locate(50, 45, 2))
	var/obj/structure/fluid_pipe/p1 = new(locate(51, 45, 2))
	var/obj/structure/fluid_pipe/p2 = new(locate(52, 45, 2))
	p0.anchored = TRUE
	p1.anchored = TRUE
	p2.anchored = TRUE

	var/obj/item/weapon/reagent_containers/glass/barrel/modern/ship_barrel = new(locate(52, 44, 2))
	ship_barrel.pipe_fitting_direction = NORTH
	ship_barrel.pipe_connected = TRUE

	var/obj/structure/fluid_tank/hold_tank = new(locate(53, 45, 2))
	hold_tank.anchored = TRUE
	var/obj/structure/water_tap/galley_tap = new(locate(52, 46, 2))
	galley_tap.anchored = TRUE
	fluid_mark_dirty()

	// While alongside the pier, shore_pipe and p0 share one network.
	if (fluid_networks_dirty)
		fluid_rebuild_networks()
	var/datum/fluid_network/net_docked = fluid_network_of(desal)
	nb_check(net_docked && (shore_pipe in net_docked.pipes) && (hold_tank in net_docked.members) && (ship_barrel in net_docked.members), "alongside pier, shipboard plumbing and shore pipe join network cleanly")

	// Run 6 fluid ticks: desalinator draws seawater via sea-chest, strips salt, fills galley_tap (sink tier) first, and pumps surplus pure potable water into hold_tank!
	for (var/i = 1 to 10)
		factory_fluids_step()
	var/tank_water = hold_tank.reagents.get_reagent_amount("water")
	var/tank_salt = hold_tank.reagents.get_reagent_amount("sodiumchloride")
	nb_check(desal.powered && tank_water >= 30 && tank_salt == 0 && desal.clean_holder.get_reagent_amount("sodiumchloride") == 0, "powered desalinator draws seawater via hull sea-chest, strips 100% salt and pumps pure water into shipboard tank (water=[tank_water]u, salt=[tank_salt]u)")
	nb_check(galley_tap.reagents.get_reagent_amount("water") > 0 && galley_tap.wash_ready(), "shipboard galley water tap receives live potable water from desalinator network")

	// Move the ship 2 tiles east away from the pier: shore_pipe must sever immediately while on-hull pipes and piped barrel stay connected!
	var/moved1 = ship.body.move_to(51, 44, EAST)
	var/moved2 = ship.body.move_to(52, 44, EAST)
	if (fluid_networks_dirty)
		fluid_rebuild_networks()
	var/datum/fluid_network/net_underway = fluid_network_of(desal)
	nb_check(moved1 && moved2 && net_underway && !(shore_pipe in net_underway.pipes) && (hold_tank in net_underway.members) && ship_barrel.pipe_connected && (ship_barrel in net_underway.members), "moving ship underway immediately severs dockside shore pipe while keeping on-hull pipes, tank and piped barrel connected")

	// Pump another tick underway to prove continuous potable supply after hull translation.
	var/before_underway = hold_tank.reagents.get_reagent_amount("water")
	factory_fluids_step()
	nb_check(hold_tank.reagents.get_reagent_amount("water") > before_underway, "desalinator continues pumping potable water into shipboard tank while underway")

	// Top up hold_tank and desalinator clean buffer -> automatic idle cable-power release!
	hold_tank.reagents.add_reagent("water", hold_tank.reagents.get_free_space())
	desal.fresh_water = 250
	desal.sync_clean_holder()
	desal.desal_step()
	nb_check(!desal.powered && !c_desal.power_consumers[desal], "desalinator automatically releases cable power load when potable network is topped up")

	// Flood main hull compartment >= 25% -> flood-short breaker trips!
	hold_tank.reagents.remove_reagent("water", 100)
	desal.fresh_water = 100
	desal.sync_clean_holder()
	desal.desal_step()
	nb_check(desal.powered && !desal.breaker_tripped, "desalinator resumes drawing cable power when tank demand returns")
	ship.ledger.water = ship.ledger.capacity() * 0.35
	desal.desal_step()
	nb_check(desal.breaker_tripped && !desal.powered, "compartment flooding trips desalinator circuit breaker and cuts power")

	qdel(shore_pipe)
	qdel(ship_barrel)
	qdel(galley_tap)
	qdel(hold_tank)
	qdel(p0)
	qdel(p1)
	qdel(p2)
	qdel(desal)
	qdel(c_desal)
	qdel(c_gen)
	qdel(gen.fueltank)
	qdel(gen)
	qdel(tiller)

/proc/nb_run()
	var/caught = null
	try
		nb_test_tug_towing()
		nb_test_azimuth_and_waterjet()
		nb_test_large_draught_engines()
		nb_test_bridge_helm_and_roof_drop()
		nb_test_shipboard_desalination()
		probe_guard_finish()
	catch(var/exception/e)
		caught = "[e] [e.file]:[e.line]"
		nb_check(FALSE, "exception [caught]")
	var/verdict = probe_guard_verdict(caught)
	if (verdict)
		nb_failures = max(1, nb_failures)
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = nb_checks, "failures" = nb_failures, "failed_labels" = nb_failed_labels, "runtime_error" = nb_runtime_error, "verdict" = verdict, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		nb_setup_world()
	catch(var/exception/e)
		nb_check(FALSE, "setup exception [e] [e.file]:[e.line]")
	nb_run()
