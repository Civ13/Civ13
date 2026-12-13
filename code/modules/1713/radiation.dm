///So in Civ13 there's two measures of radiation used: Sieverts (and mSv and uSv) for emitted radiation and Grays/rads (1 Gy = 100 rads) for absorbed radiation.
///GRAYS: basic unit used is rad. For an adult human, exposure to 2 Gy from an unfocused radiation source such as an excursion will cause radiation sickness but is not considered definitely lethal; 2.4-3.4 Gy is the median lethal dose; a dose of 5 Gy almost always kills.
///SIEVERTS: basic unit used is mSv. An exposure to 1 Sv for 1 hour gives a total exposure of 1 Gy (since 1 Sv is equal to 1 Gy for all except alpha radiation).
///The radiation var of humans is measured in rads, so 100 radiation means 1 Gy. 1 mSv = 0.1 rad

/// RAD_LEVEL_NORMAL 15 //0.15 Gy, equal to 1 year smoking 1 1/2 packs of cigarettes a day. Avg dose for Chernobyl recovery workers.
/// RAD_LEVEL_MODERATE 40 //Gives mild radiation poisoning symptoms (vomiting, erytrema)
/// RAD_LEVEL_HIGH 100 //Gives radiation poisoning (passing out, twitches, severe erytrema)
/// RAD_LEVEL_VERY_HIGH 200 //Severe radiation poisoning, sometimes fatal
/// RAD_LEVEL_CRITICAL 300 //LD50
/// RAD_LEVEL_DEADLY 500 //Always kills

//severity: mSv per second. duration: duration in seconds
/// Releases a radiation pulse at epicenter with the given range, severity and duration.
/proc/radiation_pulse(turf/epicenter, range, severity, duration, log = TRUE, local_only = FALSE, datum/durable_nomads_event/event = null)
	duration = round(duration)
	var/last = world.time + duration
	if(!epicenter || !severity || duration < 1) return FALSE

	if(!istype(epicenter, /turf))
		epicenter = get_turf(epicenter.loc)

	for(var/atom/T in range(range, epicenter))
		if (local_only && T.z != epicenter.z)
			continue
		if (ismob(T) && civil_defence_air_clean(T)) // a running air filter's sealed room (civil_defence.dm)
			continue
		var/cseverity=severity/100
		var/distance = get_dist(epicenter, T)
		if(distance < 0)
			distance = 0
		if (distance <= 1 && distance <= range)
			T.rad_act(cseverity)
		else if (distance > 1 && distance <= range)
			T.rad_act(cseverity*(1-(distance/range)))
	if (world.time <= last && duration > 0 && (!local_only || duration > 1))
		if(event) event.retain()
		spawn(10)
			try
				if(!event || event.valid()) radiation_pulse(epicenter, range, severity, duration-1, 0, local_only, event)
			catch(var/exception/E)
				if(!event) throw E
				event.failed = TRUE
				log_debug("Nomads radiation phase failed: [E]")
			if(event) event.release()
	if (log)
		log_game("Radiation emission at ([epicenter.x],[epicenter.y],[epicenter.z]) with size ([range]), severity [severity] mSv, duration [duration/10] minutes and in area [epicenter.loc.name] ")
	if (!local_only)
		change_global_radiation((severity/100)/10000) // Preserve existing non-ore callers.

	return TRUE

/// Called when radiation of the given severity hits this atom. Returns 0 by default.
/atom/proc/rad_act(var/severity)
	return 0

//Rad stuff for plants
/obj/structure/wild/rad_act(amount)
	if(amount <= 0)
		return
	radiation += amount
	if(radiation >= 15 && (icon_state != deadicon_state || icon != deadicon) && !findtext(name,"irradiated"))
		icon = deadicon
		icon_state = deadicon_state
		health = health/2
		maxhealth = maxhealth/2
		name = "irradiated " + name
		update_icon()

/turf/floor/rad_act(amount)
	if(amount <= 0)
		return
	radiation += amount
	update_icon()
	return
//Rad stuff for grass
/turf/floor/grass/rad_act(amount)
	if(amount <= 0)
		return
	radiation += amount
	update_icon()
	return

/turf/floor/beach/water/rad_act(amount)
	if(amount <= 0)
		return
	radiation += amount
	update_icon()
	return

/obj/structure/farming/plant/rad_act(amount)
	if(amount <= 0)
		return
	radiation += amount
	if(radiation >= 8)
		stage = 15
		icon_state = "[sprite_plant ? sprite_plant : plant]-dead"
		desc = "A dead irradiated [plant] plant."
		name = "radiation-burned dead [plant]"
	update_icon()
	return

/obj/structure/sink/rad_act(amount)
	if(amount <= 0)
		return
	radiation += amount
	return

/mob/living/rad_act(amount)
	if(amount <= 0)
		return
	radiation += amount
	return

/mob/living/human/rad_act(amount)
	if(amount <= 0)
		return
	if (inducedSSD)
		return
	for (var/obj/item/organ/external/sorgan in organs)
		var/blocked = getarmor_organ(sorgan, "rad") // the organ itself; its display name is not an organs_by_name key (#6276)
		var/new_amount = max(0, (amount/11)*(1 - blocked/100)) //we need to divide it by 11 because there are 11 external body parts. Otherwise the dose is 11 time greater than it is supposed to be.
		if (orc || ant)
			new_amount *= 0.5
		else if (crab)
			new_amount *= 0.33
		radiation += new_amount
	for(var/obj/I in src) //Radiation is also applied to items held by the mob, but with the unprotected values in the case of geiger counters
		if (istype(I, /obj/item/weapon/geiger_counter))
			I.rad_act(amount)
		else
			var/blocked = getarmor_rad("chest")
			var/new_amount = max(0, amount*(1 - blocked/100))
			I.rad_act(new_amount)
/// Returns the radiation protection that armour gives the given organ.
/mob/living/human/proc/getarmor_rad(organ)
	return getarmor_organ(get_organ(organ), "rad")

/obj/item/weapon/geiger_counter //DISCLAIMER: I know nothing about how real-life Geiger counters work. This will not be realistic. ~Xhuis
	name = "geiger counter"
	desc = "A device used to detect radiation."
	w_class = ITEM_SIZE_SMALL
	slot_flags = SLOT_BELT|SLOT_ID|SLOT_POCKET
	icon = 'icons/obj/device.dmi'
	icon_state = "geiger_off"
	item_state = "multitool"
	flammable = TRUE
	var/scanning = 0
	var/radiation_count = 0
	var/checked = FALSE
	var/tmp/scan_generation = 0 // runtime only: the one live scan loop
	var/tmp/last_pulse_time = -1000 // runtime only: when the last pulse was measured

/obj/item/weapon/geiger_counter/get_saved_vars()
	var/list/saved = ..()
	saved -= list("scan_generation", "last_pulse_time")
	return saved

/obj/item/weapon/geiger_counter/after_load()
	. = ..()
	if (scanning)
		start_scanning()

/obj/item/weapon/geiger_counter/examine(mob/user)
	..()
	if(!scanning)
		return
	else
		check_radiation(user)

/obj/item/weapon/geiger_counter/update_icon()
	if(!scanning)
		icon_state = "geiger_off"
		return
	switch(radiation_count)
		if(-INFINITY to RAD_LEVEL_NORMAL)
			icon_state = "geiger_on_1"
		if(RAD_LEVEL_NORMAL + 1 to RAD_LEVEL_MODERATE)
			icon_state = "geiger_on_2"
		if(RAD_LEVEL_MODERATE + 1 to RAD_LEVEL_HIGH)
			icon_state = "geiger_on_3"
		if(RAD_LEVEL_HIGH + 1 to RAD_LEVEL_VERY_HIGH)
			icon_state = "geiger_on_4"
		if(RAD_LEVEL_VERY_HIGH + 1 to RAD_LEVEL_CRITICAL)
			icon_state = "geiger_on_4"
		if(RAD_LEVEL_CRITICAL + 1 to INFINITY)
			icon_state = "geiger_on_5"
	..()

/obj/item/weapon/geiger_counter/rad_act(var/severity)
	radiation_count = severity*100 //to convert to mSv
	var/backgroundrad = 0
	if (global_radiation > 0 && loc.z == multiz_top_z() && !ground_storey_of(src)) // the earth over a cellar or gallery keeps fallout off (storey_sky.dm)
		backgroundrad = global_radiation/1000
	radiation_count = (radiation_count+backgroundrad)
	last_pulse_time = world.time
	update_icon()

/// Shows user the Geiger counter's current radiation reading.
/obj/item/weapon/geiger_counter/proc/check_radiation(mob/user)
	if(!scanning || !checked)
		radiation_count = 0
		return
	if (radiation_count >= 1000)
		to_chat(user, "<font size=2>\icon[getFlatIcon(src)] Reading: <b>[radiation_count/1000] Sv/s</b></span>")
	else if (radiation_count <= 0.001)
		to_chat(user, "<font size=2>\icon[getFlatIcon(src)] Reading: <b>0 uSv/s</b></span>")
	else if (radiation_count <= 0.1)
		to_chat(user, "<font size=2>\icon[getFlatIcon(src)] Reading: <b>[radiation_count*1000] uSv/s</b></span>")
	else
		to_chat(user, "<font size=2>\icon[getFlatIcon(src)] Reading: <b>[radiation_count] mSv/s</b></span>")
	radiation_count = 0
	checked = FALSE
	return

/obj/item/weapon/geiger_counter/attack_self(mob/user)
	if (scanning)
		check_radiation(user)
		return

/obj/item/weapon/geiger_counter/attack(atom/M, mob/user)
	if(user.a_intent == I_HELP)
		user.visible_message("<span class='notice'>[user] scans [M] with [src].</span>", "<span class='notice'>You scan [M]'s radiation levels with [src]...</span>")
		to_chat(user, "<font size=2>\icon[getFlatIcon(src)] Reading: <b>[M.radiation/100] Gy</b></span>")
		return
	..()

/obj/item/weapon/geiger_counter/verb/turn_on()
	set category = null
	set name = "Turn On/Off"
	set src in range(1)
	if (loft_reach_refused(usr, src))
		return

	scanning = !scanning
	update_icon()
	to_chat(usr, "<span class='notice'>You switch [scanning ? "on" : "off"] \the [src].</span>")
	if (!scanning)
		radiation_count = 0
		scan_generation++ // retire the pending loop
	else
		start_scanning()

// Starts the single scan loop; any older loop sees a stale generation and stops.
/// Starts a new scanning loop on the Geiger counter.
/obj/item/weapon/geiger_counter/proc/start_scanning()
	scan_generation++
	processing(scan_generation)

/// Runs one scan step for the given generation, measuring background and nearby radiation.
/obj/item/weapon/geiger_counter/proc/processing(generation)
	if (generation != scan_generation)
		return
	if (!scanning)
		radiation_count = 0
		return
	var/backgroundrad = 0
	if (global_radiation > 0 && loc && loc.z == multiz_top_z() && !ground_storey_of(src))
		backgroundrad = global_radiation/1000
	// Pulses repeat every second; a reading older than two seconds means the source is gone.
	if (world.time - last_pulse_time > 20)
		radiation_count = backgroundrad
	else if (backgroundrad > radiation_count)
		radiation_count = (radiation_count+backgroundrad)
	var/rad_min = radiation_count*60 //we check the effects over 1 min
	switch(rad_min)
		if(RAD_LEVEL_NORMAL to RAD_LEVEL_MODERATE)
			playsound(get_turf(src), pick('sound/machines/geiger/low1.ogg','sound/machines/geiger/low2.ogg','sound/machines/geiger/low3.ogg','sound/machines/geiger/low4.ogg'),75)
		if(RAD_LEVEL_MODERATE + 1 to RAD_LEVEL_HIGH)
			playsound(get_turf(src), pick('sound/machines/geiger/med1.ogg','sound/machines/geiger/med2.ogg','sound/machines/geiger/med3.ogg','sound/machines/geiger/med4.ogg'),75)
		if(RAD_LEVEL_HIGH + 1 to RAD_LEVEL_VERY_HIGH)
			playsound(get_turf(src), pick('sound/machines/geiger/med1.ogg','sound/machines/geiger/med2.ogg','sound/machines/geiger/med3.ogg','sound/machines/geiger/med4.ogg'),75)
		if(RAD_LEVEL_VERY_HIGH + 1 to RAD_LEVEL_CRITICAL)
			playsound(get_turf(src), pick('sound/machines/geiger/high1.ogg','sound/machines/geiger/high2.ogg','sound/machines/geiger/high3.ogg','sound/machines/geiger/high4.ogg'),75)
		if(RAD_LEVEL_CRITICAL + 1 to INFINITY)
			playsound(get_turf(src), pick('sound/machines/geiger/ext1.ogg','sound/machines/geiger/ext2.ogg','sound/machines/geiger/ext3.ogg','sound/machines/geiger/ext4.ogg'),75)
	update_icon()
	checked = TRUE
	spawn(10)
		processing(generation)


/// Detonates a nuclear blast at epicenter, scheduling its phases and raising global radiation. Returns TRUE.
/proc/nuke_map(turf/epicenter, severity, duration, log, datum/durable_nomads_event/event = null)
	duration = round(duration)
	var/last = world.time + duration
	epicenter = get_turf(epicenter)
	if(!epicenter || !severity || duration < 1) return FALSE
	explosion(epicenter, 10, 18, 23, 200, TRUE, UP|DOWN, config.use_recursive_explosions, "explosion", TRUE, event)
	for(var/phase in list(9, 14, 15, 20, 23, 26, 50, 65))
		nuke_map_schedule(phase, epicenter, severity, duration, last, event)
	if (log)
		log_game("<font color='red'>Nuke detonated in the map!</font>")
	change_global_radiation(310)
	return TRUE

/// Schedules one phase of a nuclear blast to run after a delay, logging failures.
/proc/nuke_map_schedule(phase, turf/epicenter, severity, duration, last, datum/durable_nomads_event/event)
	if(event) event.retain()
	spawn(phase)
		try
			if(!event || event.valid()) nuke_map_phase(phase, epicenter, severity, duration, last, event)
		catch(var/exception/E)
			if(!event) throw E
			event.failed = TRUE
			log_debug("Nomads nuke phase [phase] failed: [E]")
		if(event) event.release()

/// Runs one phase of a nuclear blast, such as burning the ground and applying radiation.
/proc/nuke_map_phase(phase, turf/epicenter, severity, duration, last, datum/durable_nomads_event/event)
	var/event_z = epicenter.z
	if(phase == 9)
		for (var/turf/floor/TF in range(25,epicenter))
			if (istype(TF, /turf/floor/dirt) || istype(TF, /turf/floor/grass) || istype(TF, /turf/floor/plating) || istype(TF, /turf/floor/beach/sand))
				if (prob(100*(1-(get_dist(TF,epicenter)/25))) && !turf_is_above_ground(TF))
					TF = TF.ChangeTurf(/turf/floor/dirt/burned)
				else
					if (prob(50))
						new/obj/effect/fire(TF)
			if (TF)
				TF.radiation = 20
	if(phase == 14)
		for (var/mob/m in player_list)
			if (m.client)
				shake_camera(m, 3, (5 - (0.5)))
	if(phase == 20)
		for (var/turf/floor/grass/G in grass_turf_list)
			if (G.z == event_z)
				G.rad_act(severity /3)
	if(phase == 23)
		for (var/turf/floor/beach/water/G in water_turf_list)
			if (G.z == event_z)
				G.rad_act(severity /3)
	if(phase == 26)
		for(var/atom/T)
			if (T.z == event_z && (istype(T, /mob/living) || istype(T, /obj)))
				var/cseverity=severity/3
				if (ismob(T))
					var/area/A = get_area(T)
					if (A.location == 0)
						cseverity = severity/100
					else
						cseverity = severity/30
					T.rad_act(cseverity)
					if (ishuman(T))
						var/mob/living/human/H = T
						H.Weaken(3)
						if (H.HUDtech.Find("flash"))
							flick("e_flash", H.HUDtech["flash"])
			if (istype(T, /obj/structure/window))
				var/obj/structure/window/W = T
				if (W.z == event_z)
					W.shatter()
			else if (istype(T, /obj))
				if (prob(20) && T.density && T.z == event_z)
					T.ex_act(1.0)
		if (world.time <= last && duration > 0)
			if(event) event.retain()
			spawn(10)
				try
					if(!event || event.valid()) radiation_pulse(epicenter, 100, severity, duration-1, 0, FALSE, event)
				catch(var/exception/E)
					if(!event) throw E
					event.failed = TRUE
					log_debug("Nomads initial radiation phase failed: [E]")
				if(event) event.release()
	if(phase == 15)
		global_colour_matrix = list(0.8, 0.1, 0.1,\
						0.1, 0.8, 0.1,\
						0.1, 0.1, 0.8)
	if(phase == 50)
		for (var/obj/structure/wild/W)
			if (W.z == event_z)
				W.rad_act(22)
	if(phase == 65)
		for (var/obj/structure/farming/F)
			if (F.z == event_z)
				F.rad_act(22)
