// Driving in the Outbreak world (docs/outbreak.md): starting a car without its
// key, what the dead hear of it and hitting them. The horn and heater work on
// every map, as do car alarms and emptying a tank (vehicle_theft.dm).

/// How far a running engine is heard standing, and how much further for each gear.
#define ENGINE_REACH 9
#define ENGINE_REACH_GEAR 5
#define HORN_REACH 45
/// Armour from which a side is plate the dead can't beat in.
#define CAR_PLATE_ARMOUR 10

/obj/structure/vehicleparts/axis
	/// Whether it needs a key to start: IGNITION_FREE and so on.
	var/ignition = IGNITION_FREE
	var/tmp/heater_on = FALSE
	/// world.time its engine or horn may next be told of.
	var/tmp/next_engine_noise = 0
	var/tmp/next_horn = 0

/// Returns every key H has on them.
/proc/keys_on(mob/living/human/H)
	. = list()
	for (var/obj/item/I in H.contents)
		if (istype(I, /obj/item/weapon/key))
			. += I
		else
			for (var/obj/item/weapon/key/K in I.contents)
				. += K

/// Returns TRUE when H may start this vehicle: it asks for no key, or they have it.
/obj/structure/vehicleparts/axis/proc/ignition_access(mob/living/human/H)
	if (ignition != IGNITION_KEY)
		return TRUE
	if (!istype(H) || H.stat != CONSCIOUS)
		return FALSE
	for (var/obj/item/weapon/key/K in keys_on(H))
		if (K.code == doorcode)
			return TRUE
	return FALSE

/// Offers H, at the wheel without the key, to join the wires. Returns TRUE when the missing key was the reason and has been dealt with.
/obj/structure/vehicleparts/axis/proc/ignition_refused(mob/living/human/H)
	if (ignition != IGNITION_KEY)
		return FALSE
	if (!H.survivor)
		to_chat(H, SPAN_WARNING("You need the key of \the [src]."))
		return TRUE
	var/burglar = H.survivor.occupation == "Burglar"
	if (!burglar && (H.outbreak_level("electrical") < 1 || H.outbreak_level("mechanics") < 2))
		to_chat(H, SPAN_WARNING("You need the key of \the [src]. Starting it by its wires takes electrical work 1 and mechanics 2."))
		return TRUE
	if (battery_charge <= 0)
		to_chat(H, SPAN_WARNING("You do not have the key, and the battery is dead: there is nothing in the wires to start it with."))
		return TRUE
	if (player_alert(H, "You do not have the key. Start \the [src] by its wires?", name, "Pull the wires", "Leave it") != "Pull the wires")
		return TRUE
	var/turf/seat = get_turf(H)
	if (!H.incapacitated() && get_turf(H) == seat)
		hotwire(H)
	return TRUE

/// Lets H try the wires. Returns TRUE when it needs no key any more.
/obj/structure/vehicleparts/axis/proc/hotwire(mob/living/human/H)
	if (ignition != IGNITION_KEY)
		return TRUE
	var/turf/seat = get_turf(H)
	var/burglar = H.survivor?.occupation == "Burglar"
	H.visible_message(SPAN_WARNING("[H] pulls the wires out from under the wheel."), SPAN_NOTICE("You pull the wires out from under the wheel and start trying them."))
	var/level = H.outbreak_level("electrical")
	if (!do_after(H, (12 SECONDS) * (1 - 0.06 * level) * (burglar ? 0.6 : 1), H))
		return FALSE
	H.outbreak_practise("electrical", 3)
	if (!prob((burglar ? 75 : 45) + 6 * level))
		playsound(seat, 'sound/effects/sparks1.ogg', 50, TRUE)
		battery_charge = max(0, battery_charge - 4)
		to_chat(H, SPAN_WARNING("The wires spark and the starter only coughs."))
		return FALSE
	ignition = IGNITION_WIRED
	to_chat(H, SPAN_NOTICE("You find the right two. \The [src] starts without a key now."))
	return TRUE

// ---------------------------------------------------------------- what is heard

/// Hook of a vehicle's step and of its idling engine: the dead hear it.
/obj/structure/vehicleparts/axis/proc/outbreak_heard()
	if (!streamed_ground || world.time < next_engine_noise || !engine?.on)
		return
	next_engine_noise = world.time + (moving ? 1 SECOND : 3 SECONDS)
	if (moving)
		outbreak_car_wear(1)
	outbreak_noise(src, round((ENGINE_REACH + (moving ? currentspeed * ENGINE_REACH_GEAR : 0)) * outbreak_loudness()))

/// Lets engines that only idle be heard too. Called every second.
/datum/outbreak/proc/work_cars()
	if (world.time < next_engines)
		return
	next_engines = world.time + 4 SECONDS
	for (var/obj/structure/engine/internal/E as anything in outbreak_engines_running())
		E.vehicle_axis()?.outbreak_heard()

/// Returns the engines that run in vehicles.
/proc/outbreak_engines_running()
	. = list()
	for (var/obj/structure/vehicleparts/frame/F as anything in vehicle_frames)
		var/obj/structure/engine/E = F.axis?.engine
		if (E?.on && !(E in .))
			. += E

/// Sounds the horn of this vehicle.
/obj/structure/vehicleparts/axis/proc/sound_horn(mob/living/human/H)
	if (world.time < next_horn)
		return null
	if (uses_starter() && battery_charge <= 0)
		return "The horn is dead: there is no charge in the battery."
	next_horn = world.time + 1 SECOND
	playsound(loc, 'sound/effects/blowing_horn.ogg', 90, FALSE, 12)
	visible_message(SPAN_NOTICE("\The [src] sounds its horn."))
	outbreak_noise(src, HORN_REACH)
	return null

/datum/outbreak
	/// world.time running engines are next looked for.
	var/next_engines = 0

// ---------------------------------------------------------------- hitting people and the dead

/// What a vehicle pays for hitting L with frame F in the Outbreak world.
/obj/structure/vehicleparts/axis/proc/outbreak_hit(mob/living/L, obj/structure/vehicleparts/frame/F)
	if (!streamed_ground || !outbreak())
		return
	var/gear = max(1, currentspeed)
	outbreak_noise(src, ENGINE_REACH + 6)
	// A body is no small thing to drive into: the front takes it, and more the faster it goes.
	if (F && L.mob_size >= 10)
		var/list/plate = reverse ? F.w_back : F.w_front
		if (length(plate) >= 5 && plate[1] != "")
			if (vehicle_wall_glass(plate) && prob(5 * gear))
				F.smash_glass(reverse ? "back" : "front")
			else if (plate[5] > 1) // armour, or a body with some strength to it
				plate[5] = max(1, plate[5] - rand(0, gear))
			else if (prob(2 * gear))
				F.cave_in(reverse ? "back" : "front")
		if (prob(5 * gear))
			F.smash_headlight()
		for (var/obj/structure/vehicleparts/movement/W in wheels)
			if (W.connected == F)
				W.condition = max(1, W.condition - rand(0, gear))
	// At a crawl a crowd stops it.
	if (gear == 1 && !QDELETED(L) && L.stat != DEAD && L.loc == get_step(F, ram_dir()) && prob(50))
		currentspeed = 0
		moving = FALSE
		if (driver)
			to_chat(driver, SPAN_WARNING("\The [src] is pushed to a stop."))

/mob/living/simple_animal/hostile/human/zombie/walker/vehicle_blow(force, heading, atom/movable/V)
	if (force >= 2 && prob(30 + 20 * force))
		vehicle_hit_at = world.time
		death()
		return "down"
	if (pose != WALKER_DOWN && pose != WALKER_LYING)
		return ..()
	vehicle_hit_at = world.time
	adjustBruteLoss(round(rand(16, 26) * force))
	return "over"

/mob/living/simple_animal/hostile/human/zombie/walker/vehicle_stagger(atom/movable/V)
	..()
	next_act = max(next_act, world.time + 15)

/mob/living/simple_animal/hostile/human/zombie/walker/vehicle_knock_down(force)
	..()
	if (!QDELETED(src) && stat != DEAD)
		set_pose(WALKER_DOWN, 25)

/// Breaks open the thin side of a car. Tanks and the like have none.
/obj/structure/vehicleparts/frame/proc/cave_in(side)
	var/list/wall = wall_list(side)
	if (!wall || wall[1] == "" || wall[5] <= 0 || wall[5] > 1 || wall[7] || findtext(wall[1], "armored") || istype(axis, /obj/structure/vehicleparts/axis/heavy))
		return FALSE
	set_wall_list(side, breach_wall(side, wall))
	playsound(loc, 'sound/effects/grillehit.ogg', 80, TRUE)
	update_icon()
	return TRUE

/// Wears the thin side of a car down by amount, and opens it when nothing is left. Returns TRUE when it gave way.
/obj/structure/vehicleparts/frame/proc/beat_in(side, amount)
	var/list/wall = wall_list(side)
	if (!wall || wall[1] == "" || wall[4] >= CAR_PLATE_ARMOUR || wall[5] <= 0 || wall[7])
		return FALSE
	if (wall[5] > 1)
		wall[5] = max(1, wall[5] - amount)
		return FALSE
	return cave_in(side)

/// Returns the frame of a car whose shut side keeps this one from H, or null.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/car_between(mob/living/human/H)
	var/obj/structure/vehicleparts/frame/F = locate() in H.loc // any storey: a car stands on the ground
	if (!F?.axis || storey_of(H) || (locate(/obj/structure/vehicleparts/frame) in loc)) // any storey: a car stands on the ground
		return null
	var/way = get_dir(H, src)
	for (var/one in ((way & (way - 1)) ? list(way & (NORTH|SOUTH), way & (EAST|WEST)) : list(way)))
		var/list/wall = F.wall_list(F.side_toward(one))
		if (wall && wall[1] != "" && wall[5] > 0 && !wall[7])
			return F
	return null

/// Beats on the car somebody sits in until its glass or a door gives.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/beat_car(obj/structure/vehicleparts/frame/F, way)
	var/side = F.side_toward((way & (way - 1)) ? pick(way & (NORTH|SOUTH), way & (EAST|WEST)) : way)
	var/list/wall = F.wall_list(side)
	playsound(F, 'sound/effects/grillehit.ogg', 60, TRUE)
	limb_act("dead pound")
	visible_message(SPAN_DANGER("[src] beats on \the [F]!"))
	if (vehicle_wall_glass(wall))
		if (prob(14 * strength()))
			F.smash_glass(side)
			F.axis?.break_in()
	else if (F.beat_in(side, rand(1, 4) * strength()))
		visible_message(SPAN_DANGER("[src] tears \the [F] open!"))
		F.axis?.break_in()

// ---------------------------------------------------------------- the dashboard

/// Returns the controls of a car's dashboard besides driving it.
/obj/structure/vehicleparts/axis/proc/dashboard_controls()
	. = list()
	if (!uses_starter())
		return
	. += "Sound the horn"
	. += heater_on ? "Heater off" : "Heater on"
	if (streamed_ground)
		. += "Listen to the radio"

/// Works control of the dashboard for H. Returns why it does not work, or null.
/obj/structure/vehicleparts/axis/proc/dashboard_work(mob/living/human/H, control)
	switch (control)
		if ("Sound the horn")
			return sound_horn(H)
		if ("Heater on", "Heater off")
			heater_on = !heater_on
			to_chat(H, heater_on ? SPAN_NOTICE("You turn the heater on.[engine?.on ? "" : " It warms the car once the engine runs."]") : SPAN_NOTICE("You turn the heater off."))
		if ("Listen to the radio")
			if (battery_charge < 1)
				return "The radio stays dark: there is no charge in the battery."
			battery_charge = max(0, battery_charge - 0.5)
			var/words = outbreak()?.station_words()
			to_chat(H, words ? SPAN_NOTICE("You search the dial. A voice says: \"[words]\"") : SPAN_NOTICE("You turn the dial from end to end. There is only noise."))
	return null

/// Returns the temperature a vehicle's heater keeps around A, or null where none does.
/proc/vehicle_heater_temperature(atom/A)
	var/turf/T = get_turf(A)
	if (!vehicle_frames || !T || storey_of(A))
		return null
	var/obj/structure/vehicleparts/frame/F = locate() in T // any storey: the storey is checked above
	if (!F?.axis || !F.axis.heater_on || !F.axis.engine?.on || F.noroof)
		return null
	return 20

/obj/item/vehicleparts/wheel/modular/verb/horn()
	set name = "Sound the Horn"
	set category = null
	set src in usr
	var/refusal = control?.axis?.sound_horn(usr)
	if (refusal)
		to_chat(usr, SPAN_WARNING(refusal))

#undef ENGINE_REACH
#undef ENGINE_REACH_GEAR
#undef HORN_REACH
#undef CAR_PLATE_ARMOUR
