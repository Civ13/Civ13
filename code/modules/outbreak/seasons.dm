// The seasons of an Outbreak county. They follow the days of the world, so a
// restart does not begin the year again. A season changes the ground that is
// loaded; ground loaded later is made in the season of the day.

/// Game days in a season: one real day.
#define OUTBREAK_SEASON_DAYS 12

/obj/map_metadata/nomads/outbreak
	season_duration_minutes = OUTBREAK_SEASON_DAYS * 120
	// Its own order of seasons keeps it off the shared calendar, whose year is far shorter.
	season_cycle = list(SEASON_SPRING, SEASON_SUMMER, SEASON_FALL, SEASON_WINTER)

/// work_season() changes the season by the world's days.
/obj/map_metadata/nomads/outbreak/season_schedule_loop()
	return

/// Only loaded ground: a list of every tile of the county would take more memory than the server has.
/obj/map_metadata/nomads/outbreak/season_world_candidates(atom_type, epoch)
	if (!streamed_ground || !ispath(atom_type, /turf))
		return ..()
	. = list()
	var/work = 0
	for (var/key in streamed_ground.squares.Copy())
		var/datum/ground_square/S = streamed_ground.squares[key]
		if (!S?.ready || S.clearing)
			continue
		for (var/turf/T as anything in block(S.left(), S.bottom(), streamed_ground.z, S.left() + GROUND_SQUARE - 1, S.bottom() + GROUND_SQUARE - 1, streamed_ground.z))
			if (istype(T, atom_type))
				. += T
		if (!season_work_pause(epoch, 64 * ++work, TRUE))
			return null

/datum/outbreak
	/// Days the year was along when the world began. Spring begins at 0.
	var/season_from = 0
	var/next_season_try = 0

/// Returns the season of today.
/datum/outbreak/proc/season_now()
	var/list/year = map.season_cycle
	return year[round((days() + season_from) / OUTBREAK_SEASON_DAYS) % year.len + 1]

/// Moves the season on when its days are over. Called every second.
/datum/outbreak/proc/work_season()
	if (season == season_now() || world.time < next_season_try)
		return
	if (!streamed_ground.squares.len)
		season = season_now() // nobody is there to see it change
		return
	if (map.season_busy)
		return
	next_season_try = world.time + 1 MINUTES
	map.seasons(FALSE, TRUE)

/// Dresses a tree of new ground for the season.
/proc/outbreak_season_tree(obj/structure/wild/tree/live_tree/tree)
	if (istype(tree) && (season == SEASON_WINTER || season == SEASON_FALL))
		tree.change_season()

#undef OUTBREAK_SEASON_DAYS
