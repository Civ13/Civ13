/mob/living/human/New()
	//setup reagent holders
	bloodstr = new/datum/reagents/metabolism(1000, src, CHEM_BLOOD)
	ingested = new/datum/reagents/metabolism(1000, src, CHEM_INGEST)
	touching = new/datum/reagents/metabolism(1000, src, CHEM_TOUCH)
	reagents = bloodstr
	..()

// A restored body keeps its saved pitch, including the default.
/mob/living/human/on_runtime_spawn()
	..()
	voice_pitch = rand(70,140)
	initialize_recipe_knowledge()
	ensure_scholar_life_id()

/mob/living/human/Life()
	..()

	// Increase germ_level regularly
	if (germ_level < GERM_LEVEL_AMBIENT && prob(30))	//if you're just standing there, you shouldn't get more germs beyond an ambient level
		germ_level++

/mob/living/human/proc/destroy_carbon_contents()
	qdel(ingested)
	qdel(touching)
	// We don't qdel(bloodstr) because it's the same as qdel(reagents)
	for (var/guts in internal_organs)
		qdel(guts)
	for (var/food in stomach_contents)
		qdel(food)

/mob/living/human/rejuvenate()
	bloodstr.clear_reagents()
	ingested.clear_reagents()
	touching.clear_reagents()
	nutrition = max_nutrition
	calories = max(calories, CALORIE_START)
	malnourishment = 0
	water = max_water

	restore_blood()
	shock_stage = 0
	traumatic_shock = 0
	for (var/obj/item/organ/external/E in organs)
		E.pain = 0
	..()


/mob/living/human/relaymove(var/mob/living/user, direction) // Devour code, leben left-overs of a non-human mob.
	if ((user in stomach_contents) && istype(user))
		if (user.last_special <= world.time)
			user.last_special = world.time + 50
			visible_message("<span class='danger'>You hear something rumbling inside [src]'s stomach...</span>")
			var/obj/item/I = user.get_active_hand()
			if (I && I.force)
				var/d = rand(round(I.force / 4), I.force)
				if (istype(src, /mob/living/human))
					var/mob/living/human/H = src
					var/obj/item/organ/external/organ = H.get_organ("chest")
					if (istype(organ))
						if (organ.take_damage(d, FALSE))
							H.UpdateDamageIcon()
					H.updatehealth()
				else
					take_organ_damage(d)
				user.visible_message("<span class='danger'>[user] attacks [src]'s stomach wall with the [I.name]!</span>")

				if (prob(getBruteLoss() - 50))
					if (!release_stomach_contents()) return FALSE
					gib()

// A swallowed body may have left through protected sleep or another transfer.
// A stale list entry grants no ownership to teleport it back during release.
/// Moves everything in this human's stomach onto their tile. Returns FALSE if an item cannot be placed.
/mob/living/human/proc/release_stomach_contents()
	for (var/atom/movable/A in stomach_contents.Copy())
		if (A.loc != src)
			stomach_contents.Remove(A)
			continue
		if (!A.persistence_set_loc(loc)) return FALSE
		stomach_contents.Remove(A)
	return TRUE

/mob/living/human/gib()
	for (var/mob/M in src)
		if (M in stomach_contents)
			stomach_contents.Remove(M)
		M.loc = loc
		for (var/mob/N in viewers(src, null))
			if (N.client)
				N.show_message(text("<span class = 'red'><b>[M] bursts out of [src]!</b></span>"), 2)
	..()

/mob/living/human/attack_hand(mob/M as mob)
	if (!istype(M, /mob/living/human)) return
	if (offline_sleep_refuses(M)) return
	if (ishuman(M))
		var/mob/living/human/H = M
		var/obj/item/organ/external/temp = H.organs_by_name["r_hand"]
		if (H.hand)
			temp = H.organs_by_name["l_hand"]
		if (temp && !temp.is_usable())
			to_chat(H, SPAN_RED("You can't use your [temp.name]."))
			return

	return

/mob/living/human/electrocute_act(var/shock_damage, var/obj/source, var/siemens_coeff = 1.0, var/def_zone = null)
	if (status_flags & GODMODE)	return FALSE	//godmode
	shock_damage *= siemens_coeff
	if (shock_damage<1)
		return FALSE

	apply_damage(shock_damage, BURN, def_zone, used_weapon="Electrocution")
	playsound(loc, "sparks", 50, TRUE, -1)
	if (shock_damage > 15)
		visible_message(
			"<span class = 'red'>[src] was shocked by the [source]!</span>", \
			"<span class = 'red'><b>You feel a powerful shock course through your body!</b></span>", \
			"<span class = 'red'>You hear a heavy electrical crack.</span>" \
		)
		Stun(10)//This should work for now, more is really silly and makes you lay there forever
		Weaken(10)
	else
		visible_message(
			"<span class = 'red'>[src] was mildly shocked by the [source].</span>", \
			"<span class = 'red'>You feel a mild shock course through your body.</span>", \
			"<span class = 'red'>You hear a light zapping.</span>" \
		)
		body_motion_jolt()

	var/datum/effect/effect/system/spark_spread/s = new /datum/effect/effect/system/spark_spread
	s.set_up(5, TRUE, loc)
	s.start()

	return shock_damage

/mob/living/human/swap_hand()
	var/obj/item/weapon/material/magic/wand/W = get_active_hand()
	if (!istype(W))
		W = get_inactive_hand()
	if (istype(W) && W.chewing_gum_sticky)
		if (W.peeling_gum == 2)
			W.peeling_gum = 0
		else if (W.peeling_gum == 1)
			to_chat(src, SPAN_WARNING("You are already peeling \the [W]!"))
			return
		else
			W.peeling_gum = 1
			to_chat(src, SPAN_WARNING("You start peeling \the [W] off your fingers to swap hands... it's incredibly sticky!"))
			var/old_loc = loc
			spawn(0)
				if (do_after(src, 30, old_loc))
					if ((get_active_hand() == W || get_inactive_hand() == W) && loc == old_loc)
						to_chat(src, SPAN_NOTICE("You finally peel \the [W] off and swap hands."))
						W.peeling_gum = 2
						swap_hand()
					else
						W.peeling_gum = 0
				else
					W.peeling_gum = 0
			return

	hand = !( hand )
	paper_authoring_notify(src, "hand")
	for (var/obj/screen/inventory/hand/H in HUDinventory)
		H.update_icon()
	if (istype(src, /mob/living/human))
		var/mob/living/human/H = src
		if (H.using_look())
			look_into_distance(src, FALSE)
		if (using_drone)
			unset_using_drone()
	return



/// Handles a help-intent shake or pat from M: examines self, pats out flames, or wakes and comforts this human.
/mob/living/human/proc/help_shake_act(mob/living/human/M)
	if (health >= config.health_threshold_crit)
		if (src == M && istype(src, /mob/living/human))
			var/mob/living/human/H = src
			H.exam_self()
		else if (on_fire)
			playsound(loc, 'sound/weapons/thudswoosh.ogg', 50, TRUE, -1)
			if (M.on_fire)
				M.visible_message("<span class='warning'>[M] tries to pat out \the [src]'s flames, but to no avail!</span>",
				"<span class='warning'>You try to pat out \the [src]'s flames, but to no avail! Put yourself out first!</span>")
			else
				M.visible_message("<span class='warning'>[M] tries to pat out \the [src]'s flames!</span>",
				"<span class='warning'>You try to pat out \the [src]'s flames! Hot!</span>")
				if (do_mob(M, src, 15))
					fire_stacks -= 0.5
					if (prob(10) && (M.fire_stacks <= 0))
						M.fire_stacks += 1
					M.IgniteMob()
					if (M.on_fire)
						M.visible_message("<span class='danger'>The fire spreads from \the [src] to \the [M]!</span>",
						"<span class='danger'>The fire spreads to you as well!</span>")
					else
						fire_stacks -= 0.5 //Less effective than stop, drop, and roll - also accounting for the fact that it takes half as long.
						if (fire_stacks <= 0)
							M.visible_message("<span class='warning'>[M] successfully pats out \the [src]'s flames.</span>",
							"<span class='warning'>You successfully pat out [src]'s flames.</span>")
							ExtinguishMob()
							fire_stacks = FALSE
		else
			var/t_him = "it"
			if (gender == MALE)
				t_him = "him"
			else if (gender == FEMALE)
				t_him = "her"
			if (istype(src,/mob/living/human) && src:w_uniform)
				var/mob/living/human/H = src
				H.w_uniform.add_fingerprint(M)

			var/show_ssd
			var/mob/living/human/H = src
			if (istype(H)) show_ssd = H.species.show_ssd
			if (show_ssd && ssd_check())
				M.visible_message("<span class='notice'>[M] shakes \the [src] trying to wake [t_him] up!</span>", \
									"<span class='notice'>You shake \the [src], but they do not respond... Maybe they have shell shock?</span>")
			else if (lying || sleeping)
				AdjustSleeping(-5)
				if (!sleeping)
					resting = 0
				M.visible_message("<span class='notice'>[M] shakes \the [src] trying to wake [t_him] up!</span>", \
									"<span class='notice'>You shake \the [src] trying to wake [t_him] up!</span>")
			else
				var/mob/living/human/hugger = M
				if (istype(hugger))
					hugger.species.hug(hugger,src)
				else
					M.visible_message("<span class='notice'>[M] hugs \the [src] to make [t_him] feel better!</span>", \
								"<span class='notice'>You hug \the [src] to make [t_him] feel better!</span>")
				if (M.fire_stacks >= (fire_stacks + 3))
					fire_stacks += 1
					M.fire_stacks -= 1
				if (M.on_fire)
					IgniteMob()
			AdjustParalysis(-3)
			AdjustStunned(-3)
			AdjustWeakened(-3)

			playsound(loc, 'sound/weapons/thudswoosh.ogg', 50, TRUE, -1)

/// Returns how well this human is protected against bright light. Always FALSE here.
/mob/living/human/proc/eyecheck()
	return FALSE

// ++++ROCKDTBEN++++ MOB PROCS -- Ask me before touching.
// Stop! ... Hammertime! ~Carn

/// Returns this human's DNA datum.
/mob/living/human/proc/getDNA()
	return dna

/// Hook to replace this human's DNA with newDNA. Does nothing by default.
/mob/living/human/proc/setDNA(var/datum/dna/newDNA)
	return
//	dna = newDNA

// ++++ROCKDTBEN++++ MOB PROCS //END

/mob/living/human/clean_blood()
	. = ..()
	if (ishuman(src))
		var/mob/living/human/H = src
		if (H.gloves)
			if (H.gloves.clean_blood())
				H.update_inv_gloves(0)
			H.gloves.germ_level = FALSE
		else
			if (H.bloody_hands)
				H.bloody_hands = FALSE
				H.update_inv_gloves(0)
			H.germ_level = FALSE
	update_icons()	//apply the now updated overlays to the mob

//Throwing stuff
/// Hook for throwing an item at target. Does nothing by default.
/mob/proc/throw_item(atom/target)
	return

/mob/living/human/throw_item(atom/target)

	throw_mode_off()

	if (usr.stat || !target)
		return

	if (target.type == /obj/screen) return

	var/atom/movable/item = get_active_hand()

	if (!item) return

	// hack to stop people from throwing molotovs over the grace wall - Kachnov
	if (ishuman(src) && !istype(get_area(src), /area/caribbean/admin))
		var/mob/living/human/H = src
		if (H.original_job)
			if (istype(item, /obj/item/weapon/reagent_containers/food/drinks/bottle))
				var/obj/item/weapon/reagent_containers/food/drinks/bottle/B = item
				if (B.rag && B.rag.on_fire)
					var/nothrow = FALSE
					if (map.ID == MAP_OCCUPATION)
						return
					else if (map && !map.faction1_can_cross_blocks() && H.faction_text == map.faction1)
						nothrow = TRUE
					else if (map && !map.faction2_can_cross_blocks() && H.faction_text == map.faction2)
						nothrow = TRUE
					if (nothrow)
						to_chat(src, SPAN_DANGER("You can't throw a molotov yet."))
						return

	if (istype(item, /obj/item/weapon/grab))
		var/obj/item/weapon/grab/G = item
		item = G.throw_held() //throw the person instead of the grab
		if (ismob(item))
			var/turf/start_T = get_turf(loc) //Get the start and target tile for the descriptors
			var/turf/end_T = get_turf(target)
			if (start_T && end_T)
				var/mob/M = item
				var/start_T_descriptor = "<font color='#6b5d00'>tile at [start_T.x], [start_T.y], [start_T.z] in area [get_area(start_T)]</font>"
				var/end_T_descriptor = "<font color='#6b4400'>tile at [end_T.x], [end_T.y], [end_T.z] in area [get_area(end_T)]</font>"

				M.append_attack_log(text("\[[time_stamp()]\] <font color='orange'>Has been thrown by [usr.name] ([usr.ckey]) from [start_T_descriptor] with the target [end_T_descriptor]</font>"))
				usr.append_attack_log(text("\[[time_stamp()]\] <font color='red'>Has thrown [M.name] ([M.ckey]) from [start_T_descriptor] with the target [end_T_descriptor]</font>"))
				msg_admin_attack("[usr.name] ([usr.ckey]) has thrown [M.name] ([M.ckey]) from [start_T_descriptor] with the target [end_T_descriptor] (<A HREF='?_src_=holder;adminplayerobservecoodjump=1;X=[usr.x];Y=[usr.y];Z=[usr.z]'>JMP</a>)", usr.ckey, M.ckey)

	if (!item || item.nothrow) return //Grab processing has a chance of returning null

	var/throwtime_divider = 4
	if (istype(item, /obj/item/weapon/material/thrown))
		var/mob/living/human/H = src
		H.adaptStat("throwing", 0.05)
	else if (isitem(item))
		var/mob/living/human/H = src
		var/obj/item/I = item
		switch (I.w_class)
			if (2)
				throwtime_divider *= 3 + H.getStat("throwing")/100
			if (3)
				throwtime_divider *= 2 + H.getStat("throwing")/100
			if (4)
				throwtime_divider *= 1 + H.getStat("throwing")/100
			if (5)
				throwtime_divider *= 0.5 + H.getStat("throwing")/100
	else if (ismob(item))
		var/mob/living/human/H = src
		throwtime_divider *= 0.5 + H.getStat("throwing")/100
	//actually throw it!

	src.visible_message(SPAN_WARNING("[src] prepares to throw \the [item]!"), SPAN_WARNING("You prepare to throw \the [item]!"))
	if (item && do_after(src, max(1, round(abs_dist(src, target)/throwtime_divider)), get_turf(src)))
		playsound(src, 'sound/effects/throw.ogg', 50, TRUE)
		body_motion_throw(target)
		remove_from_mob(item)
		item.loc = loc
		// Thrown down from an airship's gondola (pedal_airship_combat.dm).
		if (aloft_pedal_airships.len || air_hull_crafts.len)
			if (isturf(target))
				target = airborne_aim_turf(src, target)
			var/turf/gondola = airborne_launch_turf(src, target)
			if (gondola)
				item.loc = gondola
		src.visible_message(SPAN_WARNING("[src] throws \the [item]!"), SPAN_WARNING("You throw \the [item]!"))
		if (istype(item, /obj/item/ammo_casing))
			var/obj/item/ammo_casing/NI = item
			NI.randomrotation()

		if (ismob(item))
			for (var/obj/item/weapon/grab/G in contents)
				if (G.affecting == item)
					qdel(G)
					break

		if (!lastarea)
			lastarea = get_area(loc)
		if (lastarea.has_gravity == FALSE)
			inertia_dir = get_dir(target, src)
			step(src, inertia_dir)



		/* 2 throw range for mobs, MGs
		 * 4 throw range for smgs
		 * old max throw range was 7, now its 11 - Kachnov */
		var/throw_range = 2
		if (isitem(item))
			var/obj/item/I = item
			throw_range = 12 - (I.w_class * 2)

		item.throw_at(target, throw_range, item.throw_speed, src)

/mob/living/human/fire_act(temperature)
	..()
	var/temp_inc = max(min(BODYTEMP_HEATING_MAX*(1-get_heat_protection()), temperature - bodytemperature), FALSE)
	bodytemperature += temp_inc

/mob/living/human/can_use_hands()
	if (handcuffed)
		return FALSE
	if (buckled && !istype(buckled, /obj/structure/bed/chair) && !istype(buckled, /obj/structure/vehicle/magic/mop)) // buckling does not restrict hands
		return FALSE
	return TRUE

/mob/living/human/restrained()
	if (handcuffed)
		return TRUE
	return FALSE

/mob/living/human/u_equip(obj/item/W as obj)
	if (!W)	return FALSE

	else if (W == handcuffed)
		handcuffed = null
		update_inv_handcuffed()
		if (buckled && buckled.buckle_require_restraints)
			buckled.unbuckle_mob()

	else if (W == legcuffed)
		legcuffed = null
		update_inv_legcuffed()
	else
	 ..()

	return

/mob/living/human/Bump(var/atom/movable/AM, yes)
	if (istype(AM, /obj/item/football))
		football_bump(AM)
	else if (istype(AM, /mob/living/human))
		var/mob/living/human/HM = AM
		if (HM.civilization != src.civilization && (HM.dir == OPPOSITE_DIR(src.dir) || findtext(HM.original_job_title, "goalkeeper") || findtext(src.original_job_title, "goalkeeper")))
			football_bump(AM)
	if (now_pushing || !yes)
		return
	if (fling_closing_door(AM))
		return
	if (sprint_collide(AM))
		return
	if (try_bump_mining(AM))
		return
	if (try_bump_chopping(AM))
		return
	..()

/mob/living/human/slip(var/slipped_on,stun_duration=8)
	if (buckled)
		return FALSE
	stop_pulling()
	to_chat(src, "<span class='warning'>You slipped on [slipped_on]!</span>")
	playsound(loc, 'sound/misc/slip.ogg', 50, TRUE, -3)
	Stun(stun_duration)
	Weaken(Floor(stun_duration/2))
	return TRUE

/// Adds magnitude to the named chemical effect currently active on this human.
/mob/living/human/proc/add_chemical_effect(var/effect, var/magnitude = 1)
	if (effect in chem_effects)
		chem_effects[effect] += magnitude
	else
		chem_effects[effect] = magnitude

/mob/living/human/get_default_language()
	if (default_language)
		return default_language

	if (!species)
		return null
	return species.default_language ? all_languages[species.default_language] : null

/mob/living/human/show_inv(mob/user as mob)
	if(user.incapacitated()  || !user.Adjacent(src))
		return
	if (offline_sleep_refuses(user))
		return
	user.set_using_object(src)
	var/dat = {"
	<b><HR><FONT size=3>[name]</FONT></b>
	<BR><HR>
	<BR><b>Head(Mask):</b> <A href='?src=\ref[src];item=mask'>[(wear_mask ? wear_mask : "Nothing")]</A>
	<BR><b>Left Hand:</b> <A href='?src=\ref[src];item=l_hand'>[(l_hand ? l_hand  : "Nothing")]</A>
	<BR><b>Right Hand:</b> <A href='?src=\ref[src];item=r_hand'>[(r_hand ? r_hand : "Nothing")]</A>
	<BR><b>Back:</b> <A href='?src=\ref[src];item=back'>[(back ? back : "Nothing")]</A>
	<BR><A href='?src=\ref[src];item=pockets'>Empty Pockets</A>
	<BR><A href='?src=\ref[user];refresh=1'>Refresh</A>
	<BR><A href='?src=\ref[user];mach_close=inventory'>Close</A>
	<BR>"}
	show_browse(user, dat, "window=inventory;size=325x500")
	onclose(user, "inventory")
	return

/// Returns how full this human is, from nutrition plus the nutriment in their reagents.
/mob/living/human/proc/get_fullness()
	return (nutrition + (reagents.get_reagent_amount("nutriment") * 25)) + 160

// Fullness above which a character refuses more food. It was a fixed 580, set
// when a full stomach was 400 nutrition (400 + 160 = 560, so only food still
// being digested could pass it). It follows max_nutrition so that a larger
// stomach does not turn people away while their hunger bar still has room.
// The stomach can be stuffed past full to bank calories (diet/calories.dm).
/// Returns the food fullness above which this human is overfed.
/mob/living/human/proc/food_fullness_limit()
	return stomach_capacity() + 180

// Food already absorbed plus food still in the stomach. Unlike get_fullness(),
// this counts what was just swallowed, so it shows when someone has been
// force-fed past what they can hold.
/// Returns the food fullness of this human's stomach, counting nutrition and ingested nutriments.
/mob/living/human/proc/stomach_food_fullness()
	. = nutrition
	if (!ingested)
		return
	for (var/datum/reagent/nutriment/N in ingested.reagent_list)
		. += N.volume * N.nutriment_factor

// Water already absorbed plus the liquid still in the stomach (about 15
// hydration per unit, as plain water gives).
/// Returns the drink fullness of this human's stomach, counting water and ingested liquids.
/mob/living/human/proc/stomach_water_fullness()
	. = water
	if (!ingested)
		return
	var/liquid = ingested.total_volume
	for (var/datum/reagent/nutriment/N in ingested.reagent_list)
		liquid -= N.volume
	. += max(0, liquid) * 15

/// Returns the drink fullness above which this human is overfed.
/mob/living/human/proc/drink_fullness_limit()
	return max_water + 150

// TRUE once force-feeding has pushed food or drink past what the stomach holds.
/// Returns TRUE when this human's stomach holds more food or drink than the limits allow.
/mob/living/human/proc/is_overfed()
	return stomach_food_fullness() > food_fullness_limit() || stomach_water_fullness() > drink_fullness_limit()

/// Returns TRUE when this human's species can feel pain.
/mob/living/human/proc/can_feel_pain(var/check_organ)
	return !(species && species.flags & NO_PAIN)
