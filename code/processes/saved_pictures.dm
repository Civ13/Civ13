// Has the pictures that a save writes ready beforehand. BYOND puts a picture the
// game drew itself into a savefile in about 12 ms the first time and at once after
// that. Every limb of every person has one of its own, so with 30 people the
// first save after a start took 4 s longer.
#define SAVED_PICTURES_WATCHED 1
#define SAVED_PICTURES_UNWATCHED 3
#define SAVED_PICTURES_REST 60 SECONDS

/process/saved_pictures
	/// People left to look at in this round.
	var/list/people = list()
	/// Pictures ready since the start, by \ref, and those met in this round.
	var/list/ready = list()
	var/list/met = list()
	var/tmp/savefile/scratch
	var/rests_until = 0

/process/saved_pictures/setup()
	name = "saved pictures"
	schedule_interval = 0.5 SECONDS
	start_delay = 30 SECONDS
	priority = PROCESS_PRIORITY_LOW
	fires_at_gamestates = list(GAME_STATE_PLAYING)

/process/saved_pictures/fire()
	if (!map || !map.persistence || persistence_active_operation || persistence_save_in_progress)
		return
	if (!people.len)
		if (world.time < rests_until)
			return
		people = human_mob_list.Copy()
		ready = met
		met = list()
		scratch = null
		rests_until = world.time + SAVED_PICTURES_REST
	var/left = clients.len ? SAVED_PICTURES_WATCHED : SAVED_PICTURES_UNWATCHED
	while (people.len)
		var/mob/living/human/H = people[people.len]
		if (!QDELETED(H))
			for (var/picture in saved_pictures_of(H))
				if (met["\ref[picture]"])
					continue
				if (!ready["\ref[picture]"])
					if (left-- <= 0)
						return // The same person again next time.
					make_ready(picture)
				met["\ref[picture]"] = TRUE
		people.len--
		PROCESS_TICK_CHECK

/// The pictures in H's saved fields that the game drew itself. One from the
/// game's files has its path as its text, and saves at once.
/proc/saved_pictures_of(mob/living/human/H)
	var/list/found = list(H.icon, H.stand_icon ? H.stand_icon.icon : null)
	for (var/obj/item/organ/external/limb in H.organs)
		found += limb.icon
	. = list()
	for (var/picture in found)
		if (picture && "[picture]" == "")
			. += picture

/process/saved_pictures/proc/make_ready(picture)
	if (!scratch)
		scratch = new_scratch_savefile()
	scratch["v"] << picture
	scratch.ExportText("v")
	scratch.dir.Cut()

/process/saved_pictures/reset_current_list()
	return

#undef SAVED_PICTURES_WATCHED
#undef SAVED_PICTURES_UNWATCHED
#undef SAVED_PICTURES_REST
