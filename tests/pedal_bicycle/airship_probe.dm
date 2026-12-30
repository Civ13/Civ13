// Headless full-game pedal airship regression. ride.py --probe airship_probe.dm
// appends it to a temporary copy of civ13.dme. A rider boards a landed
// airship, finds the propeller useless on the ground, rises into the sky
// storey of the level it stands on (aircraft_surface_flight.dm), pedals
// across it over the ground, hovers, is refused a dismount and a descent onto
// water, sinks back to dry ground and gets off. Further legs cover the lift limit, an upper
// storey in the way, loose things on its tile, a forced set-down, and ground
// fire holing, sinking and burning it (pedal_airship_combat.dm).
// Production code runs unchanged; this file only drives it and records.
var/global/datum/pedal_airship_probe/pedal_airship_probe = new

/mob/living/human/pedal_airship_actor/ssd_check()
	return FALSE

// A roof with no building behind it: it stands where the probe puts it.
/obj/roof/pedal_airship_probe_roof/New()
	return

/datum/pedal_airship_probe
	var/list/notes = list()
	var/list/problems = list()

/datum/pedal_airship_probe/New()
	if(!all_species || !all_species.len)
		makeDatumRefLists()
	if(!config)
		load_configuration()
		initialize_chemical_reagents()
		initialize_chemical_reactions()
	if(config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	spawn(10)
		run_probe()

/datum/pedal_airship_probe/proc/ready()
	return ticker && processScheduler && ticker.current_state >= GAME_STATE_PREGAME

/datum/pedal_airship_probe/proc/playing()
	return ticker && ticker.current_state == GAME_STATE_PLAYING

/datum/pedal_airship_probe/proc/sky_ready()
	// A map whose houses go up in storeys keeps no standing upper level.
	return building_standing_present() || !building_standing_wanted()

/datum/pedal_airship_probe/proc/wait_for(proc_name, limit)
	var/until = world.time + limit
	while(!call(src, proc_name)())
		if(world.time > until)
			throw EXCEPTION("timeout waiting for [proc_name]")
		sleep(5)

/datum/pedal_airship_probe/proc/expect(condition, text)
	if(!condition)
		problems += text

// Clear grass to fly over. The sky storey is the same level (sky_z is centre.z).
/datum/pedal_airship_probe/proc/prepare(turf/centre, sky_z)
	for(var/dx = -14 to 14)
		for(var/dy = -14 to 14)
			var/turf/T = locate(centre.x + dx, centre.y + dy, centre.z)
			if(!T)
				return FALSE
			for(var/atom/movable/A in T)
				if(A.density || ismob(A) || istype(A, /obj/structure) || istype(A, /obj/covers) || istype(A, /obj/roof))
					A.loc = null // Fixture ground only; immediate, unlike queued qdel.
			if(T.type != /turf/floor/grass)
				T = new /turf/floor/grass(T)
	sleep(10)
	return TRUE

/datum/pedal_airship_probe/proc/board(turf/start, load = 0)
	var/obj/structure/vehicle/bicycle/airship/V = new(start)
	V.dir = EAST
	var/mob/living/human/pedal_airship_actor/R = new(start)
	R.m_intent = "walk"
	R.a_intent = I_HELP
	sleep(5)
	if(load)
		var/obj/item/weapon/wrench/cargo = new(R)
		cargo.weight = load
	R.dir = EAST
	V.MouseDrop_T(R, R)
	if(V.driver != R)
		throw EXCEPTION("rider did not take the tiller")
	R.dir = EAST
	return V

/datum/pedal_airship_probe/proc/discard(obj/structure/vehicle/bicycle/airship/V)
	var/mob/living/human/R = V.driver
	qdel(V)
	if(R)
		R.loc = null
	sleep(5)

/datum/pedal_airship_probe/proc/flight(turf/start, sky_z)
	var/obj/structure/vehicle/bicycle/airship/V = board(start)
	var/mob/living/human/R = V.driver
	var/obj/item/vehicleparts/wheel/handle/bicycle/airship/tiller = R.get_active_hand()
	expect(istype(tiller), "no tiller in hand")
	expect(V.overlays.len, "no rider overlay when boarded")
	expect(R.pixel_y == 0, "rider raised [R.pixel_y] in the basket")
	// On the ground the propeller does nothing.
	tiller.attack_self(R)
	sleep(10)
	expect(!V.moving && V.loc == start, "pedaled along the ground")
	// Rise.
	// Too tired to pedal it up (checked before the climb starts).
	var/rested = R.stats["stamina"][1]
	R.stats["stamina"][1] = 3
	tiller.secondary_attack_self(R)
	expect(!V.aloft && V.z == start.z, "rose while exhausted")
	R.stats["stamina"][1] = rested
	tiller.secondary_attack_self(R)
	expect(V.aloft && V.aloft_on_surface() && V.loc == start, "did not rise: aloft [V.aloft] at [V.x],[V.y],[V.z]")
	expect(R.loc == V.loc && R.buckled == V && V.driver == R, "rider not carried up")
	expect(V.aloft_in == V && aloft_aboard(R) && storey_of(R) == AIRCRAFT_SKY_STOREY && V.plane == ROOF_PLANE, "it and its rider are not in the sky storey")
	// Someone on the ground under it neither reaches the rider nor is reached.
	var/mob/living/human/pedal_airship_actor/walker = new(locate(start.x, start.y + 1, start.z))
	sleep(2)
	expect(!walker.Adjacent(R) && !R.Adjacent(walker), "reached between the ground and the gondola")
	walker.loc = null
	expect(R.getBruteLoss() == 0, "rider hurt rising")
	expect(V in aloft_pedal_airships, "not listed aloft")
	expect(V.shadow_turf == start && (V.shadow in start.vis_contents), "no shadow below")
	var/turf_views = 0
	for(var/turf/T in range(11, V.loc))
		for(var/atom/movable/D in T.vis_contents)
			if(isturf(D))
				turf_views++
			for(var/atom/W in D.vis_contents)
				if(isturf(W))
					turf_views++
	expect(!turf_views, "[turf_views] ground turfs drawn through vis_contents; the open-air view shows the ground")
	sleep(10)
	expect(V.aloft && aloft_aboard(R), "fell while hovering")
	// Fly east.
	tiller.attack_self(R)
	expect(V.moving, "pedaling did not start aloft")
	var/lastx = V.x
	var/first_arrival = null
	var/last_arrival = null
	var/arrivals = 0
	var/together = TRUE
	var/until = world.time + 300
	while(world.time < until && V.x - start.x < 6 && V.moving)
		sleep(world.tick_lag)
		if(V.x != lastx)
			lastx = V.x
			arrivals++
			if(isnull(first_arrival))
				first_arrival = world.time
			last_arrival = world.time
			if(R.loc != V.loc || !aloft_aboard(R) || R.glide_size != V.glide_size)
				together = FALSE
	var/interval = arrivals > 1 ? (last_arrival - first_arrival) / (arrivals - 1) : null
	notes["interval"] = interval
	notes["set_delay"] = V.vehicle_m_delay
	expect(V.x - start.x >= 6, "flew only [V.x - start.x] tiles")
	expect(together, "rider left behind in flight")
	var/expected_delay = V.airship_flight_delay(V.pedal_fastest, EAST)
	expect(V.vehicle_m_delay == expected_delay && expected_delay <= 3.0 && !isnull(interval) && abs(interval - expected_delay) <= world.tick_lag / 2, "[interval] ds per tile, expected [expected_delay]")
	var/turf/under = locate(V.x, V.y, start.z)
	expect(V.shadow_turf == under && !(V.shadow in start.vis_contents), "shadow did not follow")
	// Brake: it hangs where it is.
	tiller.secondary_attack_self(R)
	expect(!V.moving && V.aloft, "brake did not stop it in the air")
	var/turf/hung = V.loc
	sleep(15)
	expect(V.loc == hung && R.loc == hung, "drifted or fell after braking")
	// No getting off up here.
	V.attack_hand(R)
	sleep(5)
	expect(V.driver == R && R.buckled == V && aloft_aboard(R), "got off in the air")
	// Loose things on its tile are not held: what the rider lets go falls.
	var/obj/item/weapon/wrench/dropped = new(null)
	dropped.forceMove(V.loc)
	expect(!aloft_aboard(dropped), "a loose item hung in the air")
	dropped.loc = null
	// Water below: no settling.
	var/under_type = under.type
	under = new /turf/floor/beach/water(under)
	tiller.secondary_attack_self(R)
	expect(V.aloft && aloft_aboard(R), "sank onto water")
	under = new under_type(under)
	// Dry ground: sink, then get off.
	V.update_flight_visuals()
	tiller.secondary_attack_self(R)
	expect(!V.aloft && V.loc == under && R.loc == under && V.driver == R, "did not sink to the ground: aloft [V.aloft] z [V.z]")
	expect(!V.aloft_in && !R.aloft_in && V.plane == initial(V.plane), "landed but still in the sky storey")
	expect(R.getBruteLoss() == 0 && V.health >= 100, "landing did damage")
	expect(!(V in aloft_pedal_airships) && !V.shadow_turf && !V.shadow, "flight visuals left behind after landing")
	V.attack_hand(R)
	sleep(15)
	expect(!V.driver && !R.buckled && tiller.loc == V && !V.overlays.len, "did not get off on the ground")
	qdel(V)
	R.loc = null
	sleep(5)

/datum/pedal_airship_probe/proc/overloaded(turf/start, sky_z)
	var/obj/structure/vehicle/bicycle/airship/V = board(start, 200)
	var/mob/living/human/R = V.driver
	var/obj/item/vehicleparts/wheel/handle/bicycle/airship/tiller = R.get_active_hand()
	tiller.secondary_attack_self(R)
	expect(!V.aloft && V.z == start.z, "lifted more than the rider can carry")
	discard(V)
	// A load the rider can carry lifts, and flies slower.
	V = board(start, 30)
	R = V.driver
	tiller = R.get_active_hand()
	tiller.secondary_attack_self(R)
	expect(V.aloft, "a moderate load did not lift")
	tiller.attack_self(R)
	sleep(40)
	notes["loaded_delay"] = V.vehicle_m_delay
	var/unloaded_delay = V.airship_flight_delay(V.pedal_fastest, EAST)
	expect(V.vehicle_m_delay > unloaded_delay && V.vehicle_m_delay <= 12 && V.x > start.x, "loaded pace [V.vehicle_m_delay] vs unloaded [unloaded_delay], moved [V.x - start.x]")
	discard(V)

/datum/pedal_airship_probe/proc/blocked(turf/start, sky_z)
	var/obj/structure/vehicle/bicycle/airship/V = board(start)
	var/mob/living/human/R = V.driver
	var/obj/item/vehicleparts/wheel/handle/bicycle/airship/tiller = R.get_active_hand()
	// A roof three tiles ahead; someone on the ground passes under.
	var/obj/roof/floor = new /obj/roof/pedal_airship_probe_roof(locate(start.x + 3, start.y, sky_z))
	var/mob/living/human/pedal_airship_actor/under = new(locate(start.x + 1, start.y, start.z))
	sleep(2)
	tiller.secondary_attack_self(R)
	tiller.attack_self(R)
	sleep(60)
	expect(V.aloft && V.x == start.x + 2 && !V.moving && R.getBruteLoss() == 0, "roof ahead: at +[V.x - start.x], moving [V.moving]")
	expect(under.loc == locate(start.x + 1, start.y, start.z) && !aloft_aboard(under), "the person it flew over moved or went aboard")
	under.loc = null
	// A roof overhead stops the rise.
	floor.loc = null
	discard(V)
	V = board(start)
	R = V.driver
	tiller = R.get_active_hand()
	floor = new /obj/roof/pedal_airship_probe_roof(locate(start.x, start.y, sky_z))
	tiller.secondary_attack_self(R)
	expect(!V.aloft && V.z == start.z, "rose through a roof")
	floor.loc = null
	discard(V)

/datum/pedal_airship_probe/proc/forced(turf/start, sky_z)
	var/obj/structure/vehicle/bicycle/airship/V = board(start)
	var/mob/living/human/R = V.driver
	var/obj/item/vehicleparts/wheel/handle/bicycle/airship/tiller = R.get_active_hand()
	tiller.secondary_attack_self(R)
	expect(V.aloft, "forced: did not rise")
	// The rider is pulled from the seat in mid air: both come down unhurt.
	V.unbuckle_mob()
	expect(!V.aloft && V.z == start.z && R.z == start.z && R.getBruteLoss() == 0 && !V.driver, "forced set-down: aloft [V.aloft], airship z [V.z], rider z [R.z], brute [R.getBruteLoss()]")
	expect(!V.shadow_turf && !(V in aloft_pedal_airships), "forced set-down left visuals")
	qdel(V)
	R.loc = null
	sleep(5)
	// Over water with dry ground nearby it drifts to the dry ground.
	V = board(start)
	R = V.driver
	tiller = R.get_active_hand()
	tiller.secondary_attack_self(R)
	var/turf/G = new /turf/floor/beach/water(start)
	V.driver_died(R)
	expect(!V.aloft && V.z == start.z && V.loc != G && get_dist(V, G) == 1, "set-down over water landed at [V.x],[V.y],[V.z]")
	expect(!V.driver && R.z == start.z, "dead rider left in the air")
	G = new /turf/floor/grass(G)
	qdel(V)
	R.loc = null
	// Destroyed in the air: the rider comes down unhurt.
	V = board(start)
	R = V.driver
	tiller = R.get_active_hand()
	tiller.secondary_attack_self(R)
	qdel(V)
	sleep(5)
	expect(R.z == start.z && R.getBruteLoss() == 0 && !R.buckled, "rider of a destroyed airship at z [R.z], brute [R.getBruteLoss()]")
	R.loc = null

// Shoots at it from the ground until something counts, at most tries times.
/datum/pedal_airship_probe/proc/shoot(obj/structure/vehicle/bicycle/airship/V, path, mob/firer, tries = 60)
	var/turf/G = V.ground_turf()
	for(var/i = 1 to tries)
		var/obj/item/projectile/P = new path(null)
		P.firer = firer
		var/atom/hit = pedal_airship_overhead_fire(P, G)
		qdel(P)
		if(hit)
			return hit
	return null

/datum/pedal_airship_probe/proc/combat(turf/start, sky_z)
	var/obj/structure/vehicle/bicycle/airship/V = board(start)
	var/mob/living/human/R = V.driver
	var/obj/item/vehicleparts/wheel/handle/bicycle/airship/tiller = R.get_active_hand()
	tiller.secondary_attack_self(R)
	expect(V.aloft, "combat: did not rise")
	// Its own rider's shots never strike it.
	expect(!shoot(V, /obj/item/projectile/bullet/rifle/musketball, R, 40), "the rider's own shot hit the airship")
	// Ground fire holes the bag; at four holes it sinks, nobody hurt.
	var/shots = 0
	while(V.aloft && shots < 200)
		shots++
		shoot(V, /obj/item/projectile/bullet/rifle/musketball, null, 1)
	notes["shots_to_sink"] = shots
	expect(!V.aloft && V.z == start.z && R.z == start.z && V.bag_holes == 4, "holed: aloft [V.aloft], holes [V.bag_holes] after [shots] shots")
	expect(R.getBruteLoss() == 0, "sinking from holes hurt the rider")
	// Too holed to rise; cloth patches it, one hole a stitch.
	tiller.secondary_attack_self(R)
	expect(!V.aloft, "rose with four holes")
	var/obj/item/stack/material/cloth/C = new(start)
	C.amount = 4
	for(var/i = 1 to 4)
		V.attackby(C, R)
	expect(V.bag_holes == 0, "patching left [V.bag_holes] holes")
	tiller.secondary_attack_self(R)
	expect(V.aloft, "did not rise once patched")
	// The ordinary projectile path reaches it: a shot crossing the shadow's tile.
	var/turf/G = V.ground_turf()
	var/turf/W = locate(G.x - 3, G.y, G.z)
	var/reached = FALSE
	for(var/i = 1 to 60)
		var/obj/item/projectile/bullet/rifle/musketball/P = new(W)
		P.starting = W
		P.original = locate(G.x + 3, G.y, G.z)
		if(!P.handleTurf(G) && QDELETED(P))
			reached = V.bag_holes || V.aloft == FALSE
		else
			qdel(P)
		if(reached || V.bag_holes)
			break
	expect(V.bag_holes == 1, "a projectile crossing the shadow never holed the bag: holes [V.bag_holes]")
	// A fire arrow sets it alight: it falls and the rider is hurt.
	var/atom/hit = null
	for(var/i = 1 to 60)
		hit = shoot(V, /obj/item/projectile/arrow/arrow/fire, null, 1)
		if(hit && hit != R)
			break
	expect(!V.aloft && V.z == start.z && R.z == start.z && V.bag_holes >= 6, "burnt: aloft [V.aloft], z [V.z], holes [V.bag_holes]")
	expect(R.getBruteLoss() > 0 && R.getBurnLoss() > 0, "the burning fall did not hurt the rider: brute [R.getBruteLoss()] burn [R.getBurnLoss()]")
	discard(V)

// The rider fights from the gondola: a shot and a throw at the ground below
// start under the gondola and carry on along the ground; a bottle dropped over
// the side bursts where it lands.
/datum/pedal_airship_probe/proc/gondola(turf/start, sky_z)
	var/obj/structure/vehicle/bicycle/airship/V = board(start)
	var/mob/living/human/R = V.driver
	var/obj/item/vehicleparts/wheel/handle/bicycle/airship/tiller = R.get_active_hand()
	tiller.secondary_attack_self(R)
	expect(V.aloft, "gondola: did not rise")
	var/turf/G = V.ground_turf()
	var/turf/aim = locate(G.x + 2, G.y, G.z)
	expect(G == V.loc && airborne_launch_turf(R, aim) == G, "a shot at the ground does not start under the gondola")
	// A gun fired at someone below hits them.
	var/mob/living/human/pedal_airship_actor/T = new(aim)
	sleep(5)
	var/obj/item/weapon/gun/projectile/revolver/nagant_revolver/gun = new(R)
	R.put_in_inactive_hand(gun)
	gun.safetyon = FALSE
	for(var/i = 1 to 3)
		gun.loaded += new gun.ammo_type(gun)
	R.last_movement = world.time - 100
	gun.Fire(T, R)
	sleep(20)
	notes["gondola_shot_brute"] = T.getBruteLoss()
	expect(T.getBruteLoss() > 0, "the shot from the gondola missed the person below")
	expect(V.bag_holes == 0 && V.aloft, "the rider's own shot holed the airship")
	R.drop_from_inventory(gun)
	gun.loc = null
	T.loc = null
	// A throw lands on the ground near the aim.
	var/obj/item/weapon/wrench/stone = new(R)
	R.put_in_inactive_hand(stone)
	R.swap_hand()
	usr = R // throw_item checks the clicking mob
	R.throw_item(aim)
	sleep(20)
	notes["gondola_throw"] = "[stone.x],[stone.y],[stone.z]"
	expect(stone.z == G.z && get_dist(stone, aim) <= 1, "the throw landed at [stone.x],[stone.y],[stone.z]")
	stone.loc = null
	R.swap_hand()
	// A glass bottle dropped over the side bursts on the ground, not on the rider.
	var/obj/item/weapon/reagent_containers/food/drinks/bottle/B = new /obj/item/weapon/reagent_containers/food/drinks/bottle/molotov/vodka(R)
	R.put_in_inactive_hand(B)
	var/rider_brute = R.getBruteLoss()
	R.drop_from_inventory(B)
	sleep(5)
	expect(R.getBruteLoss() == rider_brute, "the dropped bottle hit its own rider")
	expect(QDELETED(B) || B.loc != G, "a dropped bottle did not burst on the ground")
	expect(locate(/obj/item/weapon/broken_bottle) in G, "no broken bottle where it landed")
	discard(V)

/datum/pedal_airship_probe/proc/run_probe()
	var/failure = null
	try
		wait_for("ready", 9000)
		ticker.admin_started = TRUE
		if(ticker.pregame_timeleft > 1)
			ticker.pregame_timeleft = 1
		wait_for("playing", 3000)
		// The standing open-air level is added shortly after the round starts.
		wait_for("sky_ready", 600)
		// A map that keeps no standing level (storeys_replace_levels) gets one
		// here, so the legs over an old open-air level still have one.
		if(!building_standing_present())
			building_allocate_level(world.maxz + 1)
		// It flies in the sky storey of the ground it rises from.
		var/turf/start = null
		var/sky_z = 0
		for(var/level = 1 to world.maxz)
			var/up = multiz_level_above(level)
			if(up && istype(locate(1, 1, up), /turf/sky))
				start = locate(round(world.maxx / 2), round(world.maxy / 2), level)
				sky_z = level
				break
		if(!start || !prepare(start, sky_z))
			throw EXCEPTION("no ground found")
		notes["start"] = "[start.x],[start.y],[start.z] under [sky_z]"
		flight(start, sky_z)
		overloaded(start, sky_z)
		blocked(start, sky_z)
		forced(start, sky_z)
		combat(start, sky_z)
		gondola(start, sky_z)
		if(problems.len)
			notes["problems"] = problems
			throw EXCEPTION(jointext(problems, "; "))
	catch(var/exception/e)
		failure = "[e.name] [e.file]:[e.line]"
	var/list/result = list("passed" = isnull(failure), "failure" = failure, "notes" = notes, "tick_lag" = world.tick_lag)
	text2file(json_encode(result), "result.json")
	world.log << "PEDAL AIRSHIP PROBE DONE [failure]"
	sleep(5)
	del(world)
