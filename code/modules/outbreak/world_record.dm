// What an Outbreak world is besides its ground: when it began, and whatever
// its systems (the dead, the utilities, the weather) keep. One small file,
// map_saves/outbreak/world.json, written every few minutes and at shutdown.
//
// Days are game days of the shared calendar (two real hours) and go on while
// the server is down, like the calendar and the loot.

#define OUTBREAK_WRITE_EVERY (3 MINUTES)
#define OUTBREAK_RECORD_VERSION 1

/// The running Outbreak world, or null on every other map.
/proc/outbreak()
	var/static/datum/outbreak/world_state
	if (!world_state && streamed_ground && istype(streamed_ground.source, /datum/ground_source/outbreak))
		world_state = new
	return world_state

/datum/outbreak
	should_save = FALSE // write_world() keeps it
	var/folder = "map_saves/outbreak/"
	var/datum/outbreak_settings/settings
	var/datum/outbreak_dead/dead
	/// ground_minute() of its first morning.
	var/began_at
	var/next_write = 0
	/// Set when a file could not be written, so that admins hear of it once.
	var/write_failed = FALSE

/datum/outbreak/New()
	var/obj/map_metadata/nomads/outbreak/place = map
	if (istype(place))
		folder = place.record_folder
		if (place.streamed_fresh)
			fdel(folder)
	var/list/record = read_record("[folder]world.json")
	began_at = record?["began"]
	if (isnull(began_at))
		began_at = ground_minute()
	next_write = world.time + OUTBREAK_WRITE_EVERY
	settings = new
	settings.read(record?["settings"])
	dead = new(src)
	dead.read(record?["dead"])
	if (islist(record?["alarms"]))
		alarms_rung = record["alarms"]
	copter_been = !!record?["copter"]
	if (islist(record?["wars"]))
		wars = record["wars"]

/// Returns how many game days have passed since the world began, with fractions.
/datum/outbreak/proc/days()
	return (ground_minute() - began_at) / GROUND_DAY_MINUTES

/// Returns how many of the dead there are now, as a share of what the seed says.
/datum/outbreak/proc/dead_share()
	return settings.numbers * dead_growth()

/// Writes the world's record. Returns TRUE when the disk took it.
/datum/outbreak/proc/write_world()
	next_write = world.time + OUTBREAK_WRITE_EVERY
	return write_record("[folder]world.json", list(
		"began" = began_at,
		"settings" = settings.record(),
		"dead" = dead.record(),
		"alarms" = alarms_rung,
		"copter" = copter_been,
		"wars" = wars))

/// Writes record to path. The new file is whole before the old one is touched. Returns TRUE when the disk took it.
/datum/outbreak/proc/write_record(path, list/record)
	record["v"] = OUTBREAK_RECORD_VERSION
	fdel("[path].new")
	if (text2file(json_encode(record), "[path].new") && fcopy("[path].new", path))
		fdel("[path].new")
		write_failed = FALSE
		return TRUE
	if (!write_failed)
		write_failed = TRUE
		log_game("Outbreak: [path] could not be written.")
		message_admins("Outbreak: [path] could not be written. The world goes on, but what changed since the last save would be lost.")
	return FALSE

/// Returns the record in path, or null when there is none. A file cut short by a crash has its copy beside it.
/datum/outbreak/proc/read_record(path)
	for (var/name in list(path, "[path].new"))
		if (!fexists(name))
			continue
		var/list/record = null
		try
			record = json_decode(file2text(name))
		catch
			record = null
		if (islist(record) && record["v"] == OUTBREAK_RECORD_VERSION)
			return record
		log_game("Outbreak: [name] cannot be read. It is kept as [name].bad.")
		fcopy(name, "[name].bad")
	return null

/// One pass of the world's own work, every second.
/datum/outbreak/proc/work()
	watch_people()
	dead.work()
	work_infection()
	work_utilities()
	work_alarms()
	work_cars()
	work_foul_air()
	work_condition()
	work_music()
	work_wars()
	work_events()
	work_animals()
	work_signs()
	work_season()
	work_scenario()
	if (world.time > next_write)
		write_world()

/// Writes everything down before a shutdown. Returns how many files the disk refused.
/datum/outbreak/proc/write_all()
	. = write_people()
	if (!write_world())
		.++

/// Runs the Outbreak world. Idle on every other map.
/process/outbreak/setup()
	name = "outbreak"
	schedule_interval = 1 SECOND
	start_delay = 5 SECONDS
	fires_at_gamestates = list(GAME_STATE_PLAYING, GAME_STATE_FINISHED)

/process/outbreak/fire()
	outbreak()?.work()

#undef OUTBREAK_WRITE_EVERY
#undef OUTBREAK_RECORD_VERSION
