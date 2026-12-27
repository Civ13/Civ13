// Bulk tanks, the transfer hose, the Kettle lander and the Lodge rover
// (space/tank_transfer.dm, lander_kettle.dm, surface_rovers_lodge.dm).
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/body_failures = 0
var/body_runtime_error = FALSE

/world/Error(exception/e)
	body_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"


/proc/body_check(condition, label)
	if (!condition)
		body_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/obj/map_metadata/lander_kettle_probe/New()
	return
/mob/living/human/kettle_probe/New()
	return
/mob/living/human/kettle_probe/Life()
	return
/mob/living/human/kettle_probe/pressure_suit_sealed()
	return TRUE

/proc/body_near(a, b)
	return abs(a - b) < 0.01

/proc/body_deck(x, y)
	for (var/turf/T in block(locate(x - 3, y - 3, 1), locate(x + 3, y + 3, 1)))
		T.ChangeTurf(/turf/floor/dirt/dust/regolith, FALSE, FALSE)

/proc/tank_checks()
	var/obj/structure/bulk_tank/A = new(locate(2, 2, 1))
	var/obj/structure/bulk_tank/B = new(locate(5, 2, 1))
	body_check(A.fill("water", 1000) == 600 && A.holds == "water" && A.icon_state == "tank_water", "the first fluid labels a tank and fills it to the brim")
	body_check(!A.fill("oxygen", 10) && !A.label("oxygen") && !A.fluid_demand("oxygen"), "a water tank takes no oxygen by hand, label or pipe")
	body_check(!B.fill("cholera", 10) && !B.holds, "a tank takes only bulk fluids")
	body_check(A.fluid_supply_tier() == FLUID_TIER_BUFFER && B.fluid_demand("water") == 600, "a bolted tank is a buffer on a pipe network")
	A.anchored = FALSE
	body_check(!A.fluid_supply_tier(), "an unbolted one is not")
	A.anchored = TRUE

	// The hose.
	var/obj/item/transfer_hose/H = new(locate(5, 3, 1))
	SET_WEAK_ON(H, source, A)
	body_check(!H.refusal(A, B) && H.start(B) && H.running && H.anchored && H.line, "the hose runs between two tanks in reach")
	// Everything rides off together: the line goes with the hose, and turns when they do.
	var/obj/line = H.line
	var/slant = line.pixel_x
	H.pump()
	H.forceMove(locate(5, 4, 1))
	body_check(H.line == line && line.loc == H.loc, "the line moves with its hose")
	H.forceMove(locate(3, 3, 1))
	sleep(3)
	body_check(H.line == line && line.loc == H.loc && line.pixel_x != slant, "and is drawn anew to where its source is ([slant], [line.pixel_x])")
	H.forceMove(locate(5, 3, 1))
	sleep(3)
	new /obj/structure/loft(H.loc)
	H.loft_item_put_up(1)
	H.draw_line()
	body_check(storey_of(H) == 1 && storey_of(line) == 1 && line.layer > 9 && line.layer < H.layer && line.invisibility == H.invisibility, "up on a storey it lies on that floor ([line.layer], [line.invisibility])")
	qdel(locate(/obj/structure/loft) in H.loc)
	H.loft_item = FALSE
	H.layer = initial(H.layer)
	H.invisibility = 0
	H.draw_line()
	body_check(!storey_of(line) && line.layer < 3, "and on the ground again")
	H.pump()
	body_check(body_near(A.level(), 580) && body_near(B.level(), 20) && B.holds == "water", "it moves ten units a second and loses none ([A.level()], [B.level()])")
	B.draw(1000)
	A.draw(585)
	H.pump()
	H.pump()
	body_check(!H.running && !H.source && !H.anchored, "it stops by itself when the source is empty")
	body_check(findtext(H.refusal(A, B), "empty"), "an empty source is refused")
	var/obj/structure/bulk_tank/O = new /obj/structure/bulk_tank/oxygen/full(locate(5, 5, 1))
	body_check(O.level() == 600 && findtext(H.refusal(O, B), "room"), "oxygen is refused by a water tank")
	var/obj/structure/bulk_tank/far = new(locate(17, 5, 1))
	body_check(findtext(H.refusal(O, far), "reach"), "so is a tank twelve tiles away")
	var/obj/structure/bulk_tank/mid = new(locate(14, 5, 1))
	body_check(!H.refusal(O, mid), "a tank nine tiles away is within the ten-tile hose reach")
	qdel(mid)
	var/obj/structure/bulk_tank/near = new(locate(8, 5, 1))
	H.loc = locate(8, 6, 1)
	SET_WEAK_ON(H, source, O)
	H.start(near)
	near.loc = locate(14, 5, 1)
	H.pump()
	body_check(!H.running && !H.line && !near.level(), "the hose pulls loose when what it fills moves off")
	// Stop and immediately restart must cancel the previous timer (no double-pump stacking).
	near.loc = locate(8, 5, 1)
	H.loc = locate(8, 6, 1)
	SET_WEAK_ON(H, source, O)
	H.start(near)
	H.stop(null)
	SET_WEAK_ON(H, source, O)
	H.start(near)
	sleep(12)
	body_check(body_near(near.level(), 10), "stopping and restarting a hose runs strictly one pump loop ([near.level()])")
	H.stop(null)
	near.draw(1000)
	O.fill("oxygen", 600)

	// Methalox plant hose interface (water in, methalox out).
	var/obj/structure/reagent_dispensers/propellant_plant/methalox/MP = new(locate(8, 8, 1))
	body_check(MP.hose_fits() && MP.hose_kind() == "methalox" && MP.hose_room("water") > 0, "methalox plant takes water in and gives methalox out by hose")
	MP.hose_move("water", 40)
	body_check(MP.ice == 2, "water pumped into the methalox plant loads ice feedstock ([MP.ice])")
	MP.reagents.add_reagent("methalox", 50)
	MP.hose_move("methalox", -10)
	body_check(body_near(MP.hose_level("methalox"), 40), "methalox draws out of the plant by hose ([MP.hose_level("methalox")])")
	qdel(MP)

	// Damage and patches.
	O.take_hit(60)
	body_check(O.level() == 600 && O.condition == 40, "a dented tank holds")
	O.take_hit(60)
	body_check(!O.level() && !O.hose_room("oxygen") && !O.fill("oxygen", 5), "a punctured one empties and takes nothing")

	// A suit tank and a container.
	var/obj/structure/bulk_tank/P = new /obj/structure/bulk_tank/oxygen/full(locate(11, 2, 1))
	var/obj/item/pressure_tank/S = new(locate(11, 3, 1))
	S.air_seconds = 0
	P.refill_suit_tank(S, null)
	body_check(S.refill_need() <= 0.01 && body_near(P.level(), 582), "a suit tank fills from an oxygen tank ([P.level()])")
	var/obj/item/weapon/reagent_containers/glass/barrel/can = new(locate(12, 2, 1))
	can.reagents.clear_reagents()
	can.reagents.add_reagent("methalox", 50)
	var/obj/structure/bulk_tank/M = new(locate(12, 3, 1))
	M.container_used(can, null)
	body_check(M.holds == "methalox" && M.level() == 50 && !can.reagents.total_volume, "a container pours into a tank")
	M.container_used(can, null)
	body_check(!M.level() && can.reagents.get_reagent_amount("methalox") == 50, "and an empty one fills from it")
	P.container_used(can, null)
	body_check(P.level() < 583 && P.holds == "oxygen", "methalox stays out of an oxygen tank")

	// Fuelling a craft by hose.
	var/obj/structure/crewed_lander/kettle/K = new(locate(17, 17, 1))
	body_check(K.hose_room("methalox") == 450 && !K.hose_room("rocket_propellant") && K.seats == 6 && K.vehicle_refusal("nowhere") == null, "the Kettle takes 450 methalox and no other fuel")
	K.hose_move("methalox", 450)
	body_check(K.sortie_ready() && K.fuel_kind == "methalox" && !K.hose_room("methalox"), "full, it can fly home again")
	var/obj/structure/crewed_lander/plain = new(locate(17, 15, 1))
	body_check(plain.hose_room("rocket_propellant") == 450 && !plain.craft, "the plain lander fuels by hose too")
	for (var/obj/thing in list(A, B, H, O, far, near, P, S, can, M, K, plain))
		qdel(thing)

/proc/payload_checks()
	var/list/flight = list("lander" = "moon-1", "landing" = list(1, 1), "surveyed" = 1, "rough" = 0, "craft" = "kettle")
	body_check(space_flight_payload_ok(flight), "a landing may name its craft")
	flight["craft"] = "teapot"
	body_check(!space_flight_payload_ok(flight), "an unknown craft is refused")
	flight["craft"] = 1
	body_check(!space_flight_payload_ok(flight), "so is one that is not text")
	body_check(!space_flight_payload_ok(list("lander" = "moon-1", "return" = 1, "craft" = "kettle")) && !space_flight_payload_ok(list("lander" = "moon-1", "orbit" = 1, "craft" = "kettle")) && !space_flight_payload_ok(list("craft" = "kettle")), "a flight home, to orbit or without a lander names no craft")
	body_check(space_cargo_type_allowed(/obj/item/rover_kit) && space_cargo_type_allowed(/obj/item/transfer_hose), "the hold carries a packed rover and a hose")

/proc/kettle_checks()
	body_deck(10, 10)
	var/obj/structure/landed_lander/kettle/K = new(locate(10, 10, 1))
	K.lander_id = "moon-1"
	K.ascent_ready = 1
	K.deploy()
	var/list/ring = K.hull_ring()
	var/hatches = 0
	for (var/turf/T in ring)
		if (istype(K.panel_on(T), /obj/structure/lander_hull/hatch))
			hatches++
	body_check(ring.len == 12 && hatches == 1 && !K.hull_breaches(), "twelve panels, one of them the hatch, seal the deck")
	var/bunks = 0
	for (var/obj/structure/bed/lander_bunk/B in range(1, K))
		bunks++
	body_check(bunks == 2, "two fold-down bunks stand on the Kettle deck ([bunks])")
	body_check(length(K.tanks()) == 4 && K.tank_level("oxygen") == 400 && K.tank_level("water") == 200 && K.tank_level("methalox") == 150 && K.can_lift_off(), "four tanks stand at the corners with a sortie's methalox")
	body_check(K.cabin().breathable() && K.cabin().volume == 9, "the cabin starts breathable")

	// Its dome, which a tilted screen shows to whoever is outside and not hidden by it.
	var/obj/structure/lander_dome/dome = K.part_at(0, 0, /obj/structure/lander_dome)
	body_check(dome && !dome.density && tilt_model_sides(dome.tilt_icon, dome.tilt_state) == 64 && tilt_model_sides(dome.tilt_icon, dome.tilt_low) == 1, "a dome with a picture for every side stands on it")
	body_check(isnull(K.tilt_cut(locate(10, 6, 1), 0)) && isnull(K.tilt_cut(locate(14, 10, 1), 0)) && isnull(K.tilt_cut(locate(10, 16, 1), 0)), "it shows from the front, from beside it and from well behind")
	var/list/cut = K.tilt_cut(locate(10, 9, 1), 0)
	body_check(length(cut) == 1 && cut[1] == dome, "whoever is inside sees no dome")
	cut = K.tilt_cut(locate(10, 13, 1), 0)
	body_check(length(cut) == 4 && (dome in cut) && (K.panel_on(locate(10, 12, 1)) in cut), "right behind it the dome and the wall there are left out")
	body_check(isnull(K.tilt_cut(locate(10, 13, 1), 180)) && length(K.tilt_cut(locate(10, 7, 1), 180)) == 4, "seen from the other side, behind is the hatch's side")
	qdel(dome)
	K.after_load()
	dome = K.part_at(0, 0, /obj/structure/lander_dome)
	body_check(dome, "one that landed before it had a dome gets it as it loads")

	// Life support.
	K.oxygen_reserve = 0
	K.power_seconds = 1000
	K.life_support(10, 6)
	body_check(body_near(K.oxygen_reserve + K.tank_level("oxygen"), 400 - 0.6) && K.oxygen_reserve > 200, "the oxygen tank refills the core's reserve and the crew breathe from it ([K.oxygen_reserve], [K.tank_level("oxygen")])")
	body_check(body_near(K.power_seconds, 990), "the four usual systems use a second of battery a second ([K.power_seconds])")
	K.toggle_system("scrubber", null)
	var/co2 = K.cabin().co2
	K.life_support(10, 6)
	body_check(K.cabin().co2 > co2, "with the scrubber off carbon dioxide builds up")
	K.toggle_system("scrubber", null)
	K.life_support(10, 0)
	body_check(K.cabin().co2 < co2 + 0.6, "and clears when it is back on")

	// The cracker and the fuel cell.
	K.toggle_system("cracker", null)
	var/water = K.tank_level("water")
	K.oxygen_reserve = K.reserve_cap()
	var/oxygen = K.tank_level("oxygen")
	K.life_support(10, 0)
	body_check(body_near(water - K.tank_level("water"), 0.4) && body_near(K.tank_level("oxygen") - oxygen, 0.8), "the cracker makes oxygen from water")
	K.toggle_system("cracker", null)
	K.toggle_system("cell", null)
	var/power = K.power_seconds
	K.life_support(10, 0)
	body_check(K.power_seconds < power && K.tank_level("methalox") == 150, "the fuel cell leaves the ascent propellant alone")
	// Emergency burn mode lets the fuel cell draw on ascent propellant when toggled.
	K.cell_emergency = TRUE
	power = K.power_seconds
	K.life_support(10, 0)
	body_check(body_near(K.power_seconds, power + 20) && body_near(K.tank_level("methalox"), 149.8), "in emergency burn mode the fuel cell draws on ascent methalox ([K.tank_level("methalox")])")
	K.cell_emergency = FALSE
	K.tank_fill("methalox", 100.2)
	power = K.power_seconds
	K.life_support(10, 0)
	body_check(body_near(K.power_seconds, power + 20) && body_near(K.tank_level("methalox"), 249.8), "with fuel to spare it charges the battery ([K.power_seconds - power])")
	K.toggle_system("cell", null)

	// Descent fuel continuity helper.
	K.apply_descent_fuel(200)
	body_check(body_near(K.tank_level("methalox"), 90) && !K.can_lift_off(), "apply_descent_fuel maps remaining descent fuel into methalox tanks ([K.tank_level("methalox")])")
	K.apply_descent_fuel(400)
	body_check(body_near(K.tank_level("methalox"), 180) && K.can_lift_off(), "generous descent fuel arrives ascent-ready ([K.tank_level("methalox")])")

	// Solar leaves.
	time_of_day = "Midday"
	K.toggle_system("leaves", null)
	body_check(length(K.leaves()) == 2 && K.sun_share() == 1, "two leaves unfold into the sun ([K.sun_share()])")
	power = K.power_seconds
	K.life_support(10, 0)
	body_check(body_near(K.power_seconds, power + 15), "in full sun they outrun the systems ([K.power_seconds - power])")
	K.power_seconds = LANDER_POWER_SECONDS
	K.life_support(10, 0)
	body_check(K.power_seconds == LANDER_POWER_SECONDS, "at full battery in midday sun the battery stays at 100% ([K.power_seconds])")
	time_of_day = "Night"
	power = K.power_seconds
	K.life_support(10, 0)
	body_check(body_near(K.power_seconds, power - 10), "at night they give nothing")
	K.toggle_system("leaves", null)
	body_check(!length(K.leaves()), "they fold away")
	K.power_seconds = 5
	K.life_support(10, 0)
	body_check(!K.power_seconds && findtext(K.system_state("heater"), "No power"), "a flat battery stops the systems")
	K.power_seconds = 5000

	// The hatch.
	var/obj/structure/lander_hull/hatch/D = K.panel_on(locate(10, 8, 1))
	var/mob/living/human/kettle_probe/H = new(locate(10, 9, 1))
	body_check(istype(D) && D.far_side(H) == locate(10, 7, 1) && D.way_clear(locate(10, 7, 1)), "from the deck the hatch leads outside")
	H.loc = locate(10, 7, 1)
	body_check(D.far_side(H) == locate(10, 9, 1), "and from outside onto the deck")
	H.loc = locate(9, 7, 1)
	body_check(!D.far_side(H), "only from right in front of it")
	body_check(!D.CanPass(H, get_turf(D)), "nobody walks through the hull")
	H.loc = locate(10, 9, 1)
	var/obj/structure/closet/crate/box = new(locate(10, 10, 1))
	H.pulling = box
	D.show_doors(TRUE, TRUE)
	body_check(D.icon_state == "hatch_opening" && D.tilt_low == "hatch_open_low", "both its doors swing open")
	spawn (0)
		D.walk_through(H, locate(10, 7, 1))
	sleep(2)
	body_check(H.loc == D.loc && box.loc == locate(10, 9, 1), "whoever goes through steps into the lock, with what they pull behind them")
	sleep(20)
	body_check(H.loc == locate(10, 7, 1) && box.loc == H.loc, "and out on the far side, where that follows")
	// The far side blocked, or the pull let go, while they are in the lock.
	H.pulling = null
	box.loc = locate(10, 7, 1)
	H.loc = locate(10, 9, 1)
	D.walk_through(H, locate(10, 7, 1))
	body_check(H.loc == locate(10, 9, 1), "a far side blocked meanwhile sends them back")
	box.loc = locate(10, 10, 1)
	H.pulling = box
	spawn (0)
		D.walk_through(H, locate(10, 7, 1))
	sleep(2)
	H.pulling = null
	sleep(20)
	body_check(H.loc == locate(10, 7, 1) && box.loc == locate(10, 9, 1), "what they let go of in the lock stays behind")
	D.cycling = TRUE
	D.shut_doors()
	body_check(D.icon_state == "hatch_closing" && D.cycling, "the lock stays taken while its doors swing shut")
	sleep(10)
	body_check(D.icon_state == "hatch" && D.tilt_low == "hatch_low" && !D.cycling, "and is free once they are")
	D.cycling = TRUE
	D.cycle_timeout(D.cycle_token)
	body_check(!D.cycling && D.icon_state == "hatch", "a cycle timeout frees a jammed hatch")
	H.pulling = null
	qdel(box)

	// Kettle suit service & drinking water.
	var/obj/item/clothing/suit/pressure_suit/KS = new(H)
	var/obj/item/clothing/head/pressure_helmet/KM = new(H)
	var/obj/item/pressure_tank/KA = new(H)
	H.wear_suit = KS
	H.head = KM
	H.back = KA
	KS.heater_charge = 100
	KA.air_seconds = 60
	var/pre_pow = K.power_seconds
	var/list/svc = K.service_suit(H)
	body_check(svc["o2_added"] > 0 && svc["heat_added"] > 0 && KA.air_seconds == SUIT_TANK_SECONDS && KS.heater_charge == SUIT_HEATER_SECONDS && K.power_seconds < pre_pow, "Kettle services worn suit air tank and heater battery")
	body_check(!K.drink_water(H), "helmet blocks drinking from Kettle water tap")
	H.head = null
	H.species = new /datum/species/human
	H.ingested = new /datum/reagents(100, H)
	var/pre_water = K.tank_level("water")
	body_check(K.drink_water(H) > 0 && K.tank_level("water") < pre_water, "crew can drink water directly from the Kettle with helmet off")
	qdel(H.ingested)
	H.ingested = null
	H.species = null
	H.wear_suit = null
	H.back = null
	qdel(KS)
	qdel(KM)
	qdel(KA)
	H.loc = null

	// Breaches and inert repressurization (DESCENT_WRECK recovery).
	var/obj/structure/lander_hull/P = K.panel_on(locate(9, 12, 1))
	var/obj/structure/lander_hull/P2 = K.panel_on(locate(10, 12, 1))
	var/obj/structure/lander_hull/P3 = K.panel_on(locate(11, 12, 1))
	P.take_hit(200)
	var/air = K.cabin().inert
	K.life_support(10, 0)
	body_check(K.hull_breaches() == 1 && K.cabin().inert < air && findtext(K.deorbit_refusal(null), "hull") + findtext(K.deorbit_refusal(null), "way home"), "a holed panel lets the air out and keeps it down")
	P2.take_hit(200)
	P3.take_hit(200)
	for (var/i in 1 to 4)
		K.life_support(10, 0)
	body_check(K.hull_breaches() == 3 && !K.cabin().breathable(), "three wreck breaches depressurise the cabin")
	P.condition = 100
	P2.condition = 100
	P3.condition = 100
	body_check(!K.hull_breaches(), "patched panels seal the hull")
	for (var/i in 1 to 10)
		K.life_support(10, 0)
	body_check(K.cabin().breathable() && K.cabin().pressure_kpa() >= 60, "once sealed and powered, the Kettle repressurises inert gas back to breathable ([round(K.cabin().pressure_kpa())] kPa)")

	// The windows.
	body_check(K.lander_rows().len == 6 && K.lander_sections(null).len == 4, "the window adds the hull, the systems and the tanks")
	body_check(("system" in K.ui_actions()) && ("job" in K.ui_actions()), "its buttons are known")

	// Two craft ids at once and the deck lookups.
	var/turf/floor/lander_deck/deck = locate(9, 9, 1)
	body_check(istype(deck) && deck.lander() == K && !istype(locate(8, 10, 1), /turf/floor/lander_deck), "the deck is the three by three inside the hull")
	K.spend()
	body_check(QDELETED(dome), "its dome leaves with it")
	var/left = 0
	for (var/turf/T in block(locate(6, 6, 1), locate(14, 14, 1)))
		for (var/obj/structure/S in T)
			if (istype(S, /obj/structure/lander_hull) || istype(S, /obj/structure/bulk_tank) || istype(S, /obj/structure/lander_leg) || istype(S, /obj/structure/bed))
				left++
	body_check(!left && !istype(locate(10, 10, 1), /turf/floor/lander_deck), "lift-off takes the hull, tanks and legs with it")

	// Clear ground for five by five.
	body_check(space_deck_clear(10, 10, 1, 2), "open ground is clear")
	new /obj/structure/bulk_tank(locate(12, 12, 1))
	body_check(!space_deck_clear(10, 10, 1, 2) && space_deck_clear(10, 10, 1), "something at the corner blocks a wide craft and not a plain one")
	qdel(locate(/obj/structure/bulk_tank) in locate(12, 12, 1))

/proc/lodge_checks()
	var/obj/structure/car_workshop/rover_bay/bay = new(locate(1, 1, 1))
	body_check(bay.model_size("Lodge rover") == 5 && bay.costs("Lodge rover")["steel"] == 110 && bay.model_size("Sealed rover") == 4, "the rover bay builds the Lodge")
	qdel(bay)
	body_deck(10, 10)
	body_deck(5, 5)
	var/obj/item/rover_kit/kit = new(locate(4, 4, 1))
	body_check(kit.unfold_clear(locate(4, 4, 1), car_workshop_prototype(/obj/structure/car_workshop/rover_bay)), "the ground is clear")
	var/obj/structure/vehicleparts/axis/car/rover_sealed/lodge/A = kit.unfold(locate(4, 4, 1))
	body_check(istype(A), "the kit unfolds into a Lodge")
	if (!istype(A))
		return
	body_check(!(locate(/obj/structure/car_workshop) in locate(4, 4, 1)), "and leaves no bay behind")
	body_check(length(A.cabin_frames()) == 4 && A.cabin_volume() == 4, "four frames are cabin, two bonnet and four bed ([length(A.cabin_frames())])")
	body_check(A.battery_charge() == 450 && A.cabin().breathable(), "it starts charged with a full cabin ([A.battery_charge()])")
	body_check(abs(A.side_balance()) <= 0.15, "Lodge side balance is level ([round(A.side_balance(), 0.01)])")
	var/obj/structure/engine/internal/ED = A.engine
	body_check(istype(ED) && ED.start_fuel_needed() == 2 && body_near(A.drive_fuel_per_tile(), 0.15), "electric drive has low start floor and meaningful range burn")
	var/obj/structure/vehicleparts/frame/front = null
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		if (F.front_frame())
			front = F
			break
	A.engine.on = TRUE
	A.refresh_headlights()
	body_check(front && front.electrics_vehicle() && !A.uses_starter() && front.headlight == 1 && A.headlights_powered(), "Lodge has factory headlights and jack/wrench electrics without lead-acid starter")
	A.engine.on = FALSE
	A.refresh_headlights()
	body_check(length(A.oxygen_tanks()) == 1, "one oxygen tank rides on the bed")
	var/tanks = 0
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		for (var/obj/structure/bulk_tank/T in F.loc)
			tanks++
	body_check(tanks == 3, "with a water tank and a haul tank")
	A.oxygen_reserve = 100
	A.cabin_step(2, 1)
	var/obj/structure/bulk_tank/O = A.oxygen_tanks()[1]
	body_check(O.level() < 200 && A.oxygen_reserve > 143, "the tank tops the cabin's reserve up ([O.level()])")
	// Smashed window counts as a cabin breach, and welding the breach repressurises inert gas.
	var/obj/structure/vehicleparts/frame/win_frame = null
	for (var/obj/structure/vehicleparts/frame/F in A.cabin_frames())
		if (istype(F, /obj/structure/vehicleparts/frame/car/wyoming/rbc/rover/lodge) && length(F.glass_sides()))
			win_frame = F
			break
	if (win_frame)
		var/side = win_frame.glass_sides()[1]
		win_frame.smash_glass(side)
		body_check(A.cabin_breaches() == 1, "a smashed Lodge window counts as a cabin breach ([A.cabin_breaches()])")
		A.cabin().inert = 10 * A.cabin_volume()
		win_frame.mend_breach(side)
		body_check(A.cabin_breaches() == 0, "welding the breach reseals the Lodge")
		for (var/i in 1 to 10)
			A.cabin_step(10, 0)
		body_check(A.cabin().breathable() && A.cabin().pressure_kpa() >= 60, "sealed Lodge repressurises inert gas back to breathable ([round(A.cabin().pressure_kpa())] kPa)")
	// Cabin power switch stops battery drain and bed O2 draw.
	A.cabin_power = FALSE
	var/chg = A.battery_charge()
	A.oxygen_reserve = 100
	var/bed_o2 = O.level()
	A.cabin_step(10, 0)
	body_check(A.battery_charge() == chg && O.level() == bed_o2, "switching cabin power off halts battery and bed O2 draw")
	A.cabin_power = TRUE
	var/mob/living/human/kettle_probe/H = new(null)
	var/obj/structure/vehicleparts/frame/cab = A.cabin_frames()[1]
	H.loc = get_turf(cab)
	body_check(!!H.rover_cabin(), "someone in the cabin has its air")
	if (front)
		H.loc = get_turf(front)
		body_check(!H.rover_cabin(), "someone on the front engine bonnet does not get cabin air")
	H.loc = get_turf(O)
	body_check(!H.rover_cabin(), "someone on the bed has not")
	// Crater rubble does not scrape passengers riding inside the Lodge cabin.
	var/turf/cab_turf = get_turf(cab)
	cab_turf = cab_turf.ChangeTurf(/turf/floor/dirt/dust/regolith/crater, FALSE, FALSE)
	var/obj/item/clothing/suit/pressure_suit/LS = new(H)
	H.wear_suit = LS
	H.loc = cab_turf
	for (var/i in 1 to 100)
		cab_turf.Entered(H, null)
	body_check(LS.integrity == SUIT_INTEGRITY_MAX, "riding inside the Lodge over crater floor never scrapes suits ([LS.integrity])")
	H.wear_suit = null
	qdel(LS)
	H.loc = null
	A.body_refresh()
	var/lodge = 0
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		var/list/look = F.body_look()
		if (look && look[1] == "lodge")
			lodge++
	body_check(lodge == 10, "all ten frames draw the Lodge's own body ([lodge])")
	A.add_transporting(FALSE)
	body_check((O in A.transporting) && !O.fluid_demand_tier(), "the tanks ride along")
	var/obj/structure/rover_cabin_panel/P = null
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		P = P || (locate(/obj/structure/rover_cabin_panel) in F.loc)
	body_check(P && P.rover() == A && P.hose_fits(), "a hose couples to the cabin panel")
	// Lodge cabin panel services suit air tank and heater battery.
	var/obj/item/clothing/suit/pressure_suit/RS = new(H)
	var/obj/item/pressure_tank/RA = new(H)
	H.wear_suit = RS
	H.back = RA
	RS.heater_charge = 100
	RA.air_seconds = 60
	var/list/rsvc = P.service_suit(H, A)
	body_check(rsvc["o2_added"] > 0 && rsvc["heat_added"] > 0 && RA.air_seconds == SUIT_TANK_SECONDS && RS.heater_charge == SUIT_HEATER_SECONDS, "Lodge cabin panel services worn suit O2 and heater")
	H.wear_suit = null
	H.back = null
	qdel(RS)
	qdel(RA)

/proc/suit_and_ledger_checks()
	body_check(SUIT_LIFE_SECONDS == 1, "suit tick matches 1s mob Life interval")
	var/mob/living/human/kettle_probe/H = new(locate(2, 2, 1))
	var/obj/item/clothing/suit/pressure_suit/S = new(H)
	var/obj/item/clothing/head/pressure_helmet/M = new(H)
	H.wear_suit = S
	H.head = M
	body_check(H.check_mouth_coverage() == M && H.blocks_chemical_smoke() && !M.ripable && M.brightness_on == 5, "pressure helmet blocks mouth/smoke, is unrippable, and carries a headlamp")
	// Suit heater skips drain in a comfortable 18 C cabin and drains outside at -60 C.
	var/before_h = S.heater_charge
	body_check(H.pressure_suit_temperature_c(18) == 18 && S.heater_charge == before_h, "suit heater does not drain inside a warm 18 C cabin")
	body_check(H.pressure_suit_temperature_c(-60) == SUIT_ROOM_C && S.heater_charge == before_h - SUIT_LIFE_SECONDS, "suit heater warms and drains at -60 C")
	H.wear_suit = null
	H.head = null
	qdel(S)
	qdel(M)
	H.loc = null
	// Exponential breach decay in habitat_ledger is cadence-independent (5x2s == 1x10s).
	var/datum/habitat_ledger/L1 = new(9)
	var/datum/habitat_ledger/L2 = new(9)
	L1.add_gas(189, 0, 711)
	L2.add_gas(189, 0, 711)
	L1.advance(10, 0, 3)
	for (var/i in 1 to 5)
		L2.advance(2, 0, 3)
	body_check(body_near(L1.inert, L2.inert) && body_near(L1.oxygen, L2.oxygen), "exponential breach venting matches across 2s and 10s step sizes ([L1.inert], [L2.inert])")

/proc/body_checks()
	for (var/x = 1 to world.maxx)
		for (var/y = 1 to world.maxy)
			new /turf/floor/plating(locate(x, y, 1))
	tank_checks()
	payload_checks()
	kettle_checks()
	lodge_checks()
	suit_and_ledger_checks()
	reload_checks()

/// Saves and loads thing as the world save does, and returns the loaded copy on T.
/proc/body_reload(obj/thing, turf/T)
	var/static/count = 0
	var/savefile/S = new("body-reload-[++count].sav")
	S["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(S, thing, 1)
	map_storage.clear_bookkeeping()
	var/obj/loaded = ref ? map_storage.Load_Entry(S, ref, starting_loc = T) : null
	if (loaded)
		loaded.after_load()
	return loaded

/proc/reload_checks()
	var/obj/structure/bulk_tank/rover/oxygen/O = new(locate(2, 18, 1))
	O.draw(150)
	O.condition = 60
	var/obj/structure/bulk_tank/rover/oxygen/loaded = body_reload(O, locate(3, 18, 1))
	body_check(istype(loaded) && loaded.level() == 50 && loaded.holds == "oxygen" && loaded.condition == 60, "a part-empty rover tank reloads as it was ([loaded?.level()])")
	var/obj/structure/bulk_tank/oxygen/full/F = new(locate(4, 18, 1))
	F.draw(600)
	F.label("water")
	F.fill("water", 70)
	var/obj/structure/bulk_tank/refilled = body_reload(F, locate(5, 18, 1))
	body_check(istype(refilled) && refilled.level() == 70 && refilled.holds == "water", "a relabelled tank keeps its new contents ([refilled?.level()] [refilled?.holds])")
	var/obj/structure/landed_lander/kettle/K = new(locate(10, 10, 1))
	K.lander_id = "moon-9"
	K.fill_reserves()
	K.systems_on = list("oxygen", "cracker")
	K.power_seconds = 1234
	K.oxygen_reserve = 321
	var/obj/structure/landed_lander/kettle/K2 = body_reload(K, locate(10, 10, 1))
	body_check(istype(K2) && K2.lander_id == "moon-9" && K2.power_seconds == 1234 && K2.oxygen_reserve == 321 && K2.system_on("cracker") && !K2.system_on("heater"), "a landed Kettle keeps its reserves and switches")
	var/obj/structure/lander_hull/hatch/P = new(locate(10, 8, 1))
	P.condition = 0
	P.dir = SOUTH
	P.show_doors(TRUE)
	var/obj/structure/lander_hull/hatch/P2 = body_reload(P, locate(10, 8, 1))
	body_check(istype(P2) && P2.condition == 0 && P2.dir == SOUTH && P2.icon_state == "hatch" && P2.tilt_low == "hatch_low", "a holed hatch reloads holed, shut and facing out")
	var/obj/structure/lander_leaf/L = new(locate(13, 10, 1))
	L.dir = EAST
	var/obj/structure/lander_leaf/L2 = body_reload(L, locate(13, 10, 1))
	body_check(istype(L2) && L2.dir == EAST, "so does a solar leaf")
	var/obj/item/transfer_hose/H = new(locate(6, 18, 1))
	SET_WEAK_ON(H, source, O)
	SET_WEAK_ON(H, target, F)
	H.running = TRUE
	var/obj/item/transfer_hose/H2 = body_reload(H, locate(7, 18, 1))
	body_check(istype(H2) && !H2.source && !H2.target && !H2.running, "a hose reloads uncoupled")
	H.running = FALSE
	qdel(F)
	body_check(!H.target && H.source == O, "a coupled hose lets go of a tank that is gone")
	for (var/obj/thing in list(O, loaded, F, refilled, K, K2, P, P2, L, L2, H, H2))
		qdel(thing)

/proc/body_run()
	try
		body_checks()
	catch(var/exception/e)
		body_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = body_failures, "runtime_error" = body_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/lander_kettle_probe
		initialize_chemical_reagents()
		initialize_chemical_reactions()
		start_timers()
	catch(var/exception/e)
		body_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		body_run()
