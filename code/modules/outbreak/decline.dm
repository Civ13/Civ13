// What the days do to an Outbreak county: the dead grow in number and wander
// back into empty streets, grass comes up through the pavement, and others
// have been through the houses before you. All of it follows from the seed and
// the day, and shows on ground as it loads.

/// Game days until the dead are at their most, and until the grass is.
#define DECLINE_DEAD_DAYS 28
#define DECLINE_GRASS_DAYS 60
/// Game days until as many houses as ever will be have been gone through.
#define DECLINE_LOOTED_DAYS 45
/// Game days until the dead look as far gone as they ever will.
#define DECLINE_ROT_DAYS 120
/// How often the dead come back to emptied ground: six game hours.
#define DECLINE_RETURN (30 MINUTES)

// ---------------------------------------------------------------- the dead

/// Returns how much the dead have grown in number by now: 1 at first, the setting growth from day 28 on.
/datum/outbreak/proc/dead_growth()
	return 1 + (settings.growth - 1) * clamp(days() / DECLINE_DEAD_DAYS, 0, 1)

/// Returns how far gone the dead look by now, from 0 when the world begins to 1.
/datum/outbreak/proc/rot()
	return clamp(days() / DECLINE_ROT_DAYS, 0, 1)

/// Returns the colour of dead skin that is rot (0 to 1) gone: grey and green, then dark.
/proc/outbreak_rot_colour(rot)
	return rgb(round(255 - 130 * rot), round(255 - 112 * rot), round(255 - 160 * rot))

/// Returns the colour the dirt of all that time gives light cloth.
/proc/outbreak_dirt_colour(rot)
	return rgb(round(200 - 80 * rot), round(191 - 85 * rot), round(176 - 90 * rot))

/datum/outbreak_dead
	var/next_return = 0
	/// "cx,cy" -> TRUE for the squares homes stand on, worked out again every ten seconds.
	var/list/home_squares = list()
	var/homes_until = 0

/// Refreshes the cached set of squares covered by claimed homes.
/datum/outbreak_dead/proc/refresh_home_squares()
	if (!streamed_ground.homes.len)
		home_squares = list()
		return
	if (world.time < homes_until)
		return
	homes_until = world.time + 100
	home_squares = list()
	for (var/name in streamed_ground.homes)
		var/datum/ground_home/H = streamed_ground.homes[name]
		for (var/cx in round((H.x1 - 1) / GROUND_SQUARE) to round((H.x2 - 1) / GROUND_SQUARE))
			for (var/cy in round((H.y1 - 1) / GROUND_SQUARE) to round((H.y2 - 1) / GROUND_SQUARE))
				home_squares["[cx],[cy]"] = TRUE

/// Lets a tenth of the missing dead wander back to squares nobody has been near, never into a home.
/datum/outbreak_dead/proc/come_back()
	if (world.time < next_return)
		return
	if (!next_return)
		next_return = world.time + DECLINE_RETURN
		return
	next_return = world.time + DECLINE_RETURN
	if (!world_state.settings.returning)
		return
	if (streamed_ground?.sidecar_open)
		refresh_home_squares()
		var/home_csv = home_squares.len ? jointext(home_squares, ";") : ""
		var/ret_milli = clamp(round(world_state.settings.returning * 250), 0, 1000)
		streamed_ground.sidecar_dead_come_back(ret_milli, rand(1, 16777215), home_csv)
	for (var/key in moved)
		var/missing = -moved[key]
		if (missing <= 0 || streamed_ground.heat_of(key) >= 1 || home_on(key))
			continue
		var/back = missing * world_state.settings.returning / 4
		add_to(moved, key, min(missing, round(back) + prob((back - round(back)) * 100)))

/// Returns TRUE when a claimed home stands on square key.
/datum/outbreak_dead/proc/home_on(key)
	if (!streamed_ground.homes.len)
		return FALSE
	refresh_home_squares()
	return home_squares[key]

// ---------------------------------------------------------------- grass

/datum/ground_source/outbreak
	/// How overgrown the square being made is, from 0 to 1.
	var/wild = 0

/// Notes how old the world is as a square is begun.
/datum/ground_source/outbreak/proc/note_age()
	wild = min(1, (outbreak()?.days() || 0) / DECLINE_GRASS_DAYS)

/// Lets something grow on the open tile T, the more the older the world is.
/datum/ground_source/outbreak/proc/overgrow(turf/T, code)
	if (!wild)
		return
	var/most = 0
	switch (code)
		if (ZC_YARD_GRASS, ZC_PARK)
			most = 260
		if (ZC_VACANT, ZC_YARD_DIRT, ZC_GRAVEL)
			most = 130
		if (ZC_SIDEWALK, ZC_YARD_PAVED, ZC_PARKING, ZC_ALLEY)
			most = 70
		if (ZC_ROAD, ZC_ROAD_CENTER, ZC_ROAD_CENTER_UP)
			most = 35
	var/wx = streamed_ground ? streamed_ground.world_x(T) : T.x
	var/wy = streamed_ground ? streamed_ground.world_y(T) : T.y
	var/roll = ground_hash(seed, wx, wy, 133)
	if (roll % 1000 >= most * wild)
		return
	if (most > 100 && roll % 7 == 0 && wild > 0.4)
		new /obj/structure/wild/bush(T)
	else
		new /obj/structure/wild/tallgrass(T)

// ---------------------------------------------------------------- others were here

/// Returns TRUE when other people have gone through this building by now. Its plan begins at x0, y0.
/datum/ground_source/outbreak/proc/gone_through(datum/zombie_city_building/D, x0, y0)
	if (D.marks & OUTBREAK_HELD)
		return FALSE
	var/share = min(1, (outbreak()?.days() || 0) / DECLINE_LOOTED_DAYS)
	return ground_hash(seed, x0 + D.x1, y0 + D.y1, 134) % 100 < 45 * share

/// Returns TRUE when others have emptied most of the building at x, y.
/datum/ground_source/outbreak/proc/looted_at(x, y)
	var/list/found = building_at(x, y)
	return found && gone_through(found[1], found[2], found[3])

// ---------------------------------------------------------------- gardens

/// Puts crop P somewhere between half grown and ripe.
/proc/outbreak_ripen(obj/structure/farming/plant/P, roll)
	P.stage = 4 + roll % 4
	var/sprite = P.sprite_plant || P.plant
	if (P.stage >= P.readyStageMin)
		P.icon_state = "[sprite]-harvest"
		P.name = "ready [P.plant] plant"
		P.desc = "A ready to harvest [P.plant] plant."
	else
		P.icon_state = "[sprite]-grow[min(P.stage, P.last_growth_sprite)]"
		P.name = "young [P.plant] plant"
		P.desc = "A young [P.plant] plant."

/// Returns the crops of gardens and fields.
/proc/outbreak_crops()
	var/static/list/crops
	if (!crops)
		crops = list(/obj/structure/farming/plant/potato, /obj/structure/farming/plant/cabbage, /obj/structure/farming/plant/carrot, /obj/structure/farming/plant/tomato, /obj/structure/farming/plant/corn, /obj/structure/farming/plant/beans, /obj/structure/farming/plant/pumpkin)
	return crops

/// Digs a small bed with a crop in it from x1, y1, when all of it is lawn.
/datum/zombie_city_generator/block/proc/garden(x1, y1)
	for (var/x in x1 to x1 + 2)
		for (var/y in y1 to y1 + 1)
			if (cell(x, y) != ZC_YARD_GRASS || props[index(x, y)] || no_tree_at(x, y))
				return
	var/crop = outbreak_crops()[rng.between(1, outbreak_crops().len)]
	for (var/x in x1 to x1 + 2)
		for (var/y in y1 to y1 + 1)
			set_cell(x, y, ZC_FIELD)
			if (rng.chance(75))
				set_prop(x, y, crop, FALSE)

/// Leaves what is left of a harvest standing in rows on the field from x1, y1 to x2, y2.
/datum/zombie_city_generator/block/proc/sow(x1, y1, x2, y2)
	var/crop = outbreak_crops()[rng.between(1, outbreak_crops().len)]
	for (var/y = y1, y <= y2, y += 3)
		for (var/x in x1 to x2)
			if (rng.chance(22))
				set_prop(x, y, crop, FALSE)

/// One of the dead walks through what grows on its tile.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/trample_plants()
	var/obj/structure/farming/plant/P = locate() in loc // any storey
	if (P && storey_of(P) == storey_of(src) && prob(12))
		visible_message(SPAN_WARNING("[src] tramples [P]."))
		qdel(P)

// ---------------------------------------------------------------- fire

/mob/living/simple_animal/hostile/human/zombie/walker
	/// world.time until which it burns, or 0.
	var/tmp/burning_until = 0

/// The dead burn without minding, and set light to what they touch.
/mob/living/simple_animal/hostile/human/zombie/walker/IgniteMob()
	if (stat == DEAD || burning_until || !isturf(loc))
		return
	burning_until = world.time + rand(200, 400)
	update_icons()

/mob/living/simple_animal/hostile/human/zombie/walker/ExtinguishMob()
	if (!burning_until)
		return
	burning_until = 0
	update_icons()

/// Burns it for one act. Returns TRUE when it is gone.
/mob/living/simple_animal/hostile/human/zombie/walker/proc/burn()
	if (world.time > burning_until || istype(loc, /turf/floor/beach/water) || weather_storm_strength(sparse_atlas_world_x(src), sparse_atlas_world_y(src)) > 0.4)
		ExtinguishMob()
		return FALSE
	adjustBruteLoss(rand(1, 3))
	if (QDELETED(src) || stat == DEAD)
		return TRUE
	for (var/mob/living/simple_animal/hostile/human/zombie/walker/Z in range(1, src))
		if (!Z.burning_until && prob(4))
			Z.IgniteMob()
	if (prob(3))
		ignite_turf(loc, 6, 5, storey_of(src))
	return FALSE

#undef DECLINE_DEAD_DAYS
#undef DECLINE_GRASS_DAYS
#undef DECLINE_LOOTED_DAYS
#undef DECLINE_ROT_DAYS
#undef DECLINE_RETURN
