var/list/seed_list
var/list/seed_list_sea
var/list/seed_list_temperate
var/list/seed_list_tundra
var/list/seed_list_taiga
var/list/seed_list_desert
var/list/seed_list_semiarid
var/list/seed_list_savanna
var/list/seed_list_jungle

/obj/structure/wild
	icon = 'icons/obj/flora/wild.dmi'
	icon_state = "tree"
	var/deadicon = "icons/obj/flora/wild.dmi"//Rad stuff what to turn into
	var/deadicon_state = "burnedtree1"//Rad stuff what to turn into
	anchored = TRUE
	var/sways = FALSE
	var/amount = 0 //how much wood to drop. 0 = none
	health = 100
	maxhealth = 100
	layer = 3.2
	flammable = TRUE
	not_movable = TRUE
	not_disassemblable = TRUE
	var/seedtimer = 1
	var/mob/living/human/stored_unit = null // carried
	var/edible = FALSE
	var/leaves = 0
	var/max_leaves = 0
	var/branches = 0
	var/max_branches = 0
	var/tmp/cutting_grass = FALSE

// Trees block only around the trunk drawn at their pixel offset, not the whole
// tile, so free movement can walk past the canopy and around the trunk. The box
// always stays inside the tree's own tile, so turf contents, bullets, opacity,
// pathing and tile-stepping NPCs still treat the tile as the tree's.
// trunk_center_x is the trunk's x in the sprite; 0 keeps whole-tile collision.
/obj/structure/wild/var/trunk_center_x = 0
// Trees never block sight or hide anyone (opacity stays FALSE).
// holds_climber is the tree_climbing.dm rule, kept apart from sight.
/obj/structure/wild/var/holds_climber = FALSE
/obj/structure/wild/var/trunk_base_y = 2
/obj/structure/wild/var/trunk_width = 10
/obj/structure/wild/var/trunk_height = 8
/obj/structure/wild/var/tmp/trunk_fitted = FALSE

/// Fits the object's collision bounds to its trunk. Returns FALSE when it has no trunk.
/obj/structure/wild/proc/fit_trunk_bounds()
	if (!trunk_center_x)
		return FALSE
	var/width = clamp(trunk_width, 1, world.icon_size)
	var/height = clamp(trunk_height, 1, world.icon_size)
	bound_x = clamp(round(pixel_x + trunk_center_x - width / 2), 0, world.icon_size - width)
	bound_y = clamp(round(pixel_y + trunk_base_y), 0, world.icon_size - height)
	bound_width = width
	bound_height = height
	trunk_fitted = TRUE
	return TRUE

// Only a human in a free-movement pulse (2px native moves) collides with the
// trunk box. Anything else stepping a whole tile (NPCs, animals, pushed or
// pulled things, vehicles) still finds the tree's tile blocked in turf/Enter,
// so it never slides part way into the tile.
/proc/trunk_collision_mover(atom/movable/mover)
	if (!ishuman(mover))
		return FALSE
	var/mob/living/human/H = mover
	return !isnull(H.human_subtile_transaction)

// turf/Enter skips a fitted tree for a free-moving body, so native movement
// asks it here, and only when the body's box actually meets the trunk.
/obj/structure/wild/Cross(atom/movable/mover)
	if (trunk_fitted)
		return CanPass(mover, mover.loc, TRUE, FALSE)
	return ..()

// Saved trees come back with their saved offset after New picked a fresh one.
/obj/structure/wild/after_load()
	..()
	fit_trunk_bounds()
	// The saved sprite may cast a different shadow from the one New picked.
	if (sun_tree_angles && sun_shadow_shape)
		sun_shadow_update()
	// The regrowth spawns died with the old world; restart one per missing branch.
	for (var/i in 1 to max_branches - branches)
		grow_branch()

/obj/structure/wild/persistence_runtime_var(key)
	if (key == "cutting_grass" || key == "seedtimer") // the seed regrow spawn dies with a load
		return TRUE
	return ..()

/obj/structure/wild/var/tmp/sun_shadow_caster_index = 0

/obj/structure/wild/New()
	..()
	//ridiculous hack to make sure we don't get artifacts on empty tiles
	//please dont get mad at me -Taislin
	if (map && map.ID == MAP_LIGHTS_OUT)
		spawn(15)
			opacity = FALSE
	// Trees cast a ground shadow away from the sun (sun_shadows.dm).
	sun_shadow_register()

/// Regrows one branch after a delay, up to the maximum.
/obj/structure/wild/proc/grow_branch()
	if (max_branches <= 0)
		return
	spawn(12000)
		if (src && branches < max_branches)
			branches = min(branches+1, max_branches)
		return

/// Starts the timer after which the plant can yield seeds again.
/obj/structure/wild/proc/seedtimer_proc()
	spawn(6000)
		seedtimer = 1
		return

/// Builds the cached list of seed types that can occur in biome.
/obj/structure/wild/proc/generate_seed_list(var/biome)
	//generate seed list for empty list, called once per first empty entry in pick_seed_by_biome()
	var/list/s_list
	var/obj/item/stack/farming/seeds/seed_check
	s_list = typesof(/obj/item/stack/farming/seeds)
	s_list -= /obj/item/stack/farming/seeds
	s_list -= /obj/item/stack/farming/seeds/herbs //Technically it's not a seed
	s_list -= poison_seed_types() // poison_crops.dm: only wild poison patches give these
	if (biome)
		for (var/S in s_list)
			seed_check = new S
			if (!(biome in seed_check.biomes))
				s_list -= S
			qdel(seed_check)
	switch (biome)
		if ("sea")				seed_list_sea = s_list
		if ("temperate")		seed_list_temperate = s_list
		if ("tundra")			seed_list_tundra = s_list
		if ("taiga")			seed_list_taiga = s_list
		if ("desert")			seed_list_desert = s_list
		if ("semiarid")			seed_list_semiarid = s_list
		if ("savanna")			seed_list_savanna = s_list
		if ("jungle")			seed_list_jungle = s_list
		else 					seed_list = s_list

/// Returns a random seed type suited to biome.
/obj/structure/wild/proc/pick_seed_by_biome(var/biome = "")
	biome = ckey(biome)
	switch (biome)
		if ("sea")
			if (!seed_list_sea)
				generate_seed_list(biome)
			return pick(seed_list_sea)
		if ("temperate")
			if (!seed_list_temperate)
				generate_seed_list(biome)
			return pick(seed_list_temperate)
		if ("tundra")
			if (!seed_list_tundra)
				generate_seed_list(biome)
			return pick(seed_list_tundra)
		if ("taiga")
			if (!seed_list_taiga)
				generate_seed_list(biome)
			return pick(seed_list_taiga)
		if ("desert")
			if (!seed_list_desert)
				generate_seed_list(biome)
			return pick(seed_list_desert)
		if ("semiarid")
			if (!seed_list_semiarid)
				generate_seed_list(biome)
			return pick(seed_list_semiarid)
		if ("savanna")
			if (!seed_list_savanna)
				generate_seed_list(biome)
			return pick(seed_list_savanna)
		if ("jungle")
			if (!seed_list_jungle)
				generate_seed_list(biome)
			return pick(seed_list_jungle)
		else
			if (!seed_list)
				generate_seed_list(biome)
			return pick(seed_list)

/// Returns a random seed type appropriate to the map and area of this plant.
/obj/structure/wild/proc/pickseed()
	var/area/caribbean/A = get_area(get_turf(src))
	if (!A)
		return
	if (map.ID != MAP_NOMADS_PANGEA && map.ID != MAP_NOMADS_CONTINENTAL && map.ID != MAP_NOMADS_NEW_WORLD && map.ID != MAP_NOMADS_MEDITERRANEAN && map.ID != MAP_NOMADS_GAIA && map.ID != MAP_NOMADS_EUROPE && map.ID != MAP_NOMADS_AMERICAS_NORTH && map.ID != MAP_NOMADS_AMERICAS_SOUTH && map.ID != MAP_NOMADS_ASIA && map.ID != MAP_NOMADS_EARTH_EUROPE && map.ID != MAP_NOMADS_EARTH_MEDITERRANEAN && map.ID != MAP_NOMADS_EARTH_AFRICA && map.ID != MAP_NOMADS_EARTH_ASIA && map.ID != MAP_NOMADS_EARTH_OCEANIA && map.ID != MAP_NOMADS_EARTH_GREENLAND && map.ID != MAP_NOMADS_EARTH_ANTARCTICA)
		return pick_seed_by_biome()
	else
		return pick_seed_by_biome(A.climate)

/obj/structure/wild/Destroy()
	if (sun_shadow_caster_index)
		var/last_idx = sun_shadow_casters.len
		if (sun_shadow_caster_index <= last_idx && sun_shadow_casters[sun_shadow_caster_index] == src)
			var/obj/structure/wild/last_caster = sun_shadow_casters[last_idx]
			sun_shadow_casters[sun_shadow_caster_index] = last_caster
			last_caster.sun_shadow_caster_index = sun_shadow_caster_index
			sun_shadow_casters.len = last_idx - 1
		else
			sun_shadow_casters -= src
		sun_shadow_caster_index = 0
	else if (sun_shadow_shape)
		sun_shadow_casters -= src
	#if CIV13_ROOT_TREE_PRESENTATION
	root_tree_invalidate(src)
	#endif
	if (isturf(loc))
		for (var/obj/o in storey_contents(get_turf(src), src))
			if (o.special_id == "seasons")
				qdel(o)
	..()

/obj/structure/wild/fire_act(temperature)
	if (prob(35 * (temperature/500)))
		visible_message("<span class = 'warning'>\The [src] is burned away.</span>")
		qdel(src)

// it's windy out
/// Switches the plant to a random swaying icon state if it sways.
/obj/structure/wild/proc/sway()
	if (!sways)
		return
	icon_state = "[initial(icon_state)]_swaying_[pick("left", "right")]"

/obj/structure/wild/CanPass(var/atom/movable/mover)
	if (istype(mover, /obj/structure/drone))
		var/obj/structure/drone/D = mover
		if (D.flying)
			return TRUE
	if (istype(mover, /obj/effect/effect/smoke))
		return TRUE
	else if (istype(mover, /obj/item/projectile))
		if (prob(75) && density)
			visible_message("<span class = 'warning'>\The [mover.name] hits \the [src]!</span>")
			return FALSE
		else
			return TRUE
	else
		return ..()

/obj/structure/wild/attackby(obj/item/W as obj, mob/user as mob)
	user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
	if (tree_chopping_tool(W))
		chop_with_tool(W, user)
		return
	else
		switch(W.damtype)
			if ("fire")
				health -= W.force * TRUE
			if ("brute")
				if (istype (W, /obj/item/projectile))
					health -= W.force * 0.2
				else
					health -= W.force * 0.20
	playsound(get_turf(src), 'sound/effects/wood_cutting.ogg', 100)
	user.do_attack_animation(src)
	try_destroy()
	..()

/// Performs one normal chopping action. Delegated felling supplies its final custody and storage check.
/obj/structure/wild/proc/chop_with_tool(obj/item/weapon/material/HT, mob/user, datum/callback/delegated_felling)
	if (!user.may_do_after || !tree_chopping_tool(HT))
		return FALSE
	var/duration = resource_power_delay(user, work_delay(user, CHOP_TREE_TIME, WORK_CHOP, HT), 4)
	user.visible_message(SPAN_DANGER("[user] begins to chop down \the [src]!"), SPAN_DANGER("You begin to chop down \the [src]!"))
	playsound(get_turf(src), 'sound/effects/wood_cutting.ogg', 100)
	var/datum/resource_work_animation/work_animation = user.prepare_resource_work_animation(HT, src, duration)
	var/completed
	try
		completed = do_after(user, duration, src, check_for_repeats = !delegated_felling)
	catch (var/exception/chopping_error)
		if (work_animation)
			work_animation.stop()
		throw chopping_error
	if (work_animation)
		work_animation.stop()
	if (!completed || QDELETED(user) || QDELETED(src) || QDELETED(HT) || !loc || health <= 0 || !Adjacent(user) || HT.loc != user || (user.l_hand != HT && user.r_hand != HT))
		return FALSE
	var/turf/fell_at = get_turf(src)
	var/was_tree = istype(src, /obj/structure/wild/tree)
	if (delegated_felling)
		if (!delegated_felling.Invoke())
			return FALSE
	else
		health = 0
		try_destroy()
	HT.apply_wear(0.25, WEAR_WORK)
	resource_work_finished(user) // weighted_stamina.dm
	if (istype(user, /mob/living/human))
		var/mob/living/human/H = user
		H.adaptStat("strength", 1)
		if (was_tree && QDELETED(src) && !delegated_felling)
			H.arcane_felled_tree(fell_at)
	return TRUE

/obj/structure/wild/on_break()
	if (stored_unit)
		release_stored()

/obj/structure/wild/bullet_act(var/obj/item/projectile/proj)
	if (proj.damage > 200 && prob(33)) // makes shrapnel unable to take down trees
		visible_message(SPAN_DANGER("\The [src] collapses!</span>"))
		qdel(src)
	else if (istype(proj, /obj/item/projectile/shell))
		visible_message(SPAN_DANGER("\The [src] is blown up!"))
		qdel(src)

///////////////////////Trees////////////////////////////

/obj/structure/wild/tree
	name = "small tree"
	icon_state = "tree"
	deadicon = "icons/obj/flora/wild.dmi"
	deadicon_state = "deadtree"
	opacity = FALSE
	holds_climber = TRUE
	density = TRUE
	sways = TRUE
	amount = 5
	layer = 5.11
	trunk_center_x = 16

/obj/structure/wild/tree/anchored

/obj/structure/wild/tree/New()
	..()
	if (!istype(src, /obj/structure/wild/tree/anchored))
		// Scatter the trunk inside the tile: 8..24px across, 0..16px up.
		pixel_x = rand(8,24) - trunk_center_x
		pixel_y = rand(0,16)
	fit_trunk_bounds()

/obj/structure/wild/tree/attackby(obj/item/W as obj, mob/user as mob)
	if (resin_tap_attackby(src, W, user)) // resin.dm
		return
	if (lacquer_tap_attackby(src, W, user)) // lacquer.dm
		return
	if (sap_tap_attackby(src, W, user)) // syrups.dm
		return
	if (pine_strip_attackby(src, W, user)) // pine_tea.dm
		return
	if (is_tool(W, TOOL_KNIFE))
		user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
		health -= 10
		user.visible_message(SPAN_DANGER("[user] tries to chop down \the [src]!"), SPAN_DANGER("You try to chop down \the [src]!"))
		playsound(get_turf(src), 'sound/effects/wood_cutting.ogg', 100)
		user.do_attack_animation(src)
		try_destroy()
	else
		..()

// Collision chopping: walking into a dense tree with a chopping tool held starts
// the same click chop (wild/attackby). The active hand wins, then the other hand;
// tools on the back, belt or in a bag do not qualify. One reservation per actor
// is taken before the chop starts, so held movement keys cannot queue more chops.
// Click chopping and work orders use the same tool gate.
/proc/tree_chopping_tool(obj/item/W)
	return is_tool(W, TOOL_HATCHET) || istype(W,/obj/item/weapon/material/boarding_axe) || istype(W,/obj/item/weapon/material/machete) || istype(W,/obj/item/weapon/material/machete1) || istype(W,/obj/item/weapon/material/twohanded/fireaxe) || istype(W,/obj/item/weapon/material/sword/kukri) || istype(W,/obj/item/weapon/material/sword/bolo) || istype(W,/obj/item/weapon/material/thrown/tomahawk) || istype(W,/obj/item/weapon/material/thrown/throwing_axe) || istype(W, /obj/item/weapon/material/shovel/trench/foldable/etool)

/proc/bump_choppable_tree(atom/A)
	return (istype(A, /obj/structure/wild/tree) || istype(A, /obj/structure/wild/jungle)) && A.density

/mob/living/human/var/tmp/obj/structure/wild/bump_chop_target = null

/mob/living/human/proc/held_chopping_tool()
	var/obj/item/W = get_active_hand()
	if (tree_chopping_tool(W) && W.loc == src)
		return W
	W = get_inactive_hand()
	return tree_chopping_tool(W) && W.loc == src ? W : null

/mob/living/human/proc/try_bump_chopping(atom/A)
	if (!bump_choppable_tree(A) || QDELETED(A) || !bump_mining_authority() || world.time <= next_click)
		return FALSE
	if (bump_chop_target || pickaxe_mining_action || !may_do_after || !pickaxe_mining_ready() || !canClick() || !A.Adjacent(src))
		return FALSE
	var/obj/item/weapon/material/HT = held_chopping_tool()
	if (!HT)
		return FALSE
	bump_chop_target = A
	next_click = world.time + 1
	halt_held_movement_toward(A)
	perform_bump_chop(A, HT)
	return TRUE

// Returns to Bump at the chop's first sleep; the reservation is held until the
// click chop finishes or fails.
/mob/living/human/proc/perform_bump_chop(obj/structure/wild/T, obj/item/weapon/material/HT)
	set waitfor = FALSE
	try
		if (!QDELETED(T) && !QDELETED(HT) && HT.loc == src && (l_hand == HT || r_hand == HT) && T.Adjacent(src))
			T.attackby(HT, src)
	catch (var/exception/chopping_error)
		if (bump_chop_target == T)
			bump_chop_target = null
		throw chopping_error
	if (bump_chop_target == T)
		bump_chop_target = null

/obj/structure/wild/tree/cactus
	name = "cactus"
	icon = 'icons/obj/flora/bigtrees.dmi'
	icon_state = "cactus"
	deadicon = 'icons/obj/flora/bigtrees.dmi'
	deadicon_state = "none"
	sways = TRUE
	amount = 0
	health = 50
	maxhealth = 50
	pixel_x = -16
	trunk_center_x = 32

// Tuning defaults: four 5-unit draws, comparable to a normal small transfer.
/obj/structure/wild/tree/cactus
	var/cactus_water_remaining = 20
	var/tmp/cactus_water_busy = FALSE

/obj/structure/wild/tree/cactus/get_saved_vars()
	. = ..()
	// Wild objects use an allowlist. Include zero as well as positive stock.
	. |= "cactus_water_remaining"

/obj/structure/wild/tree/cactus/persistence_runtime_var(key)
	return key == "cactus_water_busy" || ..()

// Cutting a cactus open needs an edged or pointed item, or any knife tool.
/// Returns TRUE when blade is sharp enough to cut the cactus open for water.
/obj/structure/wild/tree/cactus/proc/cactus_water_blade(obj/item/blade)
	if (!istype(blade) || QDELETED(blade))
		return FALSE
	return is_sharp(blade) || blade.has_edge() || is_tool(blade, TOOL_KNIFE)

/obj/structure/wild/tree/cactus/attackby(obj/item/W, mob/user)
	if (!istype(W, /obj/item/weapon/reagent_containers) || !user || user.a_intent == I_HARM)
		return ..()
	var/obj/item/weapon/reagent_containers/vessel = W
	user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
	if (cactus_water_busy || QDELETED(src) || QDELETED(vessel) || QDELETED(user) || !isturf(loc) || user.get_active_hand() != vessel || vessel.loc != user || !user.Adjacent(src) || user.stat != CONSCIOUS || user.incapacitated())
		return TRUE
	if (persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required)
		to_chat(user, SPAN_WARNING("You cannot collect cactus water while the world is saving."))
		return TRUE
	var/obj/item/blade = user.get_inactive_hand()
	if (!cactus_water_blade(blade))
		to_chat(user, SPAN_WARNING("You need something sharp in your other hand, like a knife, flint blade or hatchet, to cut the cactus open."))
		return TRUE
	if (!vessel.is_open_container() || !vessel.reagents)
		to_chat(user, SPAN_NOTICE("Open the container first."))
		return TRUE
	if (!isnum(cactus_water_remaining) || cactus_water_remaining <= 0)
		to_chat(user, SPAN_NOTICE("The cactus has no water left to collect."))
		return TRUE

	cactus_water_busy = TRUE
	var/datum/reagents/holder = vessel.reagents
	// update_total can notify the vessel when removing trace reagents. Recheck
	// ownership and the persistence gate after that callback before committing.
	holder.update_total()
	if (QDELETED(src))
		return TRUE
	if (QDELETED(user) || QDELETED(vessel) || QDELETED(holder) || vessel.reagents != holder || !vessel.is_open_container() || vessel.loc != user || user.get_active_hand() != vessel || QDELETED(blade) || blade.loc != user || user.get_inactive_hand() != blade || !isturf(loc) || !user.Adjacent(src) || user.stat != CONSCIOUS || user.incapacitated() || persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required)
		cactus_water_busy = FALSE
		return TRUE
	var/collected = min(5, cactus_water_remaining, holder.get_free_space())
	if (collected < MINIMUM_CHEMICAL_VOLUME || !chemical_reagents_list["water"])
		cactus_water_busy = FALSE
		to_chat(user, SPAN_NOTICE("The container has no room for cactus water."))
		return TRUE
	// Reserve before the holder's callbacks, then refund anything it did not
	// accept. Its capacity can change in an update_total callback.
	cactus_water_remaining -= collected
	var/list/accepted_amount = list("amount" = 0)
	holder.add_reagent("water", collected, safety = TRUE, accepted_amount = accepted_amount)
	var/accepted = max(0, min(collected, accepted_amount["amount"]))
	if (!QDELETED(src))
		cactus_water_remaining += collected - accepted
		cactus_water_busy = FALSE
	if (!QDELETED(holder))
		holder.handle_reactions()
	if (accepted > 0 && !QDELETED(user) && !QDELETED(vessel))
		to_chat(user, SPAN_NOTICE("You cut into the cactus with [blade] and collect [accepted] units of water in [vessel]."))
	return TRUE

/obj/structure/wild/tree/dead_tree
	name = "dead tree"
	icon = 'icons/obj/flora/deadtrees.dmi'
	icon_state = "tree_1"
	deadicon = 'icons/obj/flora/deadtrees.dmi'
	deadicon_state = "tree_1"
	sways = FALSE
	amount = 5
	branches = 3
	max_branches = 3
	leaves = 0
	pixel_x = -16
	trunk_center_x = 32

/obj/structure/wild/tree/dead_tree/destroyed/New()
	..()
	icon_state = "tree_[rand(1,5)]"

/obj/structure/wild/tree/dead_tree/try_destroy()
	if (health <= 0)
		visible_message("<span class='danger'>\The [src] is broken into pieces!</span>")
		var/obj/item/stack/material/wood/dropwood = new /obj/item/stack/material/wood(get_turf(src))
		dropwood.amount = rand(4,7)
		dropwood.update_strings()
		qdel(src)
		return

/obj/structure/wild/tree/dead_tree/destroyed
	name = "destroyed tree"
	icon = 'icons/obj/flora/destroyedtrees.dmi'
	icon_state = "1"
	deadicon = 'icons/obj/flora/destroyedtrees.dmi'
	deadicon_state = "1"
	opacity = FALSE
	holds_climber = FALSE
	sways = FALSE
	amount = 2
	branches = 0
	max_branches = 3
	leaves = 0

/obj/structure/wild/tree/dead_tree/destroyed/New()
	..()
	icon_state = "[rand(1,7)]"

var/global/list/env_live_trees

/// Returns the live registry of live_tree structures, or null when empty.
/proc/env_live_trees_registry()
	return env_live_trees

/obj/structure/wild/tree/live_tree
	name = "tree"
	icon = 'icons/obj/flora/bigtrees.dmi'
	icon_state = "tree_1"
	deadicon = 'icons/obj/flora/deadtrees.dmi'
	deadicon_state = "tree_1"
	sways = FALSE
	edible = TRUE
	leaves = 2
	max_leaves = 2
	branches = 3
	max_branches = 3
	pixel_x = -16
	trunk_center_x = 32
	var/current_icon = 'icons/obj/flora/deadtrees.dmi'

/obj/structure/wild/tree/live_tree/New()
	..()
	icon_state = "tree_[rand(1,5)]"
	deadicon = 'icons/obj/flora/deadtrees.dmi'
	deadicon_state = icon_state
	if (!QDELETED(src))
		LAZYSET(env_live_trees, src, TRUE)

/obj/structure/wild/tree/live_tree/Destroy()
	LAZYREMOVE(env_live_trees, src)
	return ..()

/// Parks a clean unmodified live_tree off-map for reuse by streamed ground without qdel churn.
/obj/structure/wild/tree/live_tree/proc/ground_park()
	LAZYREMOVE(env_live_trees, src)
	if (sun_shadow_caster_index)
		var/last_idx = sun_shadow_casters.len
		if (sun_shadow_caster_index <= last_idx && sun_shadow_casters[sun_shadow_caster_index] == src)
			var/obj/structure/wild/last_caster = sun_shadow_casters[last_idx]
			sun_shadow_casters[sun_shadow_caster_index] = last_caster
			last_caster.sun_shadow_caster_index = sun_shadow_caster_index
			sun_shadow_casters.len = last_idx - 1
		else
			sun_shadow_casters -= src
		sun_shadow_caster_index = 0
	if (sun_shadow_overlay)
		vis_contents -= sun_shadow_overlay
		sun_shadow_overlay = null
	#if CIV13_ROOT_TREE_PRESENTATION
	root_tree_invalidate(src)
	#endif
	lacquer_tapped_at = null
	pine_stripped_at = null
	sap_tapped_at = null
	loc = null
	ground_mark = 0

/// Re-places a parked live_tree onto turf T with identical RNG call sequence to New().
/obj/structure/wild/tree/live_tree/proc/ground_unpark(turf/T)
	icon = initial(icon)
	loc = T
	LAZYSET(env_live_trees, src, TRUE)
	sun_shadow_register()
	pixel_x = rand(8, 24) - trunk_center_x
	pixel_y = rand(0, 16)
	fit_trunk_bounds()
	icon_state = "tree_[rand(1, 5)]"
	deadicon = 'icons/obj/flora/deadtrees.dmi'
	deadicon_state = icon_state
	current_icon = initial(current_icon)
	#if CIV13_ROOT_TREE_PRESENTATION
	root_tree_invalidate(src)
	#endif

/obj/structure/wild/tree/live_tree/update_icon()
	#if CIV13_ROOT_TREE_PRESENTATION
	root_tree_invalidate(src)
	#endif
	..()
	// A sapling that matures resets its offset, then changes season.
	fit_trunk_bounds()
	if (radiation >= 15)
		icon = deadicon
		icon_state = deadicon_state
	else
		icon = current_icon
	// The new sheet (leafy, bare, dead) picks the sun shadow's shape (sun_shadows.dm).
	if (sun_tree_angles && sun_shadow_shape)
		sun_shadow_update()

/// Updates the tree's look for the current season, or shows it dead if irradiated.
/obj/structure/wild/tree/live_tree/proc/change_season()
	if (radiation >= 15)
		icon = deadicon
		icon_state = deadicon_state
		return
	else
		if (season == SEASON_WINTER)
			current_icon = 'icons/obj/flora/bigtrees_winter.dmi'
		else if (season in list("SUMMER","Wet Season"))
			current_icon = 'icons/obj/flora/bigtrees.dmi'
		else if (season in list("FALL","SPRING","Dry Season"))
			if (prob(50))
				current_icon = 'icons/obj/flora/deadtrees.dmi'
			else
				current_icon = 'icons/obj/flora/bigtrees.dmi'
		update_icon()

/obj/structure/wild/tree/live_tree/try_destroy()
	if (health <= 0)
		finish_felling()

/obj/structure/wild/tree/live_tree/proc/log_yield()
	return 7

/// Retires a felled tree and returns exactly the ordinary log yield.
/obj/structure/wild/tree/live_tree/proc/finish_felling(atom/log_destination, obj/item/stack/material/wood/log_pile)
	visible_message("<span class='danger'>\The [src] is broken into pieces!</span>")
	var/turf/site = get_turf(src)
	if (log_pile)
		log_pile.amount += log_yield()
	else if (log_destination)
		log_pile = new /obj/item/stack/material/wood(log_destination, log_yield(), FALSE)
	else
		log_pile = new /obj/item/stack/material/wood(site)
		log_pile.amount = log_yield()
	log_pile.update_icon()
	log_pile.update_strings()
	if (leaves > 0)
		var/obj/item/stack/material/leaf/dropleaves = new /obj/item/stack/material/leaf(site)
		dropleaves.amount = 3
		dropleaves.update_strings()
	qdel(src)
	return log_pile

/obj/structure/wild/tree/live_tree/snow
	name = "tree"
	icon = 'icons/obj/flora/bigtrees_winter.dmi'
	icon_state = "tree_1"
	deadicon = 'icons/obj/flora/deadtrees_winter.dmi'
	deadicon_state = "tree_1"
	sways = FALSE
	amount = 5
	edible = FALSE
	leaves = 0
	max_leaves = 0
	branches = 3
	max_branches = 3
	current_icon = 'icons/obj/flora/bigtrees_winter.dmi'

/obj/structure/wild/tree/live_tree/snow/update_icon()
	..()
	icon_state = "tree_[rand(1,6)]"
	deadicon = 'icons/obj/flora/bigtrees_winter.dmi'

/obj/structure/wild/tree/live_tree/pine
	name = "pinetree"
	icon = 'icons/obj/flora/pinetrees.dmi'
	icon_state = "new_pine_1"
	deadicon = 'icons/obj/flora/pinetrees.dmi'
	deadicon_state = "new_pine_dead"
	sways = FALSE
	amount = 5
	edible = TRUE
	leaves = 2
	max_leaves = 2
	branches = 3
	max_branches = 3
	current_icon = 'icons/obj/flora/pinetrees.dmi'

/obj/structure/wild/tree/live_tree/pine/New()
	..()
	icon_state = "new_pine_[rand(1,3)]"

/obj/structure/wild/tree/live_tree/pine/update_icon()
	..()
	if (radiation >= 15)
		icon = deadicon
		return
	else
		icon = current_icon

/obj/structure/wild/tree/live_tree/pine/change_season()
	..()
	if (radiation >= 15)
		icon = deadicon
		return
	else
		if (season == SEASON_WINTER)
			current_icon = 'icons/obj/flora/pinetrees_snow.dmi'
		else if (season in list("SUMMER","Wet Season"))
			current_icon = 'icons/obj/flora/pinetrees.dmi'
		else if (season in list("FALL","SPRING","Dry Season"))
			current_icon = 'icons/obj/flora/pinetrees.dmi'
		update_icon()


/obj/structure/wild/tree/live_tree/pine/snow
	name = "pinetree"
	icon = 'icons/obj/flora/pinetrees_snow.dmi'
	icon_state = "new_pine_1"
	sways = FALSE
	amount = 5
	edible = FALSE
	leaves = 0
	max_leaves = 0
	branches = 3
	max_branches = 3
	current_icon = 'icons/obj/flora/pinetrees_snow.dmi'

/obj/structure/wild/tree/fire_act(temperature)
	if (prob(15 * (temperature/500)))
		visible_message("<span class = 'warning'>\The [src] collapses.</span>")
		qdel(src)

///////////////////////Palm Tree////////////////////////////

/obj/structure/wild/palm
	name = "palm tree"
	icon = 'icons/obj/flora/palm.dmi'
	icon_state = "palm1"
	deadicon = 'icons/obj/flora/palm.dmi'
	deadicon_state = "dead_palm1"
	opacity = FALSE
	holds_climber = TRUE
	sways = FALSE
	amount = 4
	var/cooldown_sap = FALSE
	layer = 5.11
	edible = FALSE
	leaves = 0
	max_leaves = 0
	// Palm frond stems: on a beach palms are the only source of branches.
	branches = 2
	max_branches = 2

/obj/structure/wild/palm/attackby(obj/item/W as obj, mob/user as mob)
	if(is_tool(W, TOOL_KNIFE) && user.a_intent == I_HELP)
		user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
		if (!istype(user.l_hand, /obj/item/weapon/reagent_containers/food/drinks/drinkingglass/tribalpot) && !istype(user.r_hand, /obj/item/weapon/reagent_containers/food/drinks/drinkingglass/tribalpot))
			to_chat(user, SPAN_WARNING("You need to have a pot in one of your hands in order to extract palm sap."))
			return
		else
			if (cooldown_sap)
				to_chat(user, SPAN_WARNING("Sap was extracted from this palm recently, you need to wait before collecting it again."))
				return
			if (persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required)
				return
			var/datum/save_identity = persistence_admission_identity
			var/pot_in_left_hand = istype(user.l_hand, /obj/item/weapon/reagent_containers/food/drinks/drinkingglass/tribalpot)
			var/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/tribalpot/pot = pot_in_left_hand ? user.l_hand : user.r_hand
			to_chat(user, SPAN_NOTICE("You start extracting the palm sap..."))
			if (do_after(user, 50, src))
				finish_sap_extraction(user, W, pot, pot_in_left_hand, save_identity)
	else
		..()

/// Finishes tapping sap from the palm into pot with knife for user. Returns TRUE on success.
/obj/structure/wild/palm/proc/finish_sap_extraction(mob/user, obj/item/knife, obj/item/weapon/reagent_containers/food/drinks/drinkingglass/tribalpot/pot, pot_in_left_hand, datum/save_identity)
	if (QDELETED(src) || QDELETED(user) || QDELETED(knife) || QDELETED(pot) || cooldown_sap || !isturf(loc) || !user.Adjacent(src) || user.stat != CONSCIOUS || user.incapacitated())
		return FALSE
	if (persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required || save_identity != persistence_admission_identity)
		return FALSE
	if (knife.loc != user || (user.l_hand != knife && user.r_hand != knife) || pot.loc != user || (pot_in_left_hand ? user.l_hand != pot : user.r_hand != pot))
		return FALSE
	// Claim the tree before consuming the pot so simultaneous waits cannot both succeed.
	cooldown_sap = TRUE
	qdel(pot)
	new /obj/item/weapon/reagent_containers/food/drinks/drinkingglass/tribalpot/palmsap(user.loc)
	to_chat(user, SPAN_NOTICE("You finish extracting the palm sap."))
	spawn(3000)
		cooldown_sap = FALSE
	return TRUE

/obj/structure/wild/palm/fire_act(temperature)
	if (prob(45 * (temperature/500)))
		visible_message("<span class = 'warning'>\The [src] collapses.</span>")
		qdel(src)

/obj/structure/wild/tree/try_destroy()
	if (health <= 0)
		visible_message("<span class='danger'>\The [src] is broken into pieces!</span>")
		var/obj/item/stack/material/wood/dropwood = new /obj/item/stack/material/wood(get_turf(src))
		dropwood.amount = 4
		dropwood.update_strings()
		qdel(src)
		return

/obj/structure/wild/palm/try_destroy()
	if (health <= 0)
		visible_message("<span class='danger'>\The [src] is broken into pieces!</span>")
		var/obj/item/stack/material/wood/dropwood = new /obj/item/stack/material/wood(get_turf(src))
		dropwood.amount = 3
		dropwood.update_strings()
		var/obj/item/stack/material/leaf/palm/dropleaves = new /obj/item/stack/material/leaf/palm(get_turf(src))
		dropleaves.amount = 3
		dropleaves.update_strings()
		qdel(src)
		return

/obj/structure/wild/palm/New()
	..()
	icon_state = pick("palm1","palm2")
	deadicon = 'icons/obj/flora/palm.dmi'
	deadicon_state = "dead_[icon_state]"

///////////////////////Bushes////////////////////////////

/obj/structure/wild/bush
	name = "bush"
	icon_state = "small_bush"
	deadicon = 'icons/obj/flora/wild.dmi'
	deadicon_state = "burnedbush1"
	opacity = FALSE
	density = FALSE
	health = 40
	maxhealth = 40

/obj/structure/wild/bush/fire_act(temperature)
	if (prob(55 * (temperature/500)))
		visible_message("<span class = 'warning'>\The [src] is burned away.</span>")
		if (prob(18))
			new/obj/structure/wild/burnedbush(src.loc)
		qdel(src)

/obj/structure/wild/bush/big
	name = "large bush"
	icon_state = "big_bush"
	deadicon = 'icons/obj/flora/wild.dmi'
	deadicon_state = "burnedbush2"

/obj/structure/wild/burnedbush
	name = "dead twigs"
	icon_state = "burnedbush1"
	deadicon = 'icons/obj/flora/wild.dmi'
	deadicon_state = "burnedbush1"
	opacity = FALSE
	density = FALSE
	flammable = FALSE
	health = 20
	maxhealth = 20

/obj/structure/wild/junglebush
	name = "small vegetation"
	icon = 'icons/obj/flora/jungleflora.dmi'
	icon_state = "1"
	deadicon = 'icons/obj/flora/dead_jungleflora.dmi'
	deadicon_state = "1"
	opacity = FALSE
	density = FALSE
	health = 60
	maxhealth = 60
	edible = TRUE
	leaves = 2
	max_leaves = 2
	var/healthamount = 1

/obj/structure/wild/junglebush/fire_act(temperature)
	if (prob(55 * (temperature/500)))
		visible_message("<span class = 'warning'>\The [src] is burned away.</span>")
		qdel(src)

/obj/structure/wild/smallbush
	name = "small bush"
	icon = 'icons/obj/flora/ausflora.dmi'
	icon_state = "smallbush1"
	deadicon = 'icons/obj/flora/wild.dmi'
	deadicon_state = "burnedbush1"
	opacity = FALSE
	density = FALSE
	health = 20
	maxhealth = 20

/obj/structure/wild/smallbush/attackby(obj/item/W as obj, mob/user as mob)
	user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
	if(is_tool(W, TOOL_KNIFE) && user.a_intent == I_HELP)
		user.do_attack_animation(src)
		if (seedtimer == 1)
			to_chat(user, SPAN_NOTICE("You harvest some seeds."))
			var/obj/item/stack/farming/seeds/NS = pickseed()
			if (NS)
				crop_land_landrace(new NS(get_turf(user))) // this land's own strain (crop_genetics.dm)
			seedtimer = 0
			seedtimer_proc()
		else
			to_chat(user, SPAN_WARNING("There are no seeds to collect here."))
	else
		..()

/obj/structure/wild/smallbush/fire_act(temperature)
	if (prob(65 * (temperature/500)))
		visible_message("<span class = 'warning'>\The [src] is burned away.</span>")
		qdel(src)

/obj/structure/wild/smallbush/New()
	..()
	icon_state = "smallbush[rand(1,42)]"

/obj/structure/wild/smallbush/winter
	name = "small bush"
	icon = 'icons/obj/flora/snowflora.dmi'
	icon_state = "snowgrass1"
	opacity = FALSE
	density = FALSE
	health = 20
	maxhealth = 20

/obj/structure/wild/smallbush/winter/fire_act(temperature)
	if (prob(15 * (temperature/500)))
		visible_message("<span class = 'warning'>\The [src] is burned away.</span>")
		qdel(src)

/obj/structure/wild/smallbush/winter/New()
	..()
	if (prob(65))
		icon_state = "snowgrass[rand(1,9)]"
	else
		icon_state = "snowbush[rand(1,6)]"

/obj/structure/wild/burnedtree
	name = "burned tree"
	icon_state = "burnedtree1"
	deadicon = 'icons/obj/flora/wild.dmi'
	deadicon_state = "burnedtree1"
	opacity = FALSE
	density = FALSE
	flammable = FALSE
	health = 20
	maxhealth = 20

/obj/structure/wild/burnedtree/New()
	..()
	icon_state = "burnedtree[rand(1,5)]"
	deadicon = 'icons/obj/flora/wild.dmi'
	deadicon_state = "burnedtree[rand(1,5)]"

/obj/structure/wild/tree_stump
	name = "tree stump"
	desc = "What is left of a felled tree. Dig it out with a shovel to get some wood from its roots."
	icon_state = "tree_stump"
	deadicon = 'icons/obj/flora/wild.dmi'
	deadicon_state = "tree_stump"
	opacity = FALSE
	density = FALSE
	flammable = FALSE
	health = 50
	maxhealth = 50
	var/stump_wood = 2 // logs from the roots; a felled live tree gives 7

// Clearing a stump, by digging it out with any shovel (bone and wooden ones
// included) or chopping it, gives a couple of logs from the roots.
/// Drops the wood left in the stump and returns it, or null if none.
/obj/structure/wild/tree_stump/proc/drop_stump_wood()
	var/turf/T = get_turf(src)
	if (!T || stump_wood <= 0)
		return null
	var/obj/item/stack/material/wood/dropwood = new /obj/item/stack/material/wood(T)
	dropwood.amount = stump_wood
	dropwood.update_strings()
	stump_wood = 0
	return dropwood

/obj/structure/wild/tree_stump/try_destroy()
	if (health <= 0)
		drop_stump_wood()
	return ..()

/obj/structure/wild/tree_stump/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_SHOVEL))
		user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
		user.visible_message(SPAN_NOTICE("[user] starts digging out \the [src]."), SPAN_NOTICE("You start digging out \the [src]."))
		if (do_after(user, work_delay(user, 50, WORK_DIG, W), src))
			if (QDELETED(src))
				return TRUE
			user.visible_message(SPAN_NOTICE("[user] digs out \the [src] and pulls up some wood from its roots."), SPAN_NOTICE("You dig out \the [src] and pull up some wood from its roots."))
			drop_stump_wood()
			qdel(src)
		return TRUE
	return ..()

/obj/structure/wild/tallgrass
	name = "tall grass"
	desc = "Tall grass. A sharp tool can cut its fibres for crude twine."
	icon = 'icons/obj/flora/wild.dmi'
	icon_state = "tall_grass_1"
	deadicon = 'icons/obj/flora/wild.dmi'
	deadicon_state = "dead_tall_grass_1"
	opacity = FALSE
	density = FALSE
	layer = 5.1
	health = 20
	maxhealth = 20

/obj/structure/wild/flowers
	name = "flowers"
	icon = 'icons/obj/flora/ausflora.dmi'
	icon_state = "flower1"
	deadicon = 'icons/obj/flora/ausflora.dmi'
	deadicon_state = "flower1"
	opacity = FALSE
	density = FALSE
	layer = 5.1
	health = 5
	maxhealth = 5
	// Source-defined scenery variants keep one original image; no placement opt-in.
	var/fixed_flower_appearance = FALSE
	New()
		..()
		if (fixed_flower_appearance)
			restore_fixed_flower_appearance()
		else
			icon_state = "flower[rand(1,14)]"
			// The original sheet has no flower3; reuse existing art without another roll.
			if (icon_state == "flower3")
				icon_state = "flower2"

/// Restores the flower's original icon when it has a fixed appearance.
/obj/structure/wild/flowers/proc/restore_fixed_flower_appearance()
	if (!fixed_flower_appearance)
		return
	icon = initial(icon)
	icon_state = initial(icon_state)

/obj/structure/wild/flowers/rad_act(amount)
	. = ..()
	// Preserve inherited radiation, damage and name changes. Only its generic
	// fallback image is replaced; this live artwork does not indicate health.
	if (fixed_flower_appearance && amount > 0 && icon == deadicon && icon_state == deadicon_state)
		restore_fixed_flower_appearance()

/obj/structure/wild/flowers/after_load()
	. = ..()
	// Wild saves retain icon_state, but not a changed icon resource.
	restore_fixed_flower_appearance()

/obj/structure/wild/flowers/yarrow_scenery
	name = "yarrow"
	desc = "A flowering yarrow plant."
	icon = 'icons/farming/humanity_wild_herbs.dmi'
	icon_state = "yarrow"
	fixed_flower_appearance = TRUE

/obj/structure/wild/flowers/milk_thistle_scenery
	name = "milk thistle"
	desc = "An upright plant with purple flower heads."
	icon = 'icons/farming/humanity_wild_herbs.dmi'
	icon_state = "milk_thistle"
	fixed_flower_appearance = TRUE

/obj/structure/wild/flowers/elderflower_scenery
	name = "elderflower"
	desc = "Clusters of pale flowers over broad leaves."
	icon = 'icons/farming/humanity_wild_herbs.dmi'
	icon_state = "elderflower"
	fixed_flower_appearance = TRUE

/obj/structure/wild/flowers/comfrey_scenery
	name = "comfrey"
	desc = "Purple flowers over a broad-leaved plant."
	icon = 'icons/farming/humanity_wild_herbs.dmi'
	icon_state = "comfrey"
	fixed_flower_appearance = TRUE

/obj/structure/wild/tallgrass/fire_act(temperature)
	if (prob(55 * (temperature/500)))
		visible_message("<span class = 'warning'>\The [src] is burned away.</span>")
		qdel(src)

/obj/structure/wild/tallgrass2
	name = "tall grass"
	desc = "Tall grass. A sharp tool can cut its fibres for crude twine."
	icon = 'icons/obj/flora/wild.dmi'
	icon_state = "tall_grass_6"
	deadicon = 'icons/obj/flora/wild.dmi'
	deadicon_state = "tall_grass_6"
	opacity = FALSE
	density = FALSE

/// Returns TRUE when tool can be used to cut grass.
/obj/structure/wild/proc/grass_cutting_tool(obj/item/tool)
	return !QDELETED(tool) && tool.sharp && !istype(tool, /obj/item/weapon/reagent_containers) && !istype(tool, /obj/item/weapon/macuahuitl)

/// Returns TRUE when user is a connected player or agent-controlled character.
/obj/structure/wild/proc/grass_cutting_actor_connected(mob/user)
	// An agent-controlled character has no client but is driven like a player.
	return user && (user.client || agent_character_for(user))

/// Returns TRUE when this grass is still at site and can be cut by user with tool.
/obj/structure/wild/proc/grass_cutting_valid(mob/user, obj/item/tool, turf/site)
	return !QDELETED(src) && (istype(src, /obj/structure/wild/tallgrass) || istype(src, /obj/structure/wild/tallgrass2)) && isturf(loc) && loc == site && !QDELETED(user) && grass_cutting_actor_connected(user) && user.stat == CONSCIOUS && !user.incapacitated() && isturf(user.loc) && grass_cutting_tool(tool) && tool.loc == user && user.get_active_hand() == tool && within_reach(user, src)

/// Waits for user to finish cutting the grass. Returns the result of the delay.
/obj/structure/wild/proc/grass_cutting_wait(mob/user)
	return do_after(user, 30, src)

/// Lets user cut grass with tool to gather cuttings. Returns TRUE when the attempt was handled.
/obj/structure/wild/proc/gather_grass_cuttings(mob/user, obj/item/tool)
	// Refuse before announcing a start, claiming the plant or changing cooldown.
	if (!user || !user.may_do_after)
		return FALSE
	var/turf/site = loc
	var/turf/actor_site = get_turf(user)
	if (cutting_grass || !grass_cutting_valid(user, tool, site))
		return FALSE
	cutting_grass = TRUE
	user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
	user.visible_message(SPAN_NOTICE("[user] starts cutting fibres from [src]."))
	var/completed = grass_cutting_wait(user)
	if (QDELETED(src))
		return FALSE
	if (!completed || !grass_cutting_valid(user, tool, site) || user.loc != actor_site)
		cutting_grass = FALSE
		return FALSE
	// Keep the claim until deletion; no wait occurs while constructing the yield.
	new /obj/item/stack/grass_cuttings(get_turf(user), 2)
	user.visible_message(SPAN_NOTICE("[user] cuts grass fibres for twisting into twine."))
	qdel(src)
	return TRUE

/obj/structure/wild/tallgrass/attackby(obj/item/tool, mob/user)
	if (grass_cutting_tool(tool))
		return gather_grass_cuttings(user, tool)
	return ..()

/obj/structure/wild/tallgrass2/attackby(obj/item/tool, mob/user)
	if (grass_cutting_tool(tool))
		return gather_grass_cuttings(user, tool)
	return ..()

/obj/structure/wild/tallgrass2/fire_act(temperature)
	if (prob(55 * (temperature/500)))
		visible_message("<span class = 'warning'>\The [src] is burned away.</span>")
		qdel(src)

/obj/structure/wild/tallgrass/New()
	..()
	icon_state = "tall_grass_[rand(1,5)]"
	deadicon = 'icons/obj/flora/wild.dmi'
	deadicon_state = "dead_tall_grass_[rand(1,5)]"

/obj/structure/wild/tallgrass2/New()
	..()
	icon_state = "tall_grass_[rand(6,9)]"
	deadicon = 'icons/obj/flora/wild.dmi'
	deadicon_state = "tall_grass_[rand(6,9)]"

/obj/structure/wild/burnedbush/New()
	..()
	icon_state = "burnedbush[rand(1,8)]"
	deadicon_state = "burnedbush[rand(1,8)]"

/obj/structure/wild/junglebush/New()
	..()
	icon_state = "[rand(1,30)]"
	deadicon = 'icons/obj/flora/dead_jungleflora.dmi'
	deadicon_state = "[rand(1,30)]"

/obj/structure/wild/junglebush/attackby(obj/item/W as obj, mob/user as mob)
	var/mob/living/human/H = user
	user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
	if(is_tool(W, TOOL_KNIFE))
		user.do_attack_animation(src)
		if (healthamount == 1)
			if (prob(25) && radiation < 15)
				to_chat(user, SPAN_NOTICE("You harvest some medicinal leaves."))
				new /obj/item/stack/medical/advanced/herbs(get_turf(user))
				healthamount = 0
			else
				to_chat(user, SPAN_WARNING("You couldn't find any good leaves in this plant."))
				healthamount = 0
			regrow()
		else
			to_chat(user, SPAN_WARNING("There are no leaves to harvest here."))
			return
	if (user.a_intent == I_GRAB && ishuman(user) && edible && leaves >= 1)
		to_chat(H, SPAN_NOTICE("You start foraging for fern leaves..."))
		if (do_after(user, 80, src))
			if (src && leaves >= 1)
				to_chat(H, SPAN_NOTICE("You collect some fern leaves."))
				new /obj/item/stack/material/leaf/fern(get_turf(src))
				new /obj/item/stack/material/leaf/fern(get_turf(src))
				leaves--
			else
				to_chat(user, SPAN_WARNING("You couldn't find any good leaves in this plant."))
		else if (H.gorillaman)
			to_chat(H, SPAN_NOTICE("You start foraging for some edible fern leaves..."))
			if (do_after(user, 80, src))
				if (src && leaves >= 1)
					to_chat(H, SPAN_NOTICE("You collect some edible fern leaves."))
					new /obj/item/stack/material/leaf/fern(get_turf(src))
					new /obj/item/stack/material/leaf/fern(get_turf(src))
					leaves--
				else
					to_chat(user, SPAN_NOTICE("You couldn't find any good leaves in this plant."))
		else
			to_chat(user, SPAN_NOTICE("You stop foraging."))
	else
		..()

/obj/structure/wild/jungle
	name = "jungle tree"
	icon = 'icons/obj/flora/jungletreesmaller.dmi'
	icon_state = "tree1"
	deadicon = 'icons/obj/flora/deadtrees.dmi'
	deadicon_state = "tree_1"
	opacity = FALSE
	holds_climber = TRUE
	density = TRUE
	sways = FALSE
	trunk_center_x = 32
	trunk_width = 14
	trunk_base_y = 4
	amount = 9
	health = 200
	maxhealth = 200
	layer = 5.11
	edible = TRUE
	leaves = 3
	max_leaves = 3
	branches = 3
	max_branches = 3
	pixel_x = -16

/obj/structure/wild/jungle/New()
	..()
	pixel_x = rand(8,24) - trunk_center_x
	pixel_y = rand(0,16)
	fit_trunk_bounds()

/obj/structure/wild/jungle/fire_act(temperature)
	if (prob(25 * (temperature/500)))
		visible_message("<span class = 'warning'>\The [src] collapses.</span>")
		qdel(src)

//these are under the jungle subtype so they dont change sprites during the winter.
/obj/structure/wild/jungle/acacia
	name = "acacia tree"
	icon = 'icons/obj/flora/bigtrees.dmi'
	icon_state = "african_acacia"
	deadicon = 'icons/obj/flora/deadtrees.dmi'
	deadicon_state = "african_acacia_dead"
	edible = TRUE
	leaves = 1
	max_leaves = 1
	branches = 2
	max_branches = 2

/obj/structure/wild/jungle/acacia/dead
	name = "dead acacia tree"
	icon = 'icons/obj/flora/deadtrees.dmi'
	icon_state = "african_acacia_dead"
	deadicon_state = "african_acacia_dead"
	edible = FALSE
	leaves = 0
	max_leaves = 0
	branches = 2
	max_branches = 2

/obj/structure/wild/jungle/acacia/New()
	..()
	icon_state = "african_acacia"
	deadicon_state = "african_acacia_dead"

/obj/structure/wild/jungle/acacia/dead/New()
	..()
	icon_state = "african_acacia_dead"
	deadicon_state = "african_acacia_dead"

/obj/structure/wild/jungle/New()
	..()
	icon_state = "tree[rand(1,7)]"
	deadicon = 'icons/obj/flora/deadtrees.dmi'
	deadicon_state = "tree_[rand(1,5)]"

/obj/structure/wild/jungle/medpine
	name = "mediterranean pine tree"
	icon = 'icons/obj/flora/bigtrees.dmi'
	icon_state = "med_pine"
	deadicon = 'icons/obj/flora/deadtrees.dmi'
	deadicon_state = "med_pine_dead"
	edible = FALSE
	leaves = 0
	max_leaves = 0
	branches = 2
	max_branches = 2

/obj/structure/wild/jungle/yucca
	name = "Joshua tree"
	icon = 'icons/obj/flora/bigtrees.dmi'
	desc = "A desert tree, also known as Yucca."
	icon_state = "joshua_2"
	deadicon = 'icons/obj/flora/deadtrees.dmi'
	deadicon_state = "joshua_2"
	edible = FALSE
	leaves = 0
	max_leaves = 0
	branches = 0
	max_branches = 0

/obj/structure/wild/jungle/yucca/New()
	..()
	icon_state = pick("joshua_1","joshua_2","joshua_3","joshua_4")
	deadicon_state = icon_state

/obj/structure/wild/jungle/medpine/dead
	name = "dead mediterranean pine tree"
	icon = 'icons/obj/flora/deadtrees.dmi'
	icon_state = "med_pine_dead"
	deadicon = 'icons/obj/flora/deadtrees.dmi'
	deadicon_state = "med_pine_dead"
	edible = FALSE
	leaves = 0
	max_leaves = 0
	branches = 2
	max_branches = 2

/obj/structure/wild/jungle/medpine/New()
	..()
	icon_state = "med_pine"
	deadicon_state = "med_pine_dead"

/obj/structure/wild/jungle/medpine/dead/New()
	..()
	icon_state = "med_pine_dead"
	deadicon_state = "med_pine_dead"

/obj/structure/wild/jungle/cherry
	name = "cherry blossom tree"
	icon = 'icons/obj/flora/bigtrees.dmi'
	icon_state = "cherry_blossom_1"
	deadicon = 'icons/obj/flora/deadtrees.dmi'
	deadicon_state = "tree_1"
	edible = FALSE
	leaves = 0
	max_leaves = 0
	branches = 2
	max_branches = 2

/obj/structure/wild/jungle/cherry/dead
	name = "dead cherry blossom tree"
	icon = 'icons/obj/flora/deadtrees.dmi'
	icon_state = "tree_1"
	deadicon = 'icons/obj/flora/deadtrees.dmi'
	deadicon_state = "tree_1"
	edible = FALSE
	leaves = 0
	max_leaves = 0
	branches = 2
	max_branches = 2

/obj/structure/wild/jungle/cherry/New()
	..()
	icon_state = "cherry_blossom_[rand(1,4)]"
	deadicon_state = "tree_[rand(1,5)]"

/obj/structure/wild/jungle/cherry/dead/New()
	..()
	icon_state = "cherry_blossom_[rand(1,4)]"
	deadicon_state = "tree_[rand(1,5)]"

/obj/structure/wild/jungle/try_destroy()
	if (health <= 0)
		if (stored_unit)
			release_stored()
		visible_message("<span class='danger'>\The [src] is broken into pieces!</span>")
		var/obj/item/stack/material/wood/dropwood = new /obj/item/stack/material/wood(get_turf(src))
		dropwood.amount = 7
		dropwood.update_strings()
		if (leaves>0)
			var/obj/item/stack/material/leaf/dropleaves = new /obj/item/stack/material/leaf(get_turf(src))
			dropleaves.amount = 2
			dropleaves.update_strings()
		if (leaves>=3) //give extra leaves
			var/obj/item/stack/material/leaf/dropleaves = new /obj/item/stack/material/leaf(get_turf(src))
			dropleaves.amount = 4
			dropleaves.update_strings()
		qdel(src)

/obj/structure/wild/jungle/attackby(obj/item/W as obj, mob/user as mob)
	if (rubber_tap_attackby(src, W, user)) // rubber_tapping.dm
		return
	if (resin_tap_attackby(src, W, user)) // resin.dm
		return
	if (is_tool(W, TOOL_KNIFE))
		user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
		health -= 10
		user.visible_message(SPAN_DANGER("[user] tries to chop down \the [src]!"), SPAN_DANGER("You try to chop down \the [src]!"))
		playsound(get_turf(src), 'sound/effects/wood_cutting.ogg', 100)
		user.do_attack_animation(src)
		try_destroy()
	else
		..()

/obj/structure/wild/largejungle
	name = "large jungle bush"
	icon = 'icons/obj/flora/largejungleflora.dmi'
	icon_state = "bush1"
	deadicon = "none"
	deadicon_state = "none"
	opacity = FALSE
	density = FALSE
	edible = TRUE
	leaves = 4
	max_leaves = 4

/obj/structure/wild/largejungle/attackby(obj/item/W as obj, mob/user as mob)
	var/mob/living/human/H = user
	if (user.a_intent == I_GRAB && ishuman(user) && edible && leaves >= 1)
		to_chat(H, SPAN_NOTICE("You start foraging for fern leaves..."))
		if (do_after(user, 80, src))
			if (src && leaves >= 1)
				to_chat(H, SPAN_NOTICE("You collect some fern leaves."))
				new /obj/item/stack/material/leaf/fern(get_turf(src))
				new /obj/item/stack/material/leaf/fern(get_turf(src))
				leaves--
			else
				to_chat(user, SPAN_WARNING("You couldn't find any good leaves in this plant."))
		else if (H.gorillaman)
			to_chat(H, SPAN_NOTICE("You start foraging for some edible fern leaves..."))
			if (do_after(user, 80, src))
				if (src && leaves >= 1)
					to_chat(H, SPAN_NOTICE("You collect some edible fern leaves."))
					new /obj/item/stack/material/leaf/fern(get_turf(src))
					new /obj/item/stack/material/leaf/fern(get_turf(src))
					leaves--
				else
					to_chat(user, SPAN_WARNING("You couldn't find any good leaves in this plant."))
		else
			to_chat(user, SPAN_NOTICE("You stop foraging."))
	else
		..()

/obj/structure/wild/largejungle/New()
	..()
	if (prob(75))
		icon_state = "bush[rand(1,3)]"
	else
		icon_state = "rocks[rand(1,3)]"

/obj/structure/wild/junglebush/cinchona
	name = "cinchona"
	desc = "you can extract quinine from it."
	icon = 'icons/obj/flora/plants.dmi'
	icon_state = "cinchona1"
	opacity = FALSE
	density = FALSE
	healthamount = 1

/obj/structure/wild/junglebush/cinchona/New()
	..()
	icon_state = "cinchona1"

/obj/structure/wild/junglebush/cinchona/attackby(obj/item/W as obj, mob/user as mob)
	user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
	if(is_tool(W, TOOL_KNIFE))
		user.do_attack_animation(src)
		if (healthamount == 1)
			to_chat(user, SPAN_NOTICE("You harvest some of the cinchona."))
			new /obj/item/weapon/reagent_containers/food/snacks/grown/cinchona(get_turf(user))
			healthamount = 0
			regrow()
			update_icon()
			return
		else
			to_chat(user, SPAN_WARNING("There are no good parts to harvest. Wait for it to regrow."))
			return
	..()

/// Regrows the jungle bush after a delay.
/obj/structure/wild/junglebush/proc/regrow()
	spawn(3000)
		healthamount = 1
		update_icon()
		return

/obj/structure/wild/junglebush/cinchona/update_icon()
	..()
	icon_state = "cinchona[healthamount]"

/obj/structure/wild/attack_hand(mob/user as mob)
	if (silk_pick_attack_hand(src, user)) // silk.dm
		return
	if (user.a_intent == I_GRAB && ishuman(user) && edible && leaves >= 1)
		var/mob/living/human/H = user
		if (H.gorillaman)
			to_chat(H, SPAN_NOTICE("You start foraging for some edible leaves..."))
			if (do_after(user, 80, src))
				if (src && leaves >= 1)
					to_chat(H, SPAN_NOTICE("You collect some edible leaves."))
					var/obj/item/stack/material/leaf/dropleaves = new /obj/item/stack/material/leaf(get_turf(src))
					dropleaves.amount = 2
					dropleaves.update_strings()
					leaves--
					if (leaves <= 0 && istype(src,/obj/structure/wild/tree/live_tree))
						icon = 'icons/obj/flora/deadtrees.dmi'
					return
				else
					to_chat(user, SPAN_WARNING("There are no leaves to harvest here."))
			else
				to_chat(user, SPAN_NOTICE("You stop foraging."))
	else if (user.a_intent == I_HARM && branches >= 1)
		to_chat(user, SPAN_NOTICE("You start breaking a branch from \the [src]..."))
		if (do_after(user, 80, src))
			if (src && branches >= 1)
				to_chat(user, SPAN_NOTICE("You break off a branch from \the [src]."))
				tutorial_event_for(user, "branch")
				var/obj/structure/branch/B
				if (icon == 'icons/obj/flora/deadtrees.dmi' || icon == 'icons/obj/flora/deadtrees_winter.dmi' || findtext(icon_state, "dead"))
					B = new /obj/structure/branch/cleared(get_turf(src))
				else
					B = new /obj/structure/branch(get_turf(src))
				// Bare seasonal art also belongs to living broadleaf trees.
				B.cutting_viable = (type == /obj/structure/wild/tree/live_tree || type == /obj/structure/wild/tree/live_tree/snow) && health > 0 && radiation < 15
				branches--
				grow_branch()
				return
			else
				to_chat(user, SPAN_WARNING("There are no useful branches in this tree."))
				return
		return
	else if (user.a_intent == I_HARM && max_branches > 0)
		// Said plainly: without this the click fell through to a punch.
		to_chat(user, SPAN_WARNING("\The [src] has no branches left to break off. They grow back in time; try another tree."))
	else
		..()

/obj/structure/wild/jungle/MouseDrop_T(atom/dropping, mob/living/human/user)
	if (dropping != user)
		return
	if (istype(user, /mob/living/human))
		if (stored_unit || persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required)
			return
		if (user.restrained() || user.stat || user.weakened || user.stunned || user.paralysis)
			return
		if (!isturf(user.loc)) // are you in a container/closet/pod/etc?
			return
		var/mob/living/human/H = user
		if (H.faction_text == "VIETNAMESE")
			var/datum/save_identity = persistence_admission_identity
			to_chat(user, SPAN_NOTICE("You start hiding in \the [src]..."))
			if (do_after(user,100,src))
				finish_hiding(H, save_identity)
	else
		..()

/// Finishes hiding H inside the jungle plant. Returns TRUE when H was hidden.
/obj/structure/wild/jungle/proc/finish_hiding(mob/living/human/H, datum/save_identity)
	if (QDELETED(src) || QDELETED(H) || stored_unit || !isturf(loc) || !isturf(H.loc) || !H.Adjacent(src))
		return FALSE
	if (H.restrained() || H.stat || H.weakened || H.stunned || H.paralysis || H.faction_text != "VIETNAMESE")
		return FALSE
	if (persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required || save_identity != persistence_admission_identity)
		return FALSE
	stored_unit = H
	if (!H.forceMove(src) || QDELETED(src) || QDELETED(H) || H.loc != src || stored_unit != H)
		if (!QDELETED(src) && stored_unit == H)
			stored_unit = null
		return FALSE
	if (H.client)
		H.client.perspective = EYE_PERSPECTIVE
		H.client.eye = src
	to_chat(H, SPAN_NOTICE("You finish hiding in \the [src]."))
	return TRUE

/obj/structure/wild/jungle/Destroy()
	if (stored_unit)
		release_stored()
	return ..()

/obj/structure/wild/attack_hand(mob/user as mob)
	if (stored_unit)
		if (user == stored_unit)
			release_stored()
	else
		..()

/// Releases the hidden unit back out of the plant.
/obj/structure/wild/proc/release_stored()
	if (stored_unit)
		var/mob/living/human/occupant = stored_unit
		stored_unit = null
		if (occupant.client && occupant.client.eye == src)
			occupant.client.eye = occupant.client.mob
			occupant.client.perspective = MOB_PERSPECTIVE
		var/turf/T = get_turf(src)
		if (occupant.loc == src && T)
			occupant.forceMove(T)

/obj/structure/wild/bamboo
	name = "bamboo"
	icon = 'icons/obj/flora/bamboo.dmi'
	icon_state = "bamboowall1"
	// The clump stands on the middle of its 64px sprite (tests/sprites/create_bamboo.py).
	pixel_x = -16
	deadicon = "none"
	deadicon_state = "none"
	opacity = FALSE
	density = FALSE
	edible = TRUE
	leaves = 1
	max_leaves = 1

/obj/structure/wild/bamboo/New()
	..()
	if (prob(50))
		icon_state = "bamboowall[rand(1,3)]"
	else
		icon_state = "bamboowall_single[rand(1,3)]"

/obj/structure/wild/bamboo/try_destroy()
	if (health <= 0)
		visible_message("<span class='danger'>\The [src] is broken into pieces!</span>")
		var/obj/item/stack/material/wood/dropwood = new /obj/item/stack/material/bamboo(get_turf(src))
		dropwood.amount = 5
		dropwood.update_strings()
		qdel(src)
