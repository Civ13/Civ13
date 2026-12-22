// Wells that players dig (docs/dug-wells.md).
//
// A shovel digs a waterhole, one spit at a time. It holds water once it is
// deeper than the water table under its tile, which lies a little under low
// ground and deeper under hills, follows the river beside it up and down, and
// lies deeper in dry climates, dry seasons and heat waves. The sides of a bare
// hole stand only 2 spits deep: a timber lining lets it go to 5 and a stone
// lining (the stone, sandstone and marble well recipes) to 8.
//
// A waterhole is a puddle and a lined well is a well, so everything that fouls
// or dries those (waste and sewage nearby, floods, soap) applies unchanged. A
// well or puddle with dug_depth 0 is a spring, as before: it never runs low.
//
// A lined well takes a fitting, built standing on it: a windlass and pail
// brings up a full container at any depth, and a hand pump does it faster.
//
// Nothing here ticks. A dug well works out its water when someone uses it.

#define WELL_TABLE_BASE 1
#define WELL_TABLE_SLOPE 0.5
#define WELL_TABLE_MIN 0.5
#define WELL_DRY_SPELL 1
#define WELL_DEPTH_UNLINED 2
#define WELL_DEPTH_TIMBER 5
#define WELL_DEPTH_STONE 8
#define WELL_VOLUME_PER_LEVEL 150
#define WELL_VOLUME_MAX 750
// Units a minute for each level of standing water, up to 3 levels.
#define WELL_RECHARGE_PER_LEVEL 100
#define WELL_RECHARGE_LEVELS 3
// Water further down than this cannot be drunk from the hands, and takes
// longer to draw.
#define WELL_HAND_REACH 2
#define WELL_HAUL_TIME 5
#define WELL_DRINK_VOLUME 10
#define WELL_DIG_TIME 150
#define WELL_DIG_TIME_PER_SPIT 50
#define WELL_WINDLASS_TIME 20
#define WELL_PUMP_TIME 10
#define WELL_UNFIT_TIME 80
#define WELL_BREAK_TIME 200
#define CIVIC_WELL_SURVEY 1
#define CIVIC_WELL_BUILD 2
#define CIVIC_WELL_TRIAL 4
#define CIVIC_WELL_PROTOTYPE_VOLUME 120
#define CIVIC_WELL_PUBLISHED_VOLUME 200
#define CIVIC_WELL_MIN_TRIAL 10

/obj/structure/sink
	// Spits dug by players; 0 for a spring.
	var/dug_depth = 0
	var/tmp/dug_settled_at = 0

/obj/structure/sink/persistence_runtime_var(key)
	return key == "dug_settled_at" || ..()

// ---- the water table -----------------------------------------------------------

// Spits down to water under a tile in ordinary weather: 0 under floodwater.
/// Returns the depth of the water table at turf T, based on terrain height, rivers, flooding and climate.
/proc/well_water_table(turf/T)
	if (!T)
		return WELL_TABLE_BASE
	if (flood_depth_at(T) > 0)
		return 0
	. = WELL_TABLE_BASE + max(0, terrain_height_at(T) - river_stage_at(T)) * WELL_TABLE_SLOPE
	var/area/A = get_area(T)
	if (A)
		switch (A.climate)
			if ("desert")
				. += 2
			if ("semiarid")
				. += 1
			if ("savanna")
				. += 0.5
			if ("jungle")
				. -= 0.5
	// A drawn-down groundwater basin sinks the table under all of it (groundwater_basins.dm).
	. += groundwater_drawdown_at(T)
	. = max(WELL_TABLE_MIN, .)

// What a digger can tell about the water from the earth at a given depth.
/// Returns text describing how wet the earth at the bottom of a dig at turf T is, given its depth.
/proc/well_earth_text(turf/T, depth)
	. = well_earth_wet_text(T, depth)
	// A salt bed shows in the earth (salt_ground.dm).
	if (salt_ground_at(T))
		. += " The earth smells of salt."

/// Returns how wet the earth at the bottom of a dig at turf T is, given its depth.
/proc/well_earth_wet_text(turf/T, depth)
	var/gap = well_water_table(T) - depth
	if (gap < 0)
		return "Water seeps into the bottom."
	if (gap <= 1)
		return "The earth at the bottom is wet: water is no more than a spit further down."
	if (gap <= 2.5)
		return "The earth at the bottom is damp: water is a few spits further down."
	return "The earth at the bottom is dry: water is a long way down here, if there is any."

// The dug waterhole or well on a tile, or null.
/// Returns the dug well structure on turf T, or null.
/proc/well_dug_at(turf/T)
	for (var/obj/structure/sink/S in storey_contents_at(T, 0))
		if (S.dug_depth && !QDELETED(S))
			return S
	return null

// Whether a recipe builds a well, which goes over a puddle or a dug waterhole.
// Asked by result type, not by title: "jeweller's post" and "oil well" both
// hold the word "well" without being one.
/// Returns TRUE when stack recipe R builds a well.
/proc/craft_recipe_builds_well(datum/stack_recipe/R)
	return R && ispath(R.result_type, /obj/structure/sink/well)

// Whether a well may be built on this tile: over a puddle, or over a dug well
// that takes a new lining.
/// Returns the puddle or dug well on turf T that a well can be built over, or null.
/proc/well_build_site(turf/T)
	return (storey_locate_at(/obj/structure/sink/puddle, T, 0)) || well_dug_at(T)

// A lining recipe may replace the dug well already on the tile with another kind.
/// Returns TRUE when building result_type on turf T would reline an existing dug well with a different lining.
/proc/well_relining(result_type, turf/T)
	if (!ispath(result_type, /obj/structure/sink/well))
		return FALSE
	var/obj/structure/sink/S = well_dug_at(T)
	return S && S.type != result_type

// Why a well cannot be dug on this tile, or null.
/// Returns the reason a well cannot be dug on turf T, or null when the site is fine.
/proc/well_site_problem(turf/floor/T)
	if (!istype(T) || !T.is_diggable || istype(T, /turf/floor/beach/water) || istype(T, /turf/floor/lava) || T.terrain_floor_covered())
		return "You can't dig a well here."
	if (istype(T, /turf/floor/wood) || istype(T, /turf/floor/wood_broken) || istype(T, /turf/floor/ship) || istype(T, /turf/floor/carpet) || istype(T, /turf/floor/broken_floor) || istype(T, /turf/floor/plating))
		return "You can't dig a well here."
	if (locate(/obj/structure/multiz) in T) // any storey: a tunnel entrance holds the whole tile
		return "There is a tunnel entrance here!"
	if (sewer_piece_at(T) || (storey_locate_at(/obj/structure/toilet, T, 0)))
		return "A well cannot share its hole with a drain or a latrine."
	if (storey_locate_at(/obj/structure/sink, T, 0))
		return "There is water here already. Build a well over it."
	return null

// ---- water in a dug well ---------------------------------------------------------

/// Returns the deepest depth this well can be dug to.
/obj/structure/sink/proc/dug_max_depth()
	return 0

/obj/structure/sink/puddle/waterhole/dug_max_depth()
	return WELL_DEPTH_UNLINED

/obj/structure/sink/well/dug_max_depth()
	return WELL_DEPTH_STONE

/obj/structure/sink/well/timber/dug_max_depth()
	return WELL_DEPTH_TIMBER

// A bare hole silts up and gives water half as fast.
/// Returns the multiplier on how fast the well recharges.
/obj/structure/sink/proc/dug_recharge_factor()
	return 1

/obj/structure/sink/puddle/waterhole/dug_recharge_factor()
	return 0.5

// Spits from the rim down to the water now: a dry season or a heat wave
// draws it down.
/// Returns the depth of the water table at this well.
/obj/structure/sink/proc/dug_table()
	. = well_water_table(get_turf(src))
	if (. <= 0)
		return
	if (dry)
		. += WELL_DRY_SPELL
	if (weather_heat_at(src))
		. += WELL_DRY_SPELL

// Levels of water standing in the bottom.
/// Returns how much water column stands in the well above the water table.
/obj/structure/sink/proc/dug_column()
	return max(0, dug_depth - dug_table())

// Bring the water up to date: what has seeped in since it was last used.
/// Brings the well's water volume up to date for the time since it last settled.
/obj/structure/sink/proc/dug_settle()
	if (!dug_depth || well_pauses_recharge())
		return
	var/column = dug_column()
	max_volume = round(min(WELL_VOLUME_MAX, column * WELL_VOLUME_PER_LEVEL))
	var/minutes = dug_settled_at ? max(0, world.time - dug_settled_at) / 600 : 0
	dug_settled_at = world.time
	var/seeped = minutes * min(column, WELL_RECHARGE_LEVELS) * WELL_RECHARGE_PER_LEVEL * dug_recharge_factor()
	seeped = min(seeped, max(0, max_volume - volume))
	// What seeps in comes out of the groundwater basin (groundwater_basins.dm).
	volume += groundwater_draw(get_turf(src), seeped)
	volume = clamp(volume, 0, max_volume)

/// Returns TRUE when the well should not recharge. Never by default.
/obj/structure/sink/proc/well_pauses_recharge()
	return FALSE

/obj/structure/sink/well/refill()
	if (dug_depth)
		return
	..()

/obj/structure/sink/well/heat_dried()
	if (dug_depth)
		return dug_column() <= 0
	return ..()

/// Tells user how deep the well is and how much water it holds.
/obj/structure/sink/proc/dug_examine(mob/user)
	if (!within_reach(src, user, 2))
		return
	salt_ground_examine(user) // salt_ground.dm
	if (!istype(src, /obj/structure/sink/puddle))
		geothermal_examine(user) // geothermal_ground.dm (puddles show it themselves)
	if (!dug_depth)
		groundwater_spring_examine(user) // groundwater_basins.dm
		return
	dug_settle()
	var/table = dug_table()
	var/column = dug_depth - table
	to_chat(user, SPAN_NOTICE("It is dug [dug_depth] spit\s deep and will stand to [dug_max_depth()]."))
	if (column <= 0)
		if (dry || weather_heat_at(src))
			to_chat(user, SPAN_WARNING("The dry weather has drawn the water down below its bottom. Dug deeper, it would hold water through a dry spell."))
		else
			to_chat(user, SPAN_WARNING("It has not reached water. [well_earth_text(get_turf(src), dug_depth)]"))
		return
	var/standing = column >= 2 ? "Deep water stands" : (column >= 1 ? "A good depth of water stands" : "A little water stands")
	to_chat(user, SPAN_NOTICE("[standing] in it, [table <= 0.5 ? "close under the rim" : "about [round(table, 0.5)] spit\s down"]."))
	if (table > WELL_HAND_REACH && !well_fitting())
		to_chat(user, SPAN_NOTICE("That is too far down to drink from your hands: lower a cup or a bucket, or build a windlass over it."))
	if (column < WELL_DRY_SPELL)
		to_chat(user, SPAN_NOTICE("It is shallow enough to fail in a dry season or a heat wave."))

// Drinking and drawing. Returns FALSE when the user cannot reach the water.
/// Handles user reaching into the dug well with item O. Returns TRUE when handled.
/obj/structure/sink/proc/dug_reach(mob/user, obj/item/O)
	if (!dug_depth)
		return TRUE
	dug_settle()
	update_icon()
	if (volume <= 0 || !ishuman(user) || well_fitting())
		return TRUE
	var/table = dug_table()
	if (table <= WELL_HAND_REACH)
		return TRUE
	var/mob/living/human/H = user
	if (!O)
		if (H.a_intent != I_GRAB)
			return TRUE
		to_chat(H, SPAN_WARNING("The water is too far down to drink from your hands. Lower a cup or a bucket."))
		return FALSE
	var/obj/item/weapon/reagent_containers/RG = O
	if (!istype(RG) || !RG.is_open_container())
		return TRUE
	to_chat(H, SPAN_NOTICE("You lower \the [RG] down the well on a line."))
	return do_after(H, round((table - WELL_HAND_REACH) * WELL_HAUL_TIME) + WELL_HAUL_TIME, src, check_for_repeats = FALSE)

// A drink from the hands takes water out of a dug well.
/// Lowers the well's volume after H drank from it.
/obj/structure/sink/proc/dug_drink(mob/living/human/H, water_before)
	if (dug_depth && istype(H) && H.water > water_before)
		volume = max(0, volume - WELL_DRINK_VOLUME)
		sink_wake()
		update_icon()

// ---- digging -------------------------------------------------------------------

/// Returns the time user needs to dig the well one level deeper with shovel S.
/obj/structure/sink/proc/dug_dig_time(mob/user, obj/item/weapon/material/shovel/S, depth)
	return work_delay_per_speed(user, WELL_DIG_TIME + (depth - 1) * WELL_DIG_TIME_PER_SPIT, WORK_DIG, S)

// Why it cannot be dug a spit deeper, or null.
/// Returns the reason the well cannot be dug deeper, or null when it can.
/obj/structure/sink/proc/dug_deepen_problem()
	if (!dug_depth)
		return "\The [src] is fed by a spring and can't be deepened. For a deeper well, dig a waterhole on bare ground and line it with timber or stone."
	if (dug_depth >= dug_max_depth())
		if (dug_max_depth() < WELL_DEPTH_STONE)
			return "The sides will not stand any deeper. Line it with [dug_max_depth() < WELL_DEPTH_TIMBER ? "timber or stone" : "stone"] first."
		return "It is as deep as a well can be dug by hand."
	return null

// One more spit, with the spoil heaped beside it.
/// Digs the well one level deeper and leaves the spoil.
/obj/structure/sink/proc/dug_deepen()
	dug_settle()
	dug_depth++
	dug_settle()
	update_icon()
	excavation_spoil(get_turf(src), 1)

/// Fills the well in.
/obj/structure/sink/proc/dug_fill_in()
	qdel(src)

// Isolate the UI answer from the earthwork so the same path can be tested without a client.
/obj/structure/sink/proc/dug_dig_choice(mob/living/user)
	return WWinput(user, "\The [src] is [dug_depth] spit\s deep.", "Well", "Cancel", list("Dig deeper", "Fill it in", "Cancel"))

// The answer and the digging wait can both outlive the shovel in the user's hand.
/obj/structure/sink/proc/dug_dig_ready(mob/living/user, obj/item/weapon/material/shovel/S)
	return !QDELETED(src) && !QDELETED(user) && !QDELETED(S) && S.loc == user && user.item_is_in_hands(S) && user.Adjacent(src) && !user.incapacitated()

/// Lets user choose to dig deeper or fill in the well with shovel S. Returns TRUE when handled.
/obj/structure/sink/proc/dug_dig(mob/living/user, obj/item/weapon/material/shovel/S)
	if (!dug_depth || !istype(user))
		return FALSE
	if (!dug_dig_ready(user, S))
		return TRUE
	var/choice = dug_dig_choice(user)
	if (choice != "Dig deeper" && choice != "Fill it in")
		return TRUE
	if (!dug_dig_ready(user, S))
		return TRUE
	if (choice == "Fill it in")
		if (dug_lined())
			to_chat(user, SPAN_WARNING("The lining holds the shaft open. Break it up with a hammer first."))
			return TRUE
		user.visible_message(SPAN_WARNING("[user] starts filling in \the [src]."), SPAN_NOTICE("You start filling in \the [src]."))
		playsound(src, 'sound/effects/shovelling.ogg', 100, TRUE)
		if (do_after(user, dug_dig_time(user, S, dug_depth), src) && dug_dig_ready(user, S) && !dug_lined())
			to_chat(user, SPAN_NOTICE("You fill \the [src] in."))
			log_game("[key_name(user)] filled in [src] at [x],[y],[z].")
			dug_fill_in()
		return TRUE
	var/problem = dug_deepen_problem()
	if (problem)
		to_chat(user, SPAN_WARNING(problem))
		return TRUE
	user.visible_message(SPAN_NOTICE("[user] starts digging \the [src] deeper."), SPAN_NOTICE("You start digging \the [src] deeper."), SPAN_NOTICE("You hear the ground being dug nearby."))
	playsound(src, 'sound/effects/shovelling.ogg', 100, TRUE)
	if (!do_after(user, dug_dig_time(user, S, dug_depth + 1), src) || !dug_dig_ready(user, S) || dug_deepen_problem())
		return TRUE
	dug_deepen()
	to_chat(user, SPAN_NOTICE("You dig \the [src] to [dug_depth] spit\s. [well_earth_text(get_turf(src), dug_depth)]"))
	if (ishuman(user))
		var/mob/living/human/H = user
		H.adaptStat("strength", 1)
	return TRUE

/// Digs a well at floor TB with this shovel for user, or continues an existing one.
/obj/item/weapon/material/shovel/proc/shovel_dig_well(mob/living/user, turf/floor/TB)
	var/obj/structure/sink/dug = well_dug_at(TB)
	if (dug)
		dug.dug_dig(user, src)
		return
	var/problem = well_site_problem(TB)
	if (problem)
		to_chat(user, SPAN_WARNING(problem))
		return
	user.visible_message(SPAN_NOTICE("[user] starts digging a waterhole."), SPAN_NOTICE("You start digging a waterhole."), SPAN_NOTICE("You hear the ground being dug nearby."))
	playsound(src, 'sound/effects/shovelling.ogg', 100, TRUE)
	if (!do_after(user, work_delay_per_speed(user, WELL_DIG_TIME, WORK_DIG, src), src) || well_site_problem(TB))
		return
	var/obj/structure/sink/puddle/waterhole/W = new /obj/structure/sink/puddle/waterhole(TB)
	excavation_spoil(TB, 1)
	to_chat(user, SPAN_NOTICE("You dig a waterhole a spit deep. [well_earth_text(TB, W.dug_depth)] Dig again here to go deeper."))

// ---- the waterhole ---------------------------------------------------------------

/obj/structure/sink/puddle/waterhole
	name = "waterhole"
	desc = "A hole dug down toward the water in the ground. What gathers in a bare hole is muddy: boil it before you drink it. A lining of timber or stone makes a clean well of it, and lets it be dug deeper."
	icon = 'icons/obj/wells.dmi'
	icon_state = "waterhole_dry"
	mosquito_limit = 0
	dug_depth = 1
	volume = 0
	max_volume = 0

/obj/structure/sink/puddle/waterhole/refill()
	return

/obj/structure/sink/puddle/waterhole/heat_dried()
	return dug_column() <= 0

/obj/structure/sink/puddle/waterhole/update_icon()
	icon_state = (heat_dried() || volume <= 0) ? "waterhole_dry" : "waterhole"

/obj/structure/sink/puddle/waterhole/examine(mob/user, distance = -1)
	. = ..()
	if (.)
		dug_examine(user)

// The puddle underneath shows its splash while someone is at the water.
/obj/structure/sink/puddle/waterhole/attack_hand(mob/user)
	if (!dug_reach(user))
		return
	var/mob/living/human/H = user
	var/before = istype(H) ? H.water : 0
	..()
	dug_drink(H, before)
	update_icon()

/obj/structure/sink/puddle/waterhole/attackby(obj/item/O, mob/user)
	if (is_tool(O, TOOL_SHOVEL))
		dug_dig(user, O)
		return
	if (!dug_reach(user, O))
		return
	..()
	update_icon()

// ---- lined wells -----------------------------------------------------------------

/obj/structure/sink/well/timber
	name = "timber-lined well"
	desc = "A well shaft lined with a crib of split timber, with a low curb of logs around its mouth."
	icon = 'icons/obj/wells.dmi'
	icon_state = "timber_well"

/obj/structure/sink/well/timber/update_icon()
	icon_state = (heat_dried() || volume <= 0) ? "timber_well_dry" : "timber_well"

// A lining takes over the hole it is built in: its depth, and its water once
// the mud has settled.
/obj/structure/sink/well/on_runtime_spawn()
	..()
	well_adopt_site()
	well_refresh_runoff()

/obj/structure/sink/well/after_load()
	..()
	well_refresh_runoff()

/// Takes over the depth and state of any dug well on this tile.
/obj/structure/sink/well/proc/well_adopt_site()
	for (var/obj/structure/sink/S in storey_contents(loc, src))
		if (S == src || !S.dug_depth)
			continue
		dug_depth = max(dug_depth, S.dug_depth)
		dry = S.dry
		if (istype(S, /obj/structure/sink/well))
			dirty = dirty || S.dirty
			var/obj/structure/sink/well/old_well = S
			raised_well_rim = old_well.raised_well_rim
			well_cover = old_well.well_cover
			well_cover_closed = old_well.well_cover_closed
			well_drain_dir = old_well.well_drain_dir
			civic_well_surveyed = old_well.civic_well_surveyed
			civic_well_stages = old_well.civic_well_stages
			civic_filter_remaining = old_well.civic_filter_remaining
		S.dug_settle()
		volume = S.volume
		well_retire_previous_lining(S)
	if (dug_depth)
		dug_settle()
		update_icon()

// Removing a well normally removes its fitting. Relining alone hands off the
// installed fitting in place to the new lined well on the same tile.
/// Replaces the previous lining S with this one.
/obj/structure/sink/well/proc/well_retire_previous_lining(obj/structure/sink/S)
	var/obj/structure/sink/well/old = S
	if (istype(old) && old != src && old.dug_depth && dug_depth && isturf(loc) && old.loc == loc)
		SET_WEAK_ON(old, well_reline_receiver, src)
	qdel(S)

/obj/structure/sink/well/examine(mob/user, distance = -1)
	. = ..()
	if (.)
		dug_examine(user)
		if (within_reach(src, user))
			examine_well_protection(user)
			to_chat(user, SPAN_NOTICE("A hammer would take [well_fitting() ? "its fitting down" : "its lining apart"]."))

/obj/structure/sink/well/attack_hand(mob/user)
	if (!well_open_mouth(user) || !dug_reach(user))
		return
	var/mob/living/human/H = user
	var/before = istype(H) ? H.water : 0
	..()
	dug_drink(H, before)

/obj/structure/sink/well/attackby(obj/item/O, mob/user)
	if (!well_can_use_item(O))
		well_open_mouth(user)
		return TRUE
	if (is_tool(O, TOOL_HAMMER))
		well_break(user)
		return
	if (is_tool(O, TOOL_SHOVEL))
		if (dug_depth)
			dug_dig(user, O)
		else
			to_chat(user, SPAN_WARNING(dug_deepen_problem()))
		return
	var/obj/structure/well_fitting/F = well_fitting()
	var/obj/item/stack/material/hairlesshide/H = O
	if (istype(H))
		if (F)
			H.wash_in_water(user, src, F)
		else
			to_chat(user, SPAN_WARNING("Draw water into an open vessel to wash the hides, or fit the well with a windlass or pump."))
		return TRUE
	if (F && F.draw(src, O, user))
		return
	if (!dug_reach(user, O))
		return
	..()

// ---- cleaning out a fouled well -----------------------------------------------

/obj/structure/sink/well
	var/tmp/well_bailed_for_cleanup = FALSE

/obj/structure/sink/well/persistence_runtime_var(key)
	// The apron underlay is rebuilt from the fitted direction and neighboring ditch.
	return key == "well_bailed_for_cleanup" || key == "well_runoff_sprite" || key == "underlays" || ..()

/obj/structure/sink/well/well_pauses_recharge()
	return well_bailed_for_cleanup

/// Returns the reason the well cannot be cleaned out, or null when it can.
/obj/structure/sink/well/proc/well_cleanup_source()
	if (well_flood_ingress())
		return "Wait for the floodwater to go down first."
	if (has_nearby_fecal_waste())
		return "Remove the nearby waste or stop the pollution reaching the well first."
	return null

/// Returns TRUE when H, bucket B and item S are still in place for cleaning out the well at site.
/obj/structure/sink/well/proc/well_cleanup_context(mob/living/human/H, obj/item/weapon/reagent_containers/glass/bucket/B, obj/item/S, turf/site, datum/admission)
	return !persistence_admission_changed(admission) && !QDELETED(src) && !QDELETED(H) && !QDELETED(B) && !QDELETED(S) && istype(B) && isturf(site) && loc == site && !well_cover_closed && isturf(H.loc) && H.z == z && H.Adjacent(src) && !H.incapacitated() && !H.restrained() && B.loc == H && S.loc == H && ((H.get_active_hand() == B && H.get_inactive_hand() == S) || (H.get_active_hand() == S && H.get_inactive_hand() == B)) && is_tool(S, TOOL_SHOVEL) && B.is_open_container() && B.reagents && B.reagents.total_volume <= 0

/// Returns the time in ticks needed to bail the well, shorter with a pump or windlass.
/obj/structure/sink/well/proc/well_bail_delay()
	var/obj/structure/well_fitting/F = well_fitting()
	if (istype(F, /obj/structure/well_fitting/pump))
		return 60
	if (istype(F, /obj/structure/well_fitting/windlass))
		return 100
	return 180

/// Empties the well's water to begin scraping it clean.
/obj/structure/sink/well/proc/well_begin_scraping()
	volume = 0
	well_bailed_for_cleanup = TRUE
	sink_wake()
	update_icon()

// End the drain even on interruption. Only a complete scrape with no ongoing
// source clears fecal fouling; mercury and radiation are not touched.
/// Finishes scraping the well, cleaning it if completed and nothing blocks it.
/obj/structure/sink/well/proc/well_finish_scraping(completed)
	var/problem = completed ? well_cleanup_source() : null
	well_bailed_for_cleanup = FALSE
	dug_settled_at = world.time
	if (completed && !problem)
		dirty = FALSE
	if (!persistence_admission_blocked())
		update_icon()
	return problem

/obj/structure/sink/well/verb/clean_out_well()
	set name = "Clean Out Well"
	set category = null
	set src in range(1)
	var/mob/living/human/H = usr
	if (!istype(H) || persistence_admission_blocked())
		return
	var/datum/admission = persistence_admission_identity
	var/turf/site = loc
	var/obj/item/weapon/reagent_containers/glass/bucket/B = H.get_active_hand()
	var/obj/item/S = H.get_inactive_hand()
	if (!istype(B))
		B = H.get_inactive_hand()
		S = H.get_active_hand()
	if (!well_open_mouth(H))
		return
	if (!well_cleanup_context(H, B, S, site, admission))
		to_chat(H, SPAN_WARNING("Stand beside the well and hold an empty, open bucket and a shovel."))
		return
	if (well_bailed_for_cleanup)
		to_chat(H, SPAN_WARNING("Someone is already cleaning out this well."))
		return
	var/problem = well_cleanup_source()
	if (problem)
		dirty = TRUE
		to_chat(H, SPAN_WARNING(problem))
		return
	if (!dirty)
		to_chat(H, SPAN_NOTICE("There is no foul residue to clear. Cleaning out a well does not remove chemical or radioactive contamination."))
		return
	var/obj/structure/well_fitting/F = well_fitting()
	dug_settle()
	H.visible_message(SPAN_NOTICE("[H] starts bailing out \the [src]."), SPAN_NOTICE("You start bailing out \the [src]. The fouled water is discarded, not collected in your bucket."))
	if (F?.use_state)
		flick(F.use_state, F)
	playsound(site, 'sound/effects/watersplash.ogg', 50, TRUE)
	if (!do_after(H, well_bail_delay(), src) || !well_cleanup_context(H, B, S, site, admission) || well_bailed_for_cleanup || well_fitting() != F || !dirty)
		return
	problem = well_cleanup_source()
	if (problem)
		to_chat(H, SPAN_WARNING(problem))
		return
	well_begin_scraping()
	H.visible_message(SPAN_NOTICE("[H] starts clearing mud from \the [src]."), SPAN_NOTICE("The well is bailed out. You start clearing the foul mud and debris."))
	playsound(site, 'sound/effects/shovelling.ogg', 50, TRUE)
	var/completed = do_after(H, work_delay_per_speed(H, 120, WORK_DIG, S), src) && well_cleanup_context(H, B, S, site, admission) && well_fitting() == F
	if (QDELETED(src))
		return
	problem = well_finish_scraping(completed)
	if (!completed)
		to_chat(H, SPAN_WARNING("The well refills, but the foul residue is still there."))
	else if (problem)
		to_chat(H, SPAN_WARNING(problem))
	else
		to_chat(H, SPAN_NOTICE("You clear the foul residue. Let the well refill naturally. This does not make chemical or radioactive contamination safe."))
		log_game("[key_name(H)] cleaned out [src] at [x],[y],[z].")

// ---- protecting a well from surface runoff -------------------------------------

/obj/structure/sink/well
	var/raised_well_rim = FALSE
	var/well_cover = FALSE
	var/well_cover_closed = FALSE
	// A shallow apron drain leads downhill from the rim; never into the shaft.
	var/well_drain_dir = 0
	var/tmp/image/well_runoff_sprite
	// Saved with the site, including when the lining is replaced.
	var/civic_well_surveyed = FALSE
	var/civic_well_stages = 0
	var/civic_filter_remaining = 0

/obj/structure/sink/well/proc/well_runoff_tile(direction)
	var/turf/T = get_turf(src)
	if (!T || !(direction in cardinal))
		return null
	var/turf/floor/outlet = get_step(T, direction)
	if (!istype(outlet) || outlet.density || !outlet.is_diggable || outlet.terrain_floor_covered() || istype(outlet, /turf/floor/beach/water) || istype(outlet, /turf/floor/lava) || terrain_height_at(outlet) >= terrain_height_at(T))
		return null
	return outlet

// Used for the physical join. A temporary blockage does not remove the dug channel.
/obj/structure/sink/well/proc/well_runoff_ditch()
	var/obj/structure/sewer_piece/drain/ditch/D = sewer_piece_at(well_runoff_tile(well_drain_dir))
	return istype(D) ? D : null

// Apron drainage ends at the receiving tile. The well is outside the sewer graph.
/obj/structure/sink/well/proc/well_runoff_target(direction)
	var/turf/outlet = well_runoff_tile(direction)
	if (!outlet || flood_depth_at(outlet))
		return null
	var/obj/structure/sewer_piece/P = sewer_piece_at(outlet)
	if (!P)
		return outlet
	var/obj/structure/sewer_piece/drain/ditch/D = P
	if (istype(D) && !D.clogged)
		return D
	return null

/// Returns TRUE when the tile in the given direction can serve as the well's runoff outlet.
/obj/structure/sink/well/proc/well_runoff_outlet(direction)
	return !!well_runoff_target(direction)

/obj/structure/sink/well/proc/well_runoff_description(direction)
	var/atom/target = well_runoff_target(direction)
	if (isturf(target))
		return "runs [dir2text(direction)] to open ground"
	if (target)
		return "runs [dir2text(direction)] into a drain ditch"
	return "runs [dir2text(direction)] to a blocked outlet"

/obj/structure/sink/well/proc/well_update_runoff_sprite()
	if (well_runoff_sprite)
		underlays -= well_runoff_sprite
		well_runoff_sprite = null
	if (well_runoff_ditch())
		well_runoff_sprite = image('icons/obj/sewers.dmi', icon_state = "ditch[well_drain_dir]")
		well_runoff_sprite.mouse_opacity = 0
		underlays += well_runoff_sprite

/obj/structure/sink/well/proc/well_refresh_runoff(force = FALSE)
	well_update_runoff_sprite()
	if (well_drain_dir || force)
		sewer_update_around(get_turf(src))

/obj/structure/sink/well/proc/well_set_runoff_direction(direction)
	well_drain_dir = direction
	well_refresh_runoff(TRUE)

/// Returns TRUE when floodwater at the well's tile can enter it.
/obj/structure/sink/well/proc/well_flood_ingress()
	return well_flood_can_enter(flood_band_at(get_turf(src)))

/// Returns TRUE when floodwater of the given band can enter the well past its cover, drain and rim.
/obj/structure/sink/well/proc/well_flood_can_enter(band)
	if (!band)
		return FALSE
	if (band <= FLOOD_BAND_ANKLE && (well_cover_closed || well_runoff_outlet(well_drain_dir)))
		return FALSE
	if (band <= FLOOD_BAND_KNEE && raised_well_rim)
		return FALSE
	return TRUE

// Tools used on the lining remain usable; a hand pump can draw through the cover.
/// Returns TRUE when item O may be used on the well given its cover.
/obj/structure/sink/well/proc/well_can_use_item(obj/item/O)
	if (!well_cover_closed || is_tool(O, TOOL_HAMMER) || is_tool(O, TOOL_SHOVEL))
		return TRUE
	var/obj/item/weapon/reagent_containers/RG = O
	return istype(well_fitting(), /obj/structure/well_fitting/pump) && istype(RG) && RG.is_open_container() && RG.reagents

/// Returns TRUE when the sink's mouth is open to reach into. Always TRUE by default.
/obj/structure/sink/proc/well_open_mouth(mob/user)
	return TRUE

/obj/structure/sink/well/well_open_mouth(mob/user)
	if (!well_cover_closed)
		return TRUE
	to_chat(user, SPAN_WARNING("Open the well cover first."))
	return FALSE

/// Tells user about the well's rim, cover and drain.
/obj/structure/sink/well/proc/examine_well_protection(mob/user)
	if (raised_well_rim)
		to_chat(user, SPAN_NOTICE("A raised stone rim keeps out shallow and knee-deep floodwater."))
	if (well_cover)
		to_chat(user, SPAN_NOTICE("The cover is [well_cover_closed ? "closed" : "open"]. A shut cover keeps out shallow runoff; a fitted hand pump can still draw water."))
	if (well_drain_dir)
		to_chat(user, SPAN_NOTICE("Its runoff drain [well_runoff_description(well_drain_dir)]."))
	to_chat(user, SPAN_NOTICE("Use Improve Well to fit or remove runoff protection."))
	if (civic_well_available())
		to_chat(user, SPAN_NOTICE("Use Survey Municipal Well to record a waterworks inspection. A hand-pumped well can also take a municipal filter."))
	if (civic_filter_remaining > 0)
		to_chat(user, SPAN_NOTICE("The municipal filter can treat [round(civic_filter_remaining, 0.1)] more units of foul water[istype(well_fitting(), /obj/structure/well_fitting/pump) ? " through the pump" : ", once a hand pump is fitted again"]."))

/// Returns TRUE when H is still in place to work on the well at site.
/obj/structure/sink/well/proc/well_protection_context(mob/living/human/H, turf/site, datum/admission)
	return !persistence_admission_changed(admission) && !QDELETED(src) && istype(H) && !QDELETED(H) && !H.incapacitated() && !H.restrained() && isturf(site) && loc == site && isturf(H.loc) && H.z == z && H.Adjacent(src)

/obj/structure/sink/well/verb/toggle_well_cover()
	set name = "Open or Close Well Cover"
	set category = null
	set src in range(1)
	var/mob/living/human/H = usr
	if (!well_cover || !well_protection_context(H, loc, persistence_admission_identity) || well_bailed_for_cleanup)
		return
	well_cover_closed = !well_cover_closed
	to_chat(H, SPAN_NOTICE("You [well_cover_closed ? "close" : "open"] the well cover."))

// Mirrors the checks improve_well() makes on the pick, which still run there.
/// Returns why H cannot build or remove the "rim", "cover" or "drain" now, or null.
/obj/structure/sink/well/proc/well_improvement_refusal(mob/living/human/H, kind)
	var/installed = kind == "rim" ? raised_well_rim : (kind == "cover" ? well_cover : well_drain_dir)
	var/tool_needed = kind == "drain" ? TOOL_SHOVEL : TOOL_HAMMER
	var/tool_name = kind == "drain" ? "shovel" : "hammer"
	var/obj/item/tool = H.get_active_hand()
	var/obj/item/stack/material/M = H.get_inactive_hand()
	if (!is_tool(tool, tool_needed))
		tool = H.get_inactive_hand()
		M = H.get_active_hand()
	if (!is_tool(tool, tool_needed))
		return "Hold a [tool_name] in one hand."
	if (installed)
		return null
	var/mat_type = kind == "cover" ? /obj/item/stack/material/woodplank : /obj/item/stack/material/stone
	var/cost = kind == "rim" ? 3 : 2
	if (!istype(M, mat_type) || !M.can_use(cost))
		return "Hold [cost] [kind == "cover" ? "wood planks" : "stone"] in your other hand."
	if (kind == "drain" && !well_runoff_outlet(get_dir(src, H)))
		return "Stand on a dry lower tile with open ground or a clear drain ditch, directly north, south, east or west of the well."
	return null

/// Returns the Improve Well picker row called name for the "rim", "cover" or "drain".
/obj/structure/sink/well/proc/well_improvement_row(mob/living/human/H, name, kind)
	var/installed = kind == "rim" ? raised_well_rim : (kind == "cover" ? well_cover : well_drain_dir)
	var/desc
	var/picture
	var/list/details
	switch (kind)
		if ("rim")
			desc = "A raised stone rim keeps out floodwater below waist depth."
			picture = /obj/item/stack/material/stone
			details = installed ? list("Hammer", "No materials") : list("Hammer", "3 stone")
		if ("cover")
			desc = "A wooden cover keeps out ankle-deep runoff while it is closed. Open it to draw by hand or windlass; a hand pump works through it."
			picture = /obj/item/stack/material/woodplank
			details = installed ? list("Hammer", "No materials") : list("Hammer", "2 wood planks")
		else
			desc = "A drain carries ankle-deep runoff to lower, dry ground or into a clear drain ditch. It runs toward the tile you stand on. A blocked or flooded outlet stops protecting the well."
			picture = /obj/item/weapon/material/shovel
			details = installed ? list("Shovel", "No materials") : list("Shovel", "2 stone")
	if (installed)
		details += kind == "drain" ? "Fitted, [well_runoff_description(well_drain_dir)]" : "Fitted"
	else
		details += "Not fitted"
	return picker_option(name, desc, picture, details, well_improvement_refusal(H, kind))

/obj/structure/sink/well/verb/improve_well()
	set name = "Improve Well"
	set category = null
	set src in range(1)
	var/mob/living/human/H = usr
	var/turf/site = loc
	var/datum/admission = persistence_admission_identity
	if (!well_protection_context(H, site, admission))
		return
	var/rim_option = raised_well_rim ? "Remove Raised Rim" : "Build Raised Rim"
	var/cover_option = well_cover ? "Remove Cover" : "Build Cover"
	var/drain_option = well_drain_dir ? "Fill Runoff Drain" : "Dig Runoff Drain"
	var/list/rows = list(well_improvement_row(H, rim_option, "rim"), well_improvement_row(H, cover_option, "cover"), well_improvement_row(H, drain_option, "drain"))
	var/choice = pick_option(H, "Hold the tool in one hand and, for building, the materials in the other. Removing uses the same tool and no materials. None of these cleans a well that is already fouled.", "Improve Well", rows)
	if (!well_protection_context(H, site, admission) || !(choice in list(rim_option, cover_option, drain_option)) || well_bailed_for_cleanup)
		return
	var/is_rim = choice == rim_option
	var/is_cover = choice == cover_option
	var/installed = is_rim ? raised_well_rim : (is_cover ? well_cover : well_drain_dir)
	var/removing = findtext(choice, "Remove ") == 1 || choice == "Fill Runoff Drain"
	if (removing != !!installed)
		return
	var/tool_needed = (is_rim || is_cover) ? TOOL_HAMMER : TOOL_SHOVEL
	var/obj/item/tool = H.get_active_hand()
	var/obj/item/stack/material/M = H.get_inactive_hand()
	if (!is_tool(tool, tool_needed))
		tool = H.get_inactive_hand()
		M = H.get_active_hand()
	var/mat_type = is_cover ? /obj/item/stack/material/woodplank : /obj/item/stack/material/stone
	var/cost = is_rim ? 3 : 2
	if (!is_tool(tool, tool_needed) || (!installed && (!istype(M, mat_type) || !M.can_use(cost))))
		to_chat(H, SPAN_WARNING("Hold the required tool and, for building, enough of the specified materials."))
		return
	var/outlet_dir = get_dir(src, H)
	if (!installed && !is_rim && !is_cover && !well_runoff_outlet(outlet_dir))
		to_chat(H, SPAN_WARNING(well_improvement_refusal(H, "drain")))
		return
	to_chat(H, SPAN_NOTICE("You start work on the well."))
	var/delay = (is_rim || is_cover) ? 100 : work_delay_per_speed(H, 100, WORK_DIG, tool)
	if (!do_after(H, delay, src) || !well_protection_context(H, site, admission) || well_bailed_for_cleanup || !is_tool(tool, tool_needed) || (tool != H.get_active_hand() && tool != H.get_inactive_hand()))
		return
	if (installed != (is_rim ? raised_well_rim : (is_cover ? well_cover : well_drain_dir)))
		return
	if (!installed && !is_rim && !is_cover && (!well_runoff_outlet(outlet_dir) || outlet_dir != get_dir(src, H)))
		return
	if (!installed && (QDELETED(M) || (M != H.get_active_hand() && M != H.get_inactive_hand()) || !M.use(cost, H)))
		return
	if (is_rim)
		raised_well_rim = !installed
	else if (is_cover)
		well_cover = !installed
		well_cover_closed = FALSE
	else
		well_set_runoff_direction(installed ? 0 : outlet_dir)
	to_chat(H, SPAN_NOTICE("You finish work on the well."))

// ---- municipal well trials --------------------------------------------------------

/// Returns TRUE when the current map allows municipal well research.
/obj/structure/sink/well/proc/civic_well_available()
	return map && map.ordinal_age >= 5 && map.book_research_enabled()

/// Returns TRUE when H can do municipal well work at site.
/obj/structure/sink/well/proc/civic_well_context(mob/living/human/H, turf/site, datum/admission)
	return civic_well_available() && well_protection_context(H, site, admission) && H.client && H.client.mob == H && !well_bailed_for_cleanup

// Says why a municipal verb does nothing here. TRUE when it explained a refusal.
/// Tells H why municipal well work is unavailable. Returns TRUE when it refused.
/obj/structure/sink/well/proc/civic_well_refused(mob/living/human/H)
	if (!istype(H) || persistence_admission_blocked())
		return FALSE
	if (!map || !map.book_research_enabled())
		to_chat(H, SPAN_WARNING("Municipal waterworks research is not available here."))
		return TRUE
	if (!civic_well_available())
		to_chat(H, SPAN_WARNING("Municipal waterworks need the 1903 era or later."))
		return TRUE
	if (well_bailed_for_cleanup)
		to_chat(H, SPAN_WARNING("Wait until the well has been cleaned out."))
		return TRUE
	return FALSE

/// Records field work by H for the given stage and activity, awarding scholarship in subject. Returns FALSE if not awarded.
/obj/structure/sink/well/proc/civic_note(mob/living/human/H, stage, activity, subject, scholarship)
	// A collaborator who has already reached the personal cap must not
	// consume this site's still-unclaimed research report.
	if ((civic_well_stages & stage) || !note_field_work(H, activity))
		return FALSE
	civic_well_stages |= stage
	H.gain_scholarship(subject, scholarship)
	return TRUE

/obj/structure/sink/well/verb/survey_municipal_well()
	set name = "Survey Municipal Well"
	set category = null
	set src in range(1)
	var/mob/living/human/H = usr
	var/turf/site = loc
	var/datum/admission = persistence_admission_identity
	if (civic_well_refused(H) || !civic_well_context(H, site, admission))
		return
	if (!do_after(H, 80, src) || !civic_well_context(H, site, admission))
		return
	dug_settle()
	var/state = volume <= 0 || heat_dried() ? "dry or empty" : "holding water"
	var/status = well_cleanup_source() ? "There is a nearby pollution source." : "No immediate runoff or waste source was found."
	to_chat(H, SPAN_NOTICE("The well is [state]. [status] This survey does not certify the water as safe."))
	// Inspection is useful even if this character is done earning survey credit.
	civic_well_surveyed = TRUE
	civic_note(H, CIVIC_WELL_SURVEY, "deed:municipal_survey", "germ_theory", 1)

// Install or renew the media only on an actual operating hand pump. The
// published chapter makes each replacement last longer without changing what
// it can treat. The prototype never requires its own finished chapter.
/obj/structure/sink/well/verb/service_municipal_filter()
	set name = "Fit or Service Municipal Filter"
	set category = null
	set src in range(1)
	var/mob/living/human/H = usr
	var/turf/site = loc
	var/datum/admission = persistence_admission_identity
	if (civic_well_refused(H) || !civic_well_context(H, site, admission))
		return
	if (!H.knows_recipe_node("germ_theory") && !H.knows_recipe_node("municipal_water"))
		to_chat(H, SPAN_WARNING("Study Germ Theory or Municipal Waterworks first."))
		return
	var/obj/structure/well_fitting/pump/P = well_fitting()
	if (!istype(P) || QDELETED(P))
		to_chat(H, SPAN_WARNING("A municipal filter needs a hand pump on this well."))
		return
	if (civic_filter_remaining > 0)
		to_chat(H, SPAN_NOTICE("The installed filter still has usable media."))
		return
	var/obj/item/stack/material/cloth/C = H.get_active_hand()
	var/obj/item/stack/ore/charcoal/F = H.get_inactive_hand()
	if (!istype(C))
		C = H.get_inactive_hand()
		F = H.get_active_hand()
	if (!istype(C) || !istype(F) || !C.can_use(1) || !F.can_use(1))
		to_chat(H, SPAN_WARNING("Hold one cloth and one charcoal in separate hands."))
		return
	if (!do_after(H, 100, src) || !civic_well_context(H, site, admission) || QDELETED(P) || P != well_fitting() || civic_filter_remaining > 0)
		return
	if (QDELETED(C) || QDELETED(F) || !((C == H.get_active_hand() && F == H.get_inactive_hand()) || (F == H.get_active_hand() && C == H.get_inactive_hand())) || !C.can_use(1) || !F.can_use(1))
		return
	if (!H.knows_recipe_node("germ_theory") && !H.knows_recipe_node("municipal_water"))
		return
	C.use(1, H)
	F.use(1, H)
	civic_filter_remaining = H.knows_recipe_node("municipal_water") ? CIVIC_WELL_PUBLISHED_VOLUME : CIVIC_WELL_PROTOTYPE_VOLUME
	civic_note(H, CIVIC_WELL_BUILD, "deed:municipal_filter", "municipal_water", 1)
	to_chat(H, SPAN_NOTICE("The pump has fresh filter media. It reduces fecal fouling in drawn water only; it cannot remove salt, metals or radiation."))

// ---- taking a well apart -----------------------------------------------------------
// A fitting comes off first, then the lining is broken up. A dug shaft is left as
// a bare waterhole a shovel can fill in; a well over a spring leaves its puddle.

/// Returns TRUE when the dug sink is lined. Never by default.
/obj/structure/sink/proc/dug_lined()
	return FALSE

/obj/structure/sink/well/dug_lined()
	return TRUE

// What is got back, about half of what went in.
/// Returns the materials recovered when the well lining is broken.
/obj/structure/sink/well/proc/well_salvage()
	return list(/obj/item/stack/material/stone = 3)

/obj/structure/sink/well/sandstone/well_salvage()
	return list(/obj/item/stack/material/sandstone = 3)

/obj/structure/sink/well/marble/well_salvage()
	return list(/obj/item/stack/material/marble = 3)

/obj/structure/sink/well/timber/well_salvage()
	return list(/obj/item/stack/material/wood = 2)

/// Drops each item path in the salvage list, with its amount, on turf T.
/proc/well_drop_salvage(turf/T, list/salvage)
	for (var/path in salvage)
		new path(T, salvage[path])

// The lining comes out. Unlined sides only stand so deep, so the rest caves in.
/// Breaks the well lining, dropping salvage when salvage is set.
/obj/structure/sink/well/proc/well_break_lining(salvage = TRUE)
	var/turf/T = get_turf(src)
	if (!T)
		qdel(src)
		return null
	if (salvage)
		well_drop_salvage(T, well_salvage())
	var/obj/structure/sink/puddle/left
	if (dug_depth)
		dug_settle()
		left = new /obj/structure/sink/puddle/waterhole(T)
		left.dug_depth = min(dug_depth, WELL_DEPTH_UNLINED)
		left.dry = dry
		left.dug_settle()
		left.volume = min(volume, left.volume)
		left.update_icon()
	else
		// The spring under an old well keeps the season's dryness.
		left = new /obj/structure/sink/puddle(T)
		left.dry = dry
		left.update_icon()
	qdel(src)
	return left

/// Has user take off the well's fitting or break its lining.
/obj/structure/sink/well/proc/well_break(mob/living/user)
	if (!istype(user))
		return
	var/obj/structure/well_fitting/F = well_fitting()
	if (F)
		user.visible_message(SPAN_WARNING("[user] starts taking \the [F] off \the [src]."), SPAN_NOTICE("You start taking \the [F] off \the [src]."))
		playsound(src, 'sound/effects/woodhit.ogg', 100, TRUE)
		if (!do_after(user, WELL_UNFIT_TIME, src) || QDELETED(src) || QDELETED(F))
			return
		to_chat(user, SPAN_NOTICE("You take \the [F] down."))
		F.unfit()
		return
	if (WWinput(user, "Break up the lining of \the [src]?[dug_depth ? "" : " The spring under it will be left as a puddle."]", "Well", "Cancel", list("Break it up", "Cancel")) != "Break it up")
		return
	if (QDELETED(src) || !user.Adjacent(src) || well_fitting())
		return
	user.visible_message(SPAN_DANGER("[user] starts breaking up the lining of \the [src]!"), SPAN_NOTICE("You start breaking up the lining of \the [src]."), SPAN_NOTICE("You hear hammering nearby."))
	playsound(src, 'sound/effects/woodhit.ogg', 100, TRUE)
	if (!do_after(user, WELL_BREAK_TIME, src) || QDELETED(src) || well_fitting())
		return
	log_game("[key_name(user)] broke up [src] at [x],[y],[z].")
	var/obj/structure/sink/left = well_break_lining()
	to_chat(user, SPAN_NOTICE("You break up the lining. [istype(left, /obj/structure/sink/puddle/waterhole) ? "A bare hole is left: a shovel will fill it in." : "The spring is left as a puddle."]"))

/// Removes this fitting from the well and drops its salvage.
/obj/structure/well_fitting/proc/unfit()
	well_drop_salvage(get_turf(src), salvage)
	qdel(src)

// A blast close by fills the shaft; one further off shakes the lining out.
/obj/structure/sink/well/ex_act(severity)
	if (severity <= 1)
		qdel(src)
	else if (severity <= 2 && prob(50))
		well_break_lining(FALSE)

/obj/structure/sink/puddle/waterhole/ex_act(severity)
	if (severity <= 2)
		qdel(src)

// ---- fittings --------------------------------------------------------------------

// The windlass or pump over this water, or null.
/// Returns the fitting on this sink, or null.
/obj/structure/sink/proc/well_fitting()
	return null

/obj/structure/sink/well/well_fitting()
	return storey_locate(/obj/structure/well_fitting, loc, src)

/obj/structure/sink/well
	var/tmp/obj/structure/sink/well/well_reline_receiver

/obj/structure/sink/well/Destroy()
	var/turf/old_runoff_site = well_drain_dir ? get_turf(src) : null
	var/obj/structure/well_fitting/retained
	if (!QDELETED(well_reline_receiver) && well_reline_receiver != src && well_reline_receiver.dug_depth && well_reline_receiver.loc == loc && isturf(loc))
		retained = well_fitting()
	SET_WEAK(well_reline_receiver, null)
	for (var/obj/structure/well_fitting/F in storey_contents(loc, src))
		if (F != retained)
			qdel(F)
	. = ..()
	if (old_runoff_site)
		sewer_update_around(old_runoff_site)

/obj/structure/well_fitting
	icon = 'icons/obj/wells.dmi'
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	layer = 3.05
	not_movable = TRUE
	not_disassemblable = TRUE
	var/draw_time = WELL_WINDLASS_TIME
	var/use_state = null
	var/draw_text = "wind a full pail up"
	var/list/salvage = list(/obj/item/stack/material/wood = 2, /obj/item/stack/material/rope = 1)

/// Returns the well this fitting is on, or null.
/obj/structure/well_fitting/proc/well()
	return storey_locate(/obj/structure/sink/well, loc, src)

// A newer fitting takes the place of the one on the well.
/obj/structure/well_fitting/on_runtime_spawn()
	..()
	for (var/obj/structure/well_fitting/F in storey_contents(loc, src))
		if (F != src)
			qdel(F)

/obj/structure/well_fitting/attack_hand(mob/user)
	var/obj/structure/sink/well/W = well()
	if (W)
		return W.attack_hand(user)
	return ..()

/obj/structure/well_fitting/attackby(obj/item/O, mob/user)
	var/obj/structure/sink/well/W = well()
	if (W)
		return W.attackby(O, user)
	return ..()

// Units a container takes in one drawing: all it has room for.
/// Returns how much water container RG can draw from well W.
/obj/structure/well_fitting/proc/draw_amount(obj/structure/sink/well/W, obj/item/weapon/reagent_containers/RG)
	return max(0, min(RG.volume - RG.reagents.total_volume, W.volume))

// Fill RG from the well in one go, foul water and all. Returns the units drawn.
/// Draws water from well W into container RG for the operator. Returns the amount drawn.
/obj/structure/well_fitting/proc/draw_into(obj/structure/sink/well/W, obj/item/weapon/reagent_containers/RG, mob/living/human/operator = null)
	if (W.well_cover_closed && !istype(src, /obj/structure/well_fitting/pump))
		return 0
	W.dug_settle()
	if (W.heat_dried())
		return 0
	var/amount = draw_amount(W, RG)
	if (amount <= 0)
		return 0
	if (W.has_nearby_fecal_waste())
		W.dirty = TRUE
	W.flood_foul()
	var/watertype = W.radiation > 0 ? "irradiated_water" : "water"
	var/treated = 0
	var/empty_vessel = RG.reagents.total_volume <= 0
	if (W.dirty && watertype == "water" && istype(src, /obj/structure/well_fitting/pump) && W.civic_well_available())
		treated = clamp(W.civic_filter_remaining, 0, amount)
		W.civic_filter_remaining -= treated
	// A deep well over a salt bed draws brine (salt_ground.dm).
	var/brine_salt = W.brine_fill(RG, amount)
	if (W.dirty)
		var/germs = (amount - treated) * 0.05 + treated * 0.01
		RG.reagents.add_reagent("cholera", germs)
		RG.note_food_toxin("unboiled water from a dirty [W.name] (fecal waste nearby) at ([W.x],[W.y],[W.z])")
		RG.reagents.add_reagent(watertype, amount - germs - brine_salt)
	else
		RG.reagents.add_reagent(watertype, amount - brine_salt)
	W.volume -= amount
	W.sink_wake()
	W.update_icon()
	if (treated > 0 && operator)
		to_chat(operator, SPAN_NOTICE("The filter reduces fecal fouling in [round(treated, 0.1)] units of the draw. Boil the water before drinking."))
		if (empty_vessel && treated >= CIVIC_WELL_MIN_TRIAL && treated == amount && W.civic_well_surveyed && !W.well_cleanup_source())
			W.civic_note(operator, CIVIC_WELL_TRIAL, "deed:municipal_trial", "municipal_water", 0.5)
	return amount

// Drawing with an open container. Returns TRUE when the fitting dealt with it.
/// Draws water from well W into item O for user. Returns TRUE when handled.
/obj/structure/well_fitting/proc/draw(obj/structure/sink/well/W, obj/item/O, mob/user)
	var/obj/item/weapon/reagent_containers/RG = O
	if (!istype(RG) || !RG.is_open_container() || !RG.reagents)
		return FALSE
	if (!machine_hand_work(src, user, 0.25)) // machine_upkeep.dm: a worn-out windlass shaft
		return TRUE
	W.dug_settle()
	W.update_icon()
	if (W.heat_dried() || W.volume <= 0)
		to_chat(user, SPAN_WARNING("\The [W] is dry!"))
		return TRUE
	if (RG.reagents.total_volume >= RG.volume)
		to_chat(user, SPAN_WARNING("\The [RG] is full."))
		return TRUE
	if (use_state)
		flick(use_state, src)
	var/datum/admission = persistence_admission_identity
	var/turf/site = W.loc
	if (!do_after(user, draw_time, W, check_for_repeats = FALSE) || persistence_admission_changed(admission) || QDELETED(src) || QDELETED(W) || QDELETED(RG))
		return TRUE
	if (!W.Adjacent(user))
		to_chat(user, SPAN_WARNING("You can no longer reach \the [W]."))
		return TRUE
	if (W.well_cover_closed && !istype(src, /obj/structure/well_fitting/pump))
		W.well_open_mouth(user)
		return TRUE
	if (W.loc != site || W.well_fitting() != src || !RG.is_open_container() || !RG.reagents)
		return TRUE
	var/mob/living/human/H = user
	var/mob/living/human/operator = null
	if (W.civic_well_context(H, site, admission) && (RG == H.get_active_hand() || RG == H.get_inactive_hand()))
		operator = H
	if (draw_into(W, RG, operator))
		user.visible_message(SPAN_NOTICE("[user] fills \the [RG] at \the [W]."), SPAN_NOTICE("You [draw_text] and fill \the [RG]."))
		playsound(W.loc, 'sound/effects/watersplash.ogg', 100, TRUE)
	else
		to_chat(user, SPAN_WARNING("\The [W] is dry!"))
	return TRUE

/obj/structure/well_fitting/windlass
	name = "well windlass"
	desc = "A roller on two posts over the well, with a rope and a pail. Winding it brings up a full pail from any depth."
	icon_state = "fit_windlass"
	use_state = "fit_windlass_use"

/obj/structure/well_fitting/pump
	name = "well pump"
	desc = "A cast iron hand pump bolted to a plank cover over the well. A few strokes of the handle fill a bucket."
	icon_state = "fit_pump"
	use_state = "fit_pump_use"
	draw_time = WELL_PUMP_TIME
	draw_text = "work the handle"
	salvage = list(/obj/item/stack/material/iron = 3)

// Fittings go on a lined well and nowhere else.
/datum/craft_guard/well_fitting
	order = 75
	after_wait = TRUE

/datum/craft_guard/well_fitting/refusal(mob/living/human/H, datum/stack_recipe/R, phase)
	if (!ispath(R.result_type, /obj/structure/well_fitting))
		return null
	if (storey_locate(/obj/structure/sink/well, get_turf(H), H))
		return null
	return phase == CRAFT_GUARD_START ? "<span class='warning'>Build this standing on a lined well.</span>" : ""

#undef WELL_TABLE_BASE
#undef WELL_TABLE_SLOPE
#undef WELL_TABLE_MIN
#undef WELL_DRY_SPELL
#undef WELL_DEPTH_UNLINED
#undef WELL_DEPTH_TIMBER
#undef WELL_DEPTH_STONE
#undef WELL_VOLUME_PER_LEVEL
#undef WELL_VOLUME_MAX
#undef WELL_RECHARGE_PER_LEVEL
#undef WELL_RECHARGE_LEVELS
#undef WELL_HAND_REACH
#undef WELL_HAUL_TIME
#undef WELL_DRINK_VOLUME
#undef WELL_DIG_TIME
#undef WELL_DIG_TIME_PER_SPIT
#undef WELL_WINDLASS_TIME
#undef WELL_PUMP_TIME

#undef CIVIC_WELL_SURVEY
#undef CIVIC_WELL_BUILD
#undef CIVIC_WELL_TRIAL
#undef CIVIC_WELL_PROTOTYPE_VOLUME
#undef CIVIC_WELL_PUBLISHED_VOLUME
#undef CIVIC_WELL_MIN_TRIAL
