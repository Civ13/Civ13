/obj/item/projectile
	name = "projectile"
	icon = 'icons/obj/projectiles.dmi'
	icon_state = "bullet"
	density = FALSE								// we no longer use Bump() to detect collisions - Kachnov
	anchored = TRUE								// There's a reason this is here, Mport. God fucking damn it -Agouri. Find&Fix by Pete. The reason this is here is to stop the curving of emitter shots.
	pass_flags = PASSTABLE
	animate_movement = 0
	mouse_opacity = FALSE
	value = 0
	flags = CONDUCT
	var/angle = 0
	var/direction = EAST
	var/bumped = FALSE							// Prevents it from hitting more than one guy at once
	var/def_zone = ""							// Aiming at
	var/mob/firer = null						// Who shot it
	var/firer_original_dir = null
	var/obj/item/firedfrom = null	// object which shot it
	var/silenced = FALSE						// Attack message
	var/yo = null
	var/xo = null
	var/current = null
	var/shot_from = ""							// name of the object which shot us
	var/atom/original							// the target clicked (not necessarily where the projectile is headed). Should probably be renamed to 'target' or something.
	var/turf/starting							// the projectile's starting turf
	var/list/permutated = list()				// we've passed through these atoms, don't try to hit them again
	// Bodies this shot has already reached, so one straddling two tiles is
	// only ever tried once.
	var/tmp/list/bodies_passed = list()

	var/blockedhit = FALSE						// If blocked by shield/armor/etc

	var/launch_from_trench = FALSE
	var/overcoming_trench = FALSE 				// If bullet flies out of trench, it will be more difficult to hit a target in another trench

	var/fired_from_turret = FALSE
	var/fired_from_deck_axis = null // Fired from on top of this vehicle (vehicle_decks.dm).
	var/obj/structure/vehicleparts/axis/fired_from_axis = null

	var/p_x = 16
	var/p_y = 16								// the pixel location of the tile that the player clicked. Default is the center

	var/accuracy = 0
	var/dispersion = 0.0

	var/damage = 10
	var/damage_type = BRUTE						// BRUTE, BURN, TOX, OXY, CLONE, HALLOSS are the only things that should be in here
	var/nodamage = FALSE						// Determines if the projectile will skip any damage inflictions
	var/taser_effect = FALSE					// If set then the projectile will apply it's agony damage and stun damage using stun_effect_act() to mobs it hits, and other damage will be ignored
	var/check_armor = "gun"						// Defines what armor to use when it hits things.  Must be set to gun, arrow, energy or bomb	//Cael - bio and rad are also valid
	var/projectile_type = /obj/item/projectile
	var/penetrating = 0							// If greater than zero, the projectile will pass through dense objects as specified by on_penetrate()
	var/gibs = FALSE
	var/crushes = FALSE
	var/kill_count = 35							// This will de-increment every process(). When == 0, it will delete the projectile.
		//Effects
	var/stun = FALSE
	var/weaken = FALSE
	var/paralyze = FALSE
	var/irradiate = FALSE
	var/stutter = FALSE
	var/eyeblur = FALSE
	var/drowsy = FALSE
	var/agony = FALSE
	var/poisonous = FALSE
	var/embed = FALSE							// whether or not the projectile can embed itself in the mob

	var/hitscan = 0		// whether the projectile should be hitscan
	var/did_muzzle_effect = FALSE

	// effect types to be used
	var/muzzle_type
	var/tracer_type
	var/impact_type = /obj/effect/projectile/impact

	var/passed_trenches = 0 					// Number of tiles with trenches that a bullet passed in a row

	var/datum/plot_vector/trajectory	// used to plot the path of the projectile
	var/datum/vector_loc/location		// current location of the projectile in pixel space
	var/matrix/effect_transform			// matrix to rotate and scale projectile effects - putting it here so it doesn't
										// have to be recreated multiple times

	armor_penetration = 90

	/* since a lot of WW2 guns use similar ammo, this is calculated during runtime
	 * based on gun type and the distance between the firer and person hit.
	 * Right now, only boltactions & heavysniper guns get a high KD chance. */\

	var/KD_chance = 5
	var/execution = FALSE

	var/is_shrapnel = FALSE

	var/useless = FALSE

	var/btype = "normal" 				// normal, AP (armor piercing) and HP (hollow point)
	var/atype = "normal"
	should_save = 0

/obj/item/projectile/New()
	..()
	damage *=global_damage_modifier

// The AP/HP profile (ammo_profiles.dm) is applied once, from the values the
// round had before any profile, so calling checktype again (crafting, loading,
// a restored round) never compounds it.
/obj/item/projectile/var/applied_btype = "normal"
/obj/item/projectile/var/base_damage = null
/obj/item/projectile/var/base_penetrating = null
/obj/item/projectile/var/base_armor_penetration = null

/// Applies the projectile's ammo type (AP, HP and so on) to its damage and penetration stats.
/obj/item/projectile/proc/checktype()
	if (btype == applied_btype)
		return
	if (isnull(base_damage))
		base_damage = damage
		base_penetrating = penetrating
		base_armor_penetration = armor_penetration
	else
		damage = base_damage
		penetrating = base_penetrating
		armor_penetration = base_armor_penetration
	applied_btype = btype
	var/datum/ammo_profile/profile = ammo_profile(btype)
	profile.apply(src)

/obj/item/projectile/Destroy()
	projectile_list -= src
	impact_result = null
	walk(src, 0)
	..()

//TODO: make it so this is called more reliably, instead of sometimes by bullet_act() and sometimes not
/// Applies on-hit effects to a living target, scaled by blocked. Returns FALSE if fully blocked or not applicable.
/obj/item/projectile/proc/on_hit(var/atom/target, var/blocked = FALSE, var/def_zone = null)
	if (blocked >= 2)		return FALSE//Full block
	if (!isliving(target))	return FALSE
	if (isanimal(target))	return FALSE
	var/mob/living/L = target
	// Taser rounds already applied stun and agony through stun_effect_act(),
	// scaled by electrical protection; never apply them unscaled again (issue 6977).
	var/hit_stun = taser_effect ? 0 : stun
	var/hit_agony = taser_effect ? 0 : agony
	L.apply_effects(hit_stun, weaken, paralyze, irradiate, stutter, eyeblur, drowsy, hit_agony, poisonous, blocked)
	return TRUE

/// Handles the projectile hitting A, creating the impact effect and sound, and cleaning up shortly after.
/obj/item/projectile/proc/on_impact(var/atom/A, play_sound = TRUE)
	impact_effect()		// generate impact effect
	if (!istype(src, /obj/item/projectile/magic) && play_sound)
		playsound(src, "ric_sound", 50, TRUE, -2)

	spawn(25)
		if (src)
			qdel(src)
	return TRUE

//Checks if the projectile is eligible for embedding. Not that it necessarily will.
/// Returns TRUE when the projectile may embed in its target.
/obj/item/projectile/proc/can_embed()
	//embed must be enabled and damage type must be brute
	if (!embed || damage_type != BRUTE)
		return FALSE
	return TRUE

/// Returns the damage the projectile does to structures.
/obj/item/projectile/proc/get_structure_damage()
	if (damage_type == BRUTE || damage_type == BURN)
		return damage
	return FALSE

//return TRUE if the projectile should be allowed to pass through after all, FALSE if not.
/// Returns TRUE when the projectile passes through A, usually unless it hits a wall.
/obj/item/projectile/proc/check_penetrate(var/atom/A)
	if (istype(A, /turf/wall))
		if (prob(92))
			return FALSE
	return TRUE

/// Checks whether user can hit target with this projectile.
/obj/item/projectile/proc/check_fire(atom/target as mob, var/mob/living/user as mob)  //Checks if you can hit them or not.
	check_trajectory(target, user, pass_flags, flags)

//sets the click point of the projectile using mouse input params
/// Sets the projectile's click point from the pixel coordinates in params.
/obj/item/projectile/proc/set_clickpoint(var/params)
	var/list/mouse_control = params2list(params)
	if (mouse_control["icon-x"])
		p_x = text2num(mouse_control["icon-x"])
	if (mouse_control["icon-y"])
		p_y = text2num(mouse_control["icon-y"])

	//randomize clickpoint a bit based on dispersion
	if (dispersion)
		var/radius = round((dispersion*0.443)*world.icon_size*0.8) //0.443 = sqrt(pi)/4 = 2a, where a is the side length of a square that shares the same area as a circle with diameter = dispersion
		p_x = between(0, p_x + rand(-radius, radius), world.icon_size)
		p_y = between(0, p_y + rand(-radius, radius), world.icon_size)

// How much of a body each part takes up, as a percentage. The same for everybody, so
// nobody carries (or saves) a copy.
/proc/projectile_zone_size(zone)
	var/static/list/sizes = null
	if (!sizes)
		sizes = list(
			"head" = 10,
			"eyes" = 1,
			"mouth" = 1,
			"chest" = 25,
			"groin" = 20,
			"l_arm" = 15,
			"l_hand" = 5,
			"r_arm" = 15,
			"r_hand" = 5,
			"l_leg" = 20,
			"l_foot" = 5,
			"r_leg" = 20,
			"r_foot" = 5
		)
	return sizes[zone]

// The parts a shot at zone can hit instead.
/proc/projectile_nearby_zones(zone)
	var/static/list/nearby = null
	if (!nearby)
		nearby = list(
			"head" = list("eyes", "mouth", "chest", "l_arm", "r_arm"),
			"eyes" = list("head", "mouth", "chest", "l_arm", "r_arm"),
			"mouth" = list("head", "eyes", "chest", "l_arm", "r_arm"),
			"chest" = list("eyes", "mouth", "head", "groin", "l_arm", "r_arm", "r_hand", "l_hand", "r_leg", "l_leg"),
			"groin" = list("chest", "l_arm", "r_arm", "r_hand", "l_hand", "l_leg", "r_leg"),
			"l_arm" = list("eyes", "mouth", "head", "chest", "groin", "l_hand", "l_leg"),
			"l_hand" = list("chest", "groin", "l_arm", "l_leg", "l_foot"),
			"r_arm" = list("eyes", "mouth", "head", "chest", "groin", "r_hand", "r_leg"),
			"r_hand" = list("chest", "groin", "r_arm", "r_leg", "r_foot"),
			"l_leg" = list("chest", "l_foot", "r_leg", "r_foot","groin", "l_arm", "l_hand"),
			"l_foot" = list("l_leg", "r_leg", "r_foot","groin", "l_hand", "l_arm"),
			"r_leg" = list("chest", "r_foot", "l_leg", "l_foot","groin", "r_arm", "r_hand"),
			"r_foot" = list("r_leg", "l_leg", "l_foot","groin", "r_hand", "r_arm")
		)
	return nearby[zone]

//called to launch a projectile from a gun
/// Launches the projectile at target from launcher for user, aimed at target_zone with offsets.
/obj/item/projectile/proc/launch(atom/target, mob/user, obj/item/launcher, var/target_zone, var/x_offset=0, var/y_offset=0)

	var/turf/curloc = get_turf(launcher)
	var/turf/targloc = get_turf(target)

	if (!istype(targloc) || !istype(curloc))
		qdel(src)
		return TRUE

	// Fired down from an airship's gondola at the ground below (pedal_airship_combat.dm).
	if (aloft_pedal_airships.len || air_hull_crafts.len)
		var/turf/aimed = airborne_aim_turf(user, targloc)
		if (aimed != targloc)
			if (target == targloc)
				target = aimed
			targloc = aimed
		var/turf/gondola = airborne_launch_turf(user, targloc)
		if (gondola)
			curloc = gondola

	if (!persistence_movement_allowed(src, curloc)) return TRUE

	if (istype(curloc, /turf/floor/trench))
		launch_from_trench = TRUE

	// Fired from on top of a vehicle: its own walls never stop the shot.
	fired_from_deck_axis = vehicle_deck_axis(user)
	if(user.buckled)
		for (var/obj/structure/turret/T in curloc) // any storey: a turret fills its vehicle's tile
			fired_from_turret = TRUE
			layer = 11
		for (var/obj/structure/vehicleparts/frame/F in curloc)
			fired_from_axis = F.axis

	firer = user
	firer_original_dir = firer.dir
	firedfrom = launcher

	alpha = 0

	if (istype(firedfrom, /obj/item/weapon/gun/projectile/automatic/stationary))
		if (prob(80))
			def_zone = "chest"
	else
		def_zone = target_zone

	if (!def_zone)
		def_zone = "chest"

	if (user == target) //Shooting yourself
		do_bullet_act(user, target_zone)
		on_impact(user)
		qdel(src)
		return FALSE

	// Lofts and crawlspaces (loft_storeys.dm): a shot straight up or down
	// through the boards of the firer's own tile.
	if (loft_shot_plan(user, target, targloc) && targloc == curloc)
		original = target
		starting = curloc
		loft_shot_cross(curloc)
		return FALSE

	if (targloc == curloc) //Shooting something in the same turf
		do_bullet_act(target, target_zone)
		on_impact(target)
		qdel(src)
		return FALSE

	original = target
	if (!persistence_set_loc(curloc)) return TRUE
	starting = curloc

	yo = targloc.y - curloc.y + y_offset
	xo = targloc.x - curloc.x + x_offset

	shot_from = launcher
	if (istype(launcher, /obj/item/weapon/gun))
		var/obj/item/weapon/gun/G = launcher
		if (G.silencer)
			silenced = TRUE
		else
			silenced = FALSE

	projectile_list += src

	return FALSE

/// Launches the projectile as shrapnel toward target.
/obj/item/projectile/proc/launch_fragment(atom/target, source_storey = 0)

	is_shrapnel = TRUE
	loft_storey = source_storey
	name = "shrapnel"

	var/turf/curloc = loc
	var/turf/targloc = get_turf(target)

	if (!istype(targloc) || !istype(curloc))
		qdel(src)
		return TRUE

	firer = null
	firedfrom = null
	def_zone = "chest"

	if (targloc == curloc) //Shooting something in the same turf
		do_bullet_act(target, "chest")
		on_impact(target)
		qdel(src)
		return FALSE

	original = target
	if (!persistence_set_loc(curloc)) return TRUE
	starting = curloc
	current = curloc

	yo = targloc.y - curloc.y
	xo = targloc.x - curloc.x

	shot_from = null
	silenced = FALSE

	projectile_list += src

	return FALSE

//called to launch a projectile from a gun
/// Launches the projectile from a gun toward target. Returns FALSE when it hit the shooter instead.
/obj/item/projectile/proc/launch_from_gun(atom/target, mob/user, obj/item/launcher, var/target_zone, var/x_offset=0, var/y_offset=0)
	if (user == target) //Shooting yourself
		do_bullet_act(user, target_zone)
		qdel(src)
		return FALSE

	if (!persistence_set_loc(get_turf(user))) return TRUE // move out into the world

	firer = user
	firer_original_dir = firer.dir
	firedfrom = launcher
	shot_from = launcher.name
	if (istype(launcher, /obj/item/weapon/gun))
		var/obj/item/weapon/gun/G = launcher
		if (G.silencer)
			silenced = TRUE
		else
			silenced = FALSE

	projectile_list += src

	return launch(target, user, launcher, target_zone, x_offset, y_offset)

//Used to change the direction of the projectile in flight.
/// Redirects the projectile toward new_target, starting from starting_loc.
/obj/item/projectile/proc/redirect(var/turf/new_target, var/atom/starting_loc)
	original = new_target

	setup_trajectory(starting_loc, new_target)
	// The height line was planned from the first start; a redirected shot uses flat rules.
	height_start = null

//Called when the projectile intercepts a mob. Returns TRUE if the projectile hit the mob, FALSE if it missed and should keep flying.
/// Resolves the projectile attacking target_mob at distance, with miss_modifier. Returns TRUE when it hit.
/obj/item/projectile/proc/attack_mob(var/mob/living/target_mob, var/distance, var/miss_modifier=0)
	if (firer && istype(firer, /mob/living/simple_animal/hostile/human) && target_mob && istype(target_mob, /mob/living/simple_animal/hostile/human))
		var/mob/living/simple_animal/hostile/human/HM = firer
		var/mob/living/simple_animal/hostile/human/HM2 = target_mob
		if(HM.faction == HM2.faction)
			return

	if (is_shrapnel)
		// Source-tile hits also come here, without the projectile movement filter.
		if (!target_mob || !loft_shot_reaches(target_mob))
			return FALSE
		var/hit_zone = "head"

		if (prob(50))
			for (var/zone in shuffle(organ_rel_size))
				if (prob(organ_rel_size[zone]))
					hit_zone = zone

		if (ishuman(target_mob))

			var/mob/living/human/H = target_mob
			if (hit_zone == "head")
				if (H.head && istype(H.head, /obj/item/clothing/head/helmet))
					var/obj/item/clothing/head/helmet/helmet = H.head
					if (helmet.block_check(src))
						visible_message(SPAN_WARNING("[H]'s helmet deflects the shrapnel!"))
						return TRUE
			else if (hit_zone == "chest")
				if (H.wear_suit && istype(H.wear_suit, /obj/item/clothing/suit/armor))
					var/obj/item/clothing/suit/armor/armor = H.wear_suit
					if (armor.block_check(src))
						visible_message(SPAN_WARNING("[H]'s armor deflects the shrapnel!"))
						return TRUE

		do_bullet_act(target_mob, hit_zone)
		if (blockedhit == FALSE)
			if (silenced)
				to_chat(target_mob, SPAN_DANGER("You've been hit in \the [parse_zone(hit_zone)] by the shrapnel!"))
				if (ishuman(target_mob))
					civ13_player_help().record_observed_injury(target_mob.client, target_mob, "reported_shrapnel_hit")
			else
				visible_message(SPAN_DANGER("\The [target_mob] is hit by the shrapnel in the [parse_zone(hit_zone)]!"))
		return FALSE

	if (!istype(target_mob))
		return FALSE

	// Only allow projectile guns and magic to hit mobs. - Kachnov / magic fix
	if ((!firedfrom || !istype(firedfrom, /obj/item/weapon/gun/projectile)) && !istype(src, /obj/item/projectile/magic))
		return FALSE

	if (!def_zone)
		def_zone = "chest"

	var/redirection_parts = projectile_nearby_zones(def_zone)
	var/hit_zone = null
	var/hitchance = projectile_zone_size(def_zone)

	var/distance_modifier = 5
	if (distance != 0)
		distance_modifier = 5 / sqrt(distance)

	if(distance <= 3)
		hitchance = 100

	hitchance = clamp(hitchance * distance_modifier, 0, 100)

	if (prob(hitchance))
		hit_zone = def_zone
	else
		for(var/part in redirection_parts)
			hitchance = clamp(projectile_zone_size(part), 0, 100)
			if (prob(hitchance) && !hit_zone)
				hit_zone = part

	if (hit_zone)
		// Variable damage that stays within the boundaries of the bullet's damage tier for this hit only.
		var/variation = 0
		switch (damage)
			if (DAMAGE_LOW-5 to DAMAGE_LOW+5)
				variation = damage - DAMAGE_LOW
			if (DAMAGE_MEDIUM-5 to DAMAGE_MEDIUM+5)
				variation = damage - DAMAGE_MEDIUM
			if (DAMAGE_MEDIUM_HIGH-5 to DAMAGE_MEDIUM_HIGH+5)
				variation = damage - DAMAGE_MEDIUM_HIGH
			if (DAMAGE_HIGH-5 to DAMAGE_HIGH+5)
				variation = damage - DAMAGE_HIGH
			if (DAMAGE_VERY_HIGH-5 to DAMAGE_VERY_HIGH+5)
				variation = damage - DAMAGE_VERY_HIGH
			if (DAMAGE_OH_GOD-5 to DAMAGE_OH_GOD+5)
				variation = damage - DAMAGE_OH_GOD
		var/base_hit_damage = damage
		var/damage_delta = 0
		if (variation > 0)
			damage_delta = rand(-variation, variation)
			damage += damage_delta
		do_bullet_act(target_mob, hit_zone)
		if (damage_delta && !QDELETED(src))
			if (damage == base_hit_damage + damage_delta)
				damage = base_hit_damage
			else if (base_hit_damage + damage_delta)
				damage *= base_hit_damage / (base_hit_damage + damage_delta)

	if (!target_mob)
		return
	
	if (hit_zone && istype(src, /obj/item/projectile/shell))
		var/obj/item/projectile/shell/S = src
		if(S.initiated)
			S.initiate(get_turf(target_mob))
			return

	//hit messages
	if (blockedhit == FALSE)
		if (silenced)
			if(hit_zone)
				to_chat(target_mob, "<span class='danger'>You've been hit in the [parse_zone(hit_zone)] by \the [src]!</span>")
				if (ishuman(target_mob))
					civ13_player_help().record_observed_injury(target_mob.client, target_mob, "reported_projectile_hit")
		else
			if(hit_zone)
				visible_message("<span class='danger'>\The [target_mob] is hit in the [parse_zone(hit_zone)]!</span>")//X has fired Y is now given by the guns so you can't tell who shot you if you could not see the shooter
		if (istype(target_mob, /mob/living/simple_animal/hostile/human/zombie))
			var/mob/living/simple_animal/hostile/human/zombie/Z = target_mob
			if(hit_zone)
				Z.limb_hit(hit_zone)
	if (istype(target_mob, /mob/living/simple_animal/hostile/human) && target_mob.stat != DEAD && prob(33))
		var/list/screamlist = list('sound/voice/screams/scream1.ogg','sound/voice/screams/scream2.ogg','sound/voice/screams/scream3.ogg','sound/voice/screams/scream4.ogg','sound/voice/screams/scream5.ogg','sound/voice/screams/scream6.ogg',)
		playsound(loc, pick(screamlist), 100, extrarange = 50)
	//admin logs
	if (!no_attack_log)
		if (istype(firer, /mob))

			var/attacker_message = "shot with \a [type]"
			var/victim_message = "shot with \a [type]"
			var/admin_message = "shot (\a [type])"

			admin_attack_log(firer, target_mob, attacker_message, victim_message, admin_message)
		else
			if (target_mob && target_mob.ckey)
				target_mob.append_attack_log("\[[time_stamp()]\] <b>UNKNOWN SUBJECT (No longer exists)</b> shot <b>[target_mob]/[target_mob.ckey]</b> with <b>\a [src]</b>")
				msg_admin_attack("UNKNOWN shot [target_mob] ([target_mob.ckey]) with \a [src] (<A HREF='?_src_=holder;adminplayerobservecoodjump=1;X=[target_mob.x];Y=[target_mob.y];Z=[target_mob.z]'>JMP</a>)", "", target_mob.ckey)

	//sometimes bullet_act() will want the projectile to continue flying
	if (!hit_zone)
		playsound(get_turf(target_mob), "miss_sound", 100, TRUE)
		return FALSE

	return TRUE

/// Returns the angle of the projectile's trajectory in degrees.
/obj/item/projectile/proc/get_angle()
	if (trajectory)
		var/angle = trajectory.return_angle()
		if (angle < 0)
			angle = 180 + (180 - abs(angle))
		return angle

/// Returns the distance travelled, in turfs.
/obj/item/projectile/proc/get_distance()
	return permutated.len

/// Returns the compass direction closest to the projectile's angle.
/obj/item/projectile/proc/get_direction()
	if(angle >= 10 && angle <= 80)
		return NORTHEAST
	else if(angle > 80 && angle < 100)
		return NORTH
	else if(angle >= 100 && angle <= 170)
		return NORTHWEST
	else if(angle > 170 && angle < 190)
		return WEST
	else if(angle >= 190 && angle <= 260)
		return SOUTHWEST
	else if(angle > 260 && angle < 280)
		return SOUTH
	else if(angle >= 280 && angle <= 350)
		return SOUTHEAST
	else
		return EAST

/// Handles the projectile passing through turf T, hitting what is there. Returns TRUE when it was stopped.
/obj/item/projectile/proc/handleTurf(var/turf/T, forced=0, var/list/untouchable = list())
	if(atype == "NUCLEAR")
		radiation_pulse(T, 	damage / 100, damage / 10, damage / 25, 0)
	if (!T || !istype(T))
		return FALSE

	if(starting == T && fired_from_turret)
		forceMove(T)
		permutated += T
		return TRUE

	if ((bumped && !forced) || (permutated.len && (permutated.Find(T))))
		return FALSE

	// A lobbed arrow flies over everything but hills (projectile_lob.dm).
	if (lobbed)
		return lob_enter(T)

	// Lofts and crawlspaces: the storey the shot flies on here (loft_storeys.dm).
	if ((loft_storey || loft_cross_turf) && loft_shot_enter(T))
		return FALSE

	var/direction = get_direction()
	var/turf/previous_step = starting
	if(T!= starting && permutated.len)
		previous_step = permutated[permutated.len]

	var/passthrough = TRUE //if the projectile should continue flying
	var/passthrough_message = null
	var/is_trench = istype(T, /turf/floor/trench)

	if(is_trench)
		passed_trenches += 1
	else
		passed_trenches = 0

	if (!is_trench && launch_from_trench && firer && firer.prone && !overcoming_trench)
		T.visible_message(SPAN_WARNING("\The [name] hits the wall of the trench!"))
		on_impact(previous_step)
		qdel(src)
		return FALSE

	if (!is_trench && launch_from_trench && !overcoming_trench)
		overcoming_trench = TRUE

	// Fire aimed at an aircraft's or airship's shadow may hit it instead
	// (aircraft_damage.dm, pedal_airship_combat.dm).
	if (!is_shrapnel && (airborne_aircraft.len || aloft_pedal_airships.len || air_hull_crafts.len) && T != starting)
		var/atom/overhead = airborne_overhead_hit(src, T)
		if (overhead)
			on_impact(overhead)
			qdel(src)
			return FALSE

	// Hills: ground above the shot's line stops it, and a line above a roof
	// passes over the building (projectile_heights.dm).
	var/height_verdict = height_enter(T)
	if (height_verdict == PROJECTILE_HEIGHT_OVER)
		forceMove(T)
		permutated += T
		return TRUE
	if (height_verdict == PROJECTILE_HEIGHT_GROUND)
		bumped = TRUE
		loc = null
		on_impact(T)
		qdel(src)
		return FALSE

	var/T_density = T.density
	for (var/atom/movable/AM in projectile_tile_order(T))
		if (untouchable.Find(AM) || (is_shrapnel && !loft_shot_reaches(AM)))
			continue

		if (istype(AM, /obj/structure/vehicleparts/frame))
			var/obj/structure/vehicleparts/frame/F = AM
			// Turret axis handling
			if (fired_from_turret && fired_from_axis && fired_from_axis == F.axis)
				forceMove(T)
				permutated += T
				return TRUE
			// A shot from on top of this vehicle flies over its own walls.
			if (fired_from_deck_axis && fired_from_deck_axis == F.axis)
				continue
			
			// Embrasure handling (flying out)
			var/back_penloc = F.get_wall_name(opposite_direction(direction))
			if (F.is_ambrasure(back_penloc) && T == starting)
				if(!istype(src, /obj/item/projectile/shell/missile))
					visible_message(SPAN_WARNING("A bullet flies out of the embrasure"))
				else
					var/obj/item/projectile/shell/missile/M = src
					M.initiate(T)
			else if (T != starting) // Checking for vehicle penetration (flying in)
				var/penloc = F.get_wall_name(direction)
				if (!F.CheckPen(src,penloc))
					F.bullet_act(src,penloc)
					passthrough = FALSE
					visible_message(SPAN_WARNING("\The [name] fails to penetrate \the [penloc] wall"))
					bumped = TRUE
					if (istype(src, /obj/item/projectile/shell))
						var/obj/item/projectile/shell/S = src
						if (!istype(src, /obj/item/projectile/shell/missile))
							S.initiate(previous_step)
						else
							forceMove(T)
							permutated += T
							on_impact(T)
							S.initiate(T)
					else
						on_impact(T)
						loc = null
						qdel(src)
					return FALSE
				else
					if (istype(src, /obj/item/projectile/shell))
						var/obj/item/projectile/shell/S = src
						on_impact(T)
						if(S.initiated)
							F.bullet_act(src,penloc)
							passthrough = TRUE
							forceMove(T)
							permutated += T
							S.initiate(T)
						else
							visible_message(SPAN_DANGER("\The [name] penetrates \the [penloc] wall!"))


		if (isliving(AM) && AM != firer && !is_firer_mount(AM))
			var/mob/living/L = AM
			if (L in bodies_passed)
				continue
			// A body filed under another tile is only reached where it is drawn.
			if (L.loc != T && !body_in_line(L, T))
				continue
			bodies_passed += L
			if (L != original && height_passes_over(los_target_top(L)))
				continue
			// Only people on the shot's own storey (loft_storeys.dm).
			if ((loft_storey || L.loft_floor) && storey_of(L) != loft_storey)
				continue
			// Nor anyone up in the sky storey: a plane is hit through her shadow (aircraft_damage.dm).
			if (L.aloft_in && aloft_aboard(L))
				continue
			// Bullet drop: aimed too high for the range, or held over too far.
			if (L == original && height_misses(L))
				continue
			if ((!L.lying || T == get_turf(original) || execution))
				var/obj/item/weapon/grab/G = locate() in L
				if (G && G.state >= GRAB_NECK && G.affecting.stat < UNCONSCIOUS)
					visible_message(SPAN_DANGER("[L] uses [G.affecting] as a shield!"))
					G.affecting.pre_bullet_act(src)
					attack_mob(G.affecting)
					if (!G.affecting.lying)
						passthrough = FALSE
				else
					var/firer_dist = get_dist(firer,T)
					var/hit_chace = 100
					var/tmp_zone = def_zone

					if (L.lying || L.prone)
						if (firer_dist > 3)
							hit_chace = 100 - (sqrt(firer_dist) * 15)

					if (is_trench)
						if (passed_trenches * 2 <= firer_dist)
							hit_chace = 100 - (sqrt(firer_dist) * 10)
							def_zone = "head"
							if (L.lying || L.prone)
								hit_chace = 0

					if (firer_dist <= 3)
						hit_chace = 100

					if (prob(hit_chace))
						passthrough = !attack_mob(L, firer_dist)
						if (!passthrough)
							bumped = TRUE
							loc = null
							on_impact(L, FALSE)
							qdel(src)
							return FALSE
						return TRUE
					else
						visible_message(SPAN_WARNING("\The [name] flies over \the [AM]!"))
					def_zone = tmp_zone

		else if (isobj(AM) && AM != firedfrom)
			var/obj/O = AM
			if ((loft_storey || O.invisibility) && loft_shot_passes(O))
				continue
			if (O.aloft_in && aloft_aboard(O))
				continue
			if (O != original && !istype(O, /obj/structure/vehicleparts/frame) && height_passes_over(los_target_top(O)))
				continue
			// Arrow slits and battlements cover one side only (castle_defences.dm).
			var/cover_verdict = directional_cover_verdict(O, src)
			if (cover_verdict == DIRECTIONAL_COVER_PASS)
				continue
			if (cover_verdict == DIRECTIONAL_COVER_BLOCK)
				O.pre_bullet_act(src)
				O.bullet_act(src, def_zone)
				passthrough = FALSE
				continue
			if ((istype(src, /obj/item/projectile/magic/pushum) || istype(src, /obj/item/projectile/magic/pullus)) && !O.anchored)
				do_bullet_act(O)
				on_impact(T)
				qdel(src)
				return FALSE
			if (O == original)
				var/hitchance = 0
				if (O.density)
					if (istype(O, /obj/covers/jail))
						hitchance = 0
					else
						hitchance = 100
				else if (isitem(O) && !density)
					if (istype(O, /obj/item/weapon/reagent_containers/food/drinks/bottle) || istype(O, /obj/item/weapon/reagent_containers/food/drinks/clay))
						hitchance = 100
					else
						hitchance = 0
				if (prob(hitchance))
					if (istype(O, /obj/structure))
						var/obj/structure/S = O
						if (!S.CanPass(src, original))
							on_impact(T)
							do_bullet_act(O)
							passthrough = FALSE
					else
						on_impact(T)
						do_bullet_act(O)
						bumped = TRUE
						loc = null
						qdel(src)
						return FALSE
					O.visible_message(SPAN_WARNING("\The [name] flies over \the [O]!"))

			if (!(istype(O, /obj/structure/vehicleparts/frame) && O.loc == src.loc))
				if (O.density || istype(O, /obj/structure/window/classic) || istype(O, /obj/structure/table))
					O.pre_bullet_act(src)
					if (O.bullet_act(src, def_zone) != PROJECTILE_CONTINUE)
						if (O && !O.gcDestroyed)
							if (O.density && !istype(O, /obj/structure))
								if (istype(O, /obj/covers))
									var/obj/covers/CVR = O
									if (prob(100-CVR.hardness) && CVR.density)
										passthrough = TRUE
										passthrough_message = SPAN_WARNING("\The [name] penetrates through \the [CVR]!")
									else
										passthrough = FALSE
								else if (istype(O, /obj/item/weapon/gun/projectile/automatic/stationary))
									var/obj/covers/MG = O
									if (prob(100-MG.hardness))
										passthrough = TRUE
									else
										passthrough = FALSE
								else
									passthrough = FALSE
							else if (istype(O, /obj/structure))
								var/obj/structure/S = O
								if (!S.CanPass(src, original))
									passthrough = FALSE
								else if (S.density)
									if (!S.climbable && !istype(S, /obj/structure/vehicleparts/frame))
										passthrough_message = SPAN_WARNING("\The [name] penetrates through \the [S]!")
				if (istype(O, /obj/covers/repairedfloor) && istype(src, /obj/item/projectile/shell))
					if ((src.atype == "cannonball" && prob(18)) || src.atype != "cannonball")
						O.pre_bullet_act(src)
						if (O.bullet_act(src, def_zone) != PROJECTILE_CONTINUE)
							if (O && !O.gcDestroyed)
								passthrough = FALSE

		if (istype(AM, /obj/structure/window/barrier))
			var/obj/structure/window/barrier/S = AM
			if (!S.CanPassOut(src))
				do_bullet_act(T)
				passthrough = FALSE

	if (T_density && !height_passes_over(T.opacity ? 3 : 1))
		passthrough = FALSE

	if (istype(src, /obj/item/projectile/shell))
		var/obj/item/projectile/shell/S = src
		if(S.initiated)
			on_impact(T)
			S.initiate(T)

	//penetrating projectiles can pass through things that otherwise would not let them
	if (((T.density || istype(T, /obj/structure/window/barrier)) && penetrating > 0))
		if (check_penetrate(T))
			passthrough = TRUE
			passthrough_message = SPAN_WARNING("\The [name] penetrates \the [T]!")
		--penetrating

	if (istype(src, /obj/item/projectile/shell))
		if (permutated.len > get_dist(starting, trajectory.target) + rand(0, 3))
			var/obj/item/projectile/shell/S = src
			on_impact(T)
			S.initiate(loc)
			return FALSE

	// The arc reached the ground inside this tile (projectile_heights.dm).
	if (passthrough && height_buries)
		passthrough = FALSE

	//the bullet passes through the turf
	if (passthrough)
		//move ourselves onto T so we can continue on our way.
		forceMove(T)
		permutated += T
		if (passthrough_message)
			T.visible_message(passthrough_message)
		return TRUE

	// for shrapnel
	bumped = TRUE

	// hack to make projectiles disappear immediately, not sure why qdel() doesn't work for this
	loc = null

	//stop flying
	on_impact(T)
	qdel(src)

	return FALSE


/obj/item/projectile/ex_act()
	return //explosions probably shouldn't delete projectiles

/obj/item/projectile/process()
	//plot the initial trajectory

	var/firstmove = FALSE
	alpha = 255

	if (!trajectory)
		setup_trajectory(loc)
		height_plan(starting)
		firstmove = TRUE
		alpha = 0

	// A lob takes longer in the air than a direct shot.
	if (lobbed && !lob_ready())
		return

	angle = get_angle()

	if (src && loc)
		if (--kill_count < 1)
			for (var/atom/movable/AM in loc)
				do_bullet_act(AM)
			do_bullet_act(loc)
			on_impact(loc) //for any final impact behaviours
			qdel(src)
			return
		var/area/block_area = get_area(src)
		if (map && firer && map.check_caribbean_block(firer, loc) && !map.allow_bullets_through_blocks.Find(block_area))
			qdel(src)
			return
		if ((!( current ) || loc == current))
			current = locate(min(max(x + xo, 1), world.maxx), min(max(y + yo, 1), world.maxy), z)

		trajectory.increment()	// increment the current location

		// just before we enter nullspace
		var/datum/vector_loc/next_location = trajectory.return_location(location)
		if (!next_location)
			for (var/atom/movable/AM in loc)
				do_bullet_act(AM)
			do_bullet_act(loc)
			on_impact(loc)
			qdel(src)
			return

		location = next_location		// update the locally stored location data
		next_location = null

		var/list/_untouchable = list()
		var/src_loc = get_turf(src)
		if (ismob(firer) && (!firer.prone && !firer.lying))
			if (firstmove)
				for (var/obj/structure/window/barrier/S in src_loc)
					_untouchable += S
			else
				for (var/obj/structure/barricade/B in src_loc)
					if (get_dist(firer, B) == 1)
						_untouchable += B

				// Incompleted wall (half walls)
				for (var/obj/covers/dirt_wall/blocks/incomplete/B in src_loc)
					if (get_dist(firer, B) == 1)
						_untouchable += B
				for (var/obj/covers/clay_wall/incomplete/B in src_loc)
					if (get_dist(firer, B) == 1)
						_untouchable += B
				for (var/obj/covers/clay_wall/sumerian/incomplete/B in src_loc)
					if (get_dist(firer, B) == 1)
						_untouchable += B
				for (var/obj/covers/brick_wall/incomplete/B in src_loc)
					if (get_dist(firer, B) == 1)
						_untouchable += B

		if (!handleTurf(loc, untouchable = _untouchable) || QDELETED(src))
			return
		before_move()
		forceMove(location.return_turf())
		update_icon()
		if (!did_muzzle_effect)
			muzzle_effect()
		else if (!bumped && loc)
			tracer_effect()
// A turf's contents include every body overlapping it, however slightly. One
// filed under a neighbouring tile is hit only where this shot's line crosses
// its box inside T: a shot hits a body where it is drawn.
/// Returns TRUE when mob L is close enough to the trajectory line to be hit on turf T.
/obj/item/projectile/proc/body_in_line(mob/living/L, turf/T)
	if (!trajectory || !istype(T) || !isturf(L.loc) || (!trajectory.offset_x && !trajectory.offset_y))
		return TRUE
	// The point plotted for T is one step behind the trajectory (process()
	// increments it before handling the current tile); T owns half a step
	// either side of it.
	var/cx = trajectory.loc_x - trajectory.offset_x
	var/cy = trajectory.loc_y - trajectory.offset_y
	if (round(cx / world.icon_size, 1) != T.x || round(cy / world.icon_size, 1) != T.y)
		return TRUE
	var/hx = trajectory.offset_x / 2
	var/hy = trajectory.offset_y / 2
	var/size = world.icon_size
	// The body's box in plot space (a tile's centre is x * icon_size).
	var/bx = L.x * size + L.step_x + L.bound_x - size / 2
	var/by = L.y * size + L.step_y + L.bound_y - size / 2
	return segment_crosses_box(cx - hx, cy - hy, cx + hx, cy + hy, bx, by, bx + L.bound_width, by + L.bound_height)

// A rider's own shots leave from the mount's tile; the mount must not catch them.
// What a projectile meets on T, in order. Someone standing on top of a
// vehicle (vehicle_decks.dm), or up through its roof hatch (vehicle_turn_out.dm),
// is above its walls: a shot aimed at them, or
// fired from on top of a vehicle, reaches them before the walls below.
/// Returns the mobs and objects on turf T in the order the projectile should hit them.
/obj/item/projectile/proc/projectile_tile_order(turf/T)
	var/list/riders = null
	for (var/mob/living/L in T) // any storey: each hit checks the storey
		if ((L == original || fired_from_deck_axis) && (los_on_vehicle_deck(L) || los_in_roof_hatch(L)))
			if (!riders)
				riders = list()
			riders += L
	if (!riders)
		return T.contents
	return riders + (T.contents - riders)

/// Returns TRUE when AM is the mount the firer is riding.
/obj/item/projectile/proc/is_firer_mount(var/atom/movable/AM)
	if (!ishuman(firer))
		return FALSE
	var/mob/living/human/H = firer
	return H.riding && H.riding_mob == AM

/// Calls bullet_act on A with the projectile, unless A is the firer or the weapon.
/obj/item/projectile/proc/do_bullet_act(var/atom/A, var/zone)
	// Nobody on another storey of a loft or crawlspace is struck (loft_storeys.dm).
	if (A && A != firer && A != firedfrom && (!ismovable(A) || loft_shot_reaches(A)))
		A.pre_bullet_act(src)
		if (isliving(A) && tactical_cover_mode_active())
			zone = tactical_cover_apply_projectile(A, src, zone)
		if (zone)
			return A.bullet_act(src, zone)
		else
			return A.bullet_act(src)
	return FALSE

/// Hook run before the projectile moves. Returns FALSE by default.
/obj/item/projectile/proc/before_move()
	return FALSE

/// Plots the projectile's trajectory from starting_loc toward its original target.
/obj/item/projectile/proc/setup_trajectory(var/turf/starting_loc)
	// plot the initial trajectory
	trajectory = new()
	// Fly from the middle of the shooter's body to the middle of the target,
	// wherever they stand between tiles.
	var/turf/target_turf = get_turf(original)
	if (firer && get_turf(firer) == starting_loc && target_turf && target_turf.z == starting_loc.z)
		trajectory.setup_points(starting_loc, target_turf, body_pixel_x(firer) + pixel_x, body_pixel_y(firer) + pixel_y, body_pixel_x(original), body_pixel_y(original), dispersion)
	else
		trajectory.setup(starting_loc, original, pixel_x, pixel_y, dispersion)

	// generate this now since all visual effects the projectile makes can use it
	effect_transform = new()
	effect_transform.Turn(-trajectory.return_angle())		//no idea why this has to be inverted, but it works

	transform = turn(transform, -(trajectory.return_angle() + 90)) //no idea why 90 needs to be added, but it works

/obj/item/projectile/update_icon()
	var/dist = permutated.len * world.icon_size
	pixel_x = (cos(angle) * dist) - ((x - starting.x) * world.icon_size)
	pixel_y = (sin(angle) * dist) - ((y - starting.y) * world.icon_size)
	if (lobbed)
		lob_update_icon()

/// Creates the muzzle flash effect, unless silenced or already done.
/obj/item/projectile/proc/muzzle_effect()
	if (silenced)
		did_muzzle_effect = TRUE
		return
	if (ispath(muzzle_type) && !did_muzzle_effect)
		var/obj/effect/projectile/M = PoolOrNew(muzzle_type, starting)
		if (istype(M))
			M.shot_storey = loft_storey
			M.activate(get_angle())
	if(!ispath(muzzle_type, /obj/effect/projectile/laser))
		for(var/i = 0, i < 5, i++)
			spawn (i * 0.3)
				var/obj/effect/projectile/bullet/muzzle/gunsmoke/S = PoolOrNew(/obj/effect/projectile/bullet/muzzle/gunsmoke, starting)
				S.shot_storey = loft_storey
				S.activate(get_angle())
	did_muzzle_effect = TRUE


/// Creates the tracer effect along the path flown so far.
/obj/item/projectile/proc/tracer_effect()
	if (ispath(tracer_type))
		var/obj/effect/projectile/P = PoolOrNew(tracer_type, starting)
		if (istype(P))
			var/px_dist = ((permutated.len - 1) * world.icon_size) + 16
			P.shot_storey = loft_storey
			P.activate(get_angle(), px_dist, starting)


/// Creates the impact effect at the last turf reached.
/obj/item/projectile/proc/impact_effect()
	if (ispath(impact_type))
		var/turf/effect_loc = null
		if(permutated.len > 0)
			effect_loc = permutated[permutated.len]
		else
			effect_loc = starting
		for(var/i = 0, i < 5, i++)
			var/obj/effect/projectile/P = PoolOrNew(impact_type, effect_loc)
			if (istype(P))
				P.shot_storey = loft_storey
				P.activate(get_angle())


//Helper proc to check if you can hit them or not.

/// Returns TRUE when a projectile can travel from firer to target without being blocked, given the pass flags.
/proc/check_trajectory(atom/target as mob|obj, atom/firer as mob|obj, var/pass_flags=PASSTABLE|PASSGLASS|PASSGRILLE, flags=null)
	if (!istype(target) || !istype(firer))
		return FALSE

//	var/obj/item/projectile/test/trace = new /obj/item/projectile/test(get_turf(firer)) //Making the test....
	var/obj/item/projectile/trace = new (get_turf(firer))
	trace.invisibility = 101

	//Set the flags and pass flags to that of the real projectile...
	if (!isnull(flags))
		trace.flags = flags
	trace.pass_flags = pass_flags

	var/output = trace.launch(target) //Test it!
	qdel(trace) //No need for it anymore
	return output //Send it back to the gun!
