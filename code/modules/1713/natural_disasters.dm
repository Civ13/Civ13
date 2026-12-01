
/// Starts an earthquake of the given severity (1 to 10) and duration, shaking the cameras of players.
/obj/map_metadata/proc/earthquake(severity, duration, var/log=TRUE) //severity from 1 to 10. duration in ms
	duration = round(duration)
	if (severity>10)
		severity=10
	if(!severity || duration < 1) return FALSE
	to_chat(world, "<big><b>An earthquake has started!</b></big>")
	spawn(duration)
		to_chat(world, "<big><i>The earthquake subsides.</i></big>")
	spawn(1)
		for (var/mob/m in player_list)
			if (m.client)
				shake_camera(m, duration, severity)
	spawn(5)
		for(var/atom/T)
			if ((istype(T, /mob/living) || istype(T, /obj)))
				if (ishuman(T))
					var/mob/living/human/H = T
					H.Weaken(duration)
				else if (istype(T, /obj/structure/window))
					var/obj/structure/window/W = T
					W.shatter()
				else if (istype(T, /obj))
					if (prob(4*severity) && T.density)
						T.ex_act(1.0)

	if (log)
		log_game("<font color='red'>An earthquake has happened!</font>")

	return TRUE

///////////////////Vulcano//////////////////////

// Every lava turf, added as it is made. A turf keeps its reference when it
// changes type, so readers drop entries that are no longer lava.
var/global/list/lava_turfs = list()

/turf/floor/lava
	name = "lava"
	icon = 'icons/turf/floors.dmi'
	icon_state = "lava0"
	interior = FALSE
	var/stage = 0
	var/dries = TRUE
	var/spreads = TRUE
	var/tmp/datum/durable_nomads_event/nomads_event
	var/tmp/datum/lava_callback_identity
	light_power = 2
	light_color = "#FFA500"
	New(loc, floortype, datum/durable_nomads_event/event = null)
		nomads_event = event
		lava_callback_identity = new /datum
		lava_turfs[src] = TRUE
		..(loc, floortype)
		if (dries)
			dryproc()
		lava_defer(5, "lava_enter_contents")
		if (spreads)
			lava_defer(20, "lava_spread")
			new/obj/effect/fire(src)
/turf/floor/lava/persistence_runtime_var(key)
	return key == "nomads_event" || key == "lava_callback_identity" || ..()
/turf/floor/lava/proc/lava_defer(delay, method, list/arguments = list())
	if(nomads_event)
		nomads_event.defer_lava(delay, src, method, arguments)
	else
		var/datum/identity = lava_callback_identity
		spawn(delay)
			if(istype(src, /turf/floor/lava) && lava_callback_identity == identity)
				call(src, method)(arglist(arguments))
/turf/floor/lava/proc/lava_enter_contents()
	for(var/atom/movable/M in src) Entered(M)
/turf/floor/lava/proc/lava_spread()
	var/area/A = get_area(src)
	for(var/turf/T in range(1,src))
		var/area/B = get_area(T)
		if(istype(B, A.type) && !istype(T, /turf/floor/lava))
			T.ChangeTurf(/turf/floor/lava, TRUE, FALSE, nomads_event)
/turf/floor/lava/permanent
	dries = FALSE
	spreads = FALSE
/turf/floor/lava/proc/dryproc()
	if (stage>=2)
		src.ChangeTurf(/turf/floor/dirt/dry_lava)
		return
	else
		stage++
		if (stage>2)
			stage = 2
		else if (stage<0)
			stage = 0
		lava_defer(6000, "lava_dry_phase")
/turf/floor/lava/proc/lava_dry_phase()
	icon_state = "lava[stage]"
	dryproc()

/turf/floor/lava/Entered(atom/movable/O)
	..()
	if (istype(O, /mob/living))
		var/mob/living/L = O
		visible_message("<span class='danger'>\The [O] is burned by the lava!</span>")
		if (ishuman(L))
			var/mob/living/human/H = L
			var/dam_zone = pick("l_foot", "r_foot", "l_leg", "r_leg")
			var/obj/item/organ/external/affecting = H.get_organ(dam_zone)
			switch(stage)
				if (0)
					affecting.droplimb(FALSE, DROPLIMB_BURN)
					qdel(affecting)
					H.apply_damage(100, BURN, affecting, FALSE, sharp=0, edge=0)
				if (1)
					if (prob(40))
						affecting.droplimb(FALSE, DROPLIMB_BURN)
						qdel(affecting)
					H.apply_damage(100, BURN, affecting, FALSE, sharp=0, edge=0)
				if (2)
					H.apply_damage(75, BURN, affecting, FALSE, sharp=0, edge=0)
			lava_defer(15, "lava_human_remains", list(H))
		else
			switch(stage)
				if (0)
					L.maim()
					L.maim()
					L.adjustBurnLoss(100)
					lava_defer(20, "lava_animal_remains", list(L))
				if (1)
					if (prob(50))
						L.maim()
					L.adjustBurnLoss(80)
					lava_defer(20, "lava_animal_remains", list(L))
				if (2)
					L.adjustBurnLoss(55)
					lava_defer(20, "lava_animal_remains", list(L))
	else if (istype(O, /obj/item) || istype(O, /obj/structure) || istype(O, /obj/roof) || istype(O, /obj/covers))
		switch(stage)
			if (0)
				visible_message("<span class='danger'>\The [O] is melted by the lava!</span>")
				new/obj/effect/decal/cleanable/ash(src)
				qdel(O)
				if (prob(3))
					new/obj/effect/effect/smoke(loc)
				return
			if (1)
				visible_message("<span class='danger'>\The [O] is melted by the lava!</span>")
				new/obj/effect/decal/cleanable/ash(src)
				qdel(O)
				if (prob(3))
					new/obj/effect/effect/smoke(loc)
				return
			if (2)
				var/obj/OO = O
				if (OO.flammable)
					visible_message("<span class = 'warning'>\The [OO] is burned away.</span>")
					if (prob(33))
						new/obj/effect/effect/smoke(loc)
					qdel(O)
	return
/turf/floor/lava/proc/lava_human_remains(mob/living/human/H)
	if(H && istype(H.loc, /turf/floor/lava))
		var/obj/structure/religious/remains/HR = new(src)
		HR.name = "[H]'s remains"
		HR.icon = 'icons/obj/flora/rocks.dmi'
		HR.icon_state = "remains"
		qdel(H)
/turf/floor/lava/proc/lava_animal_remains(mob/living/L)
	if(L && istype(L.loc, /turf/floor/lava))
		var/turf/floor/lava/current_lava = L.loc
		qdel(L)
		new/obj/effect/decal/cleanable/ash(current_lava)
/turf/wall/rockwall/lavaspawner/proc/start_lava_flow(datum/durable_nomads_event/event = null)

	for(var/turf/T in range(1,src))
		if (istype(T.loc, /area/caribbean/nomads/forest/Jungle/lava_east) || istype(T.loc, /area/caribbean/nomads/forest/Jungle/lava_west) || istype(T.loc, /area/caribbean/nomads/forest/Jungle/lava_south))
			T.ChangeTurf(/turf/floor/lava, TRUE, FALSE, event)
	return

/// Triggers a volcano eruption by starting a lava flow from a random lava spawner. Returns TRUE when one erupted.
/obj/map_metadata/proc/volcano_eruption(datum/durable_nomads_event/event = null)
	var/list/lavalist = list()
	for(var/turf/wall/rockwall/lavaspawner/L in world)
		lavalist += L
	if (!isemptylist(lavalist))
		var/turf/wall/rockwall/lavaspawner/T = pick(lavalist)
		T.start_lava_flow(event)
		to_chat(world, "<font color='red'><big><b>The volcano erupts, with lava flowing down the mountain!</b></big></font>")
		return TRUE
