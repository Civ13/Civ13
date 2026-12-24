// Learning from paper and pictures: skill books in five volumes, recipe books,
// light reading, television lessons and tapes.
//
// A volume covers two levels of its skill. Once read, everything done at those
// levels teaches several times as much; it gives no skill by itself. Reading
// needs light and time, and goes on where it was left, from any copy.

/// Seconds to read a volume of a skill book.
#define VOLUME_TIME 150
/// How much more is learned at the levels a read volume covers, for volumes 1 to 5.
#define VOLUME_HELP list(2, 2.5, 3, 3.5, 4)
/// Game days the television stations go on.
#define STATIONS_DAYS 9

/// Skills somebody wrote five volumes about -> their titles.
/proc/outbreak_book_skills()
	var/static/list/titles = list(
		"crafting" = "Things You Can Make Yourself",
		"carpentry" = "The Weekend Carpenter",
		"mechanics" = "Under the Hood",
		"electrical" = "Wires and Switches",
		"tailoring" = "A Stitch in Time",
		"medical" = "First Aid at Home",
		"farming" = "The Kitchen Garden",
		"hunting" = "Woods and Water",
		"upkeep" = "Care of Tools and Blades")
	return titles

/// Returns the names of the recipe books: title -> list(research node, words).
/proc/outbreak_recipe_books()
	var/static/list/books = list(
		"Everyday Dressmaking" = list("tailoring", "how clothes are cut and sewn"),
		"Ready to Wear: Patterns" = list("ready_made", "how modern clothes are made"),
		"Hats, Gloves and Belts" = list("haberdashery", "how hats, gloves and belts are made"),
		"The Re-enactor's Handbook: Mail and Plate" = list("mail_plate", "how mail and plate armour are made"),
		"Helmets and Body Shields" = list("trench_warfare", "how helmets and body shields are made"),
		"Fitting Ballistic Panels" = list("modern_armor", "how aramid vests are made"),
		"Generators: Care and Connection" = list(null, "how a generator is connected to a house"),
		"Repair Manual: Everyday Cars" = list(null, "how the engine of an everyday car is mended"),
		"Repair Manual: Vans and Trucks" = list(null, "how the engine of a van or a truck is mended"),
		"Repair Manual: Sports Cars" = list(null, "how the engine of a sports car is mended"),
		"The Home Gunsmith" = list(null, "how guns are put together at a bench"))
	return books

/obj/item/outbreak_book
	name = "book"
	desc = "A paperback."
	icon = 'icons/obj/library.dmi'
	icon_state = "book"
	w_class = ITEM_SIZE_SMALL
	flammable = TRUE
	force = 2
	attack_verb = list("bashed", "whacked")

/// Sits H down to read for seconds of work under key, going on where they were. Returns TRUE when they finished it.
/obj/item/outbreak_book/proc/read_through(mob/living/human/H, key, seconds)
	var/datum/outbreak_survivor/S = H.survivor
	var/done = S.books[key] || 0
	if (S.has("Fast reader"))
		seconds *= 0.7
	else if (S.has("Slow reader"))
		seconds *= 1.35
	var/left = seconds * (1 - done)
	to_chat(H, SPAN_NOTICE(done ? "You go on where you left off in [src], [round(done * 100)]% of the way through. It takes about [outbreak_duration(left)]." : "You start on [src]. It takes about [outbreak_duration(left)]."))
	var/started = world.time
	var/finished = do_reading(H, left * 10, src)
	var/spent = min(left, (world.time - started) / 10)
	S.boredom = max(0, S.boredom - spent / 3)
	S.books[key] = finished ? 1 : min(0.99, done + spent / seconds)
	if (!finished)
		to_chat(H, SPAN_NOTICE("You put [src] down, [round(S.books[key] * 100)]% of the way through."))
	return finished

/// Returns seconds as words.
/proc/outbreak_duration(seconds)
	return seconds < 75 ? "a minute" : "[round(seconds / 60 + 0.5)] minutes"

/// Returns why H cannot read this, or null.
/obj/item/outbreak_book/proc/reading_problem(mob/living/human/H)
	if (!istype(H) || !H.survivor)
		return "You leaf through it. There is nothing in it for you."
	if (H.survivor.has("Cannot read"))
		return "You never learned to read."
	if (H.survivor.panic >= 40)
		return "You cannot keep your mind on it now."
	return H.reading_light_problem()

/obj/item/outbreak_book/attack_self(mob/user)
	var/problem = reading_problem(user)
	if (problem)
		to_chat(user, SPAN_WARNING(problem))
		return
	read_by(user)

/// H reads it, having the light and the calm to.
/obj/item/outbreak_book/proc/read_by(mob/living/human/H)
	return

// ---------------------------------------------------------------- skill books

/obj/item/outbreak_book/skill
	/// Skill and volume, 1 to 5. Picked when it is made, the early volumes more often.
	var/skill = null
	var/volume = 0

/obj/item/outbreak_book/skill/New(newloc, about, number)
	skill = about
	volume = number || 0
	..(newloc)

/obj/item/outbreak_book/skill/on_runtime_spawn()
	..()
	skill = skill || pick(outbreak_book_skills())
	volume = volume || text2num(pickweight(list("1" = 10, "2" = 8, "3" = 5, "4" = 3, "5" = 2)))
	put_title()

/obj/item/outbreak_book/skill/after_load()
	. = ..()
	put_title()

/// Puts the title of its skill and volume on it.
/obj/item/outbreak_book/skill/proc/put_title()
	name = "[outbreak_book_skills()[skill] || "Untitled"], volume [volume]"
	desc = "A manual on [lowertext(outbreak_skills()[skill]?[1])], for people of level [volume * 2 - 2] to [volume * 2]. Whoever has read it learns [VOLUME_HELP[volume]] times as fast by doing, at those levels."
	icon_state = "book[volume + 1]"

/obj/item/outbreak_book/skill/read_by(mob/living/human/H)
	var/key = "[skill][volume]"
	if (H.survivor.books[key] >= 1)
		to_chat(H, SPAN_NOTICE("You have read this one."))
		return
	if (H.outbreak_level(skill) < volume * 2 - 2)
		to_chat(H, SPAN_WARNING("This is beyond you still. Read the volumes before it, or practise more."))
		return
	if (read_through(H, key, VOLUME_TIME + 30 * volume))
		to_chat(H, SPAN_NOTICE("You have finished [src]. You will learn faster by doing now, up to level [volume * 2]."))

/// Returns how much the books this person has read help them learn skill at their level.
/mob/living/human/proc/outbreak_book_help(skill)
	var/volume = min(5, round(outbreak_level(skill) / 2) + 1)
	return survivor.books["[skill][volume]"] >= 1 ? VOLUME_HELP[volume] : 1

// ---------------------------------------------------------------- recipe books

/obj/item/outbreak_book/recipes
	icon_state = "book7"
	/// Title in outbreak_recipe_books().
	var/title = null

/obj/item/outbreak_book/recipes/New(newloc, called)
	title = called
	..(newloc)

/obj/item/outbreak_book/recipes/on_runtime_spawn()
	..()
	title = title || pick(outbreak_recipe_books())
	put_title()

/// The repair manual of some sort of car.
/obj/item/outbreak_book/recipes/manual/on_runtime_spawn()
	title = title || outbreak_car_manual(pick(outbreak_car_kinds())[5])
	..()

/obj/item/outbreak_book/recipes/after_load()
	. = ..()
	put_title()

/obj/item/outbreak_book/recipes/proc/put_title()
	name = title
	desc = "It shows [outbreak_recipe_books()[title]?[2]]."

/obj/item/outbreak_book/recipes/read_by(mob/living/human/H)
	var/list/entry = outbreak_recipe_books()[title]
	if (!entry)
		return
	if (H.survivor.books[title] >= 1 || (entry[1] && H.outbreak_knows(entry[1])))
		to_chat(H, SPAN_NOTICE("You know what is in this one."))
		return
	if (read_through(H, title, VOLUME_TIME))
		if (entry[1])
			H.outbreak_teach(entry[1])
		to_chat(H, SPAN_NOTICE("You have finished [src]. You know [entry[2]] now, given the bench and the materials."))

/// Returns TRUE when this person, on an Outbreak world, knows a research node from what they did before, a book or a thing they studied.
/mob/living/human/proc/outbreak_knows(node_id)
	return survivor && islist(known_recipe_nodes) && (node_id in known_recipe_nodes)

/// Teaches them node_id for good.
/mob/living/human/proc/outbreak_teach(node_id)
	if (!survivor || !valid_recipe_node_id(node_id))
		return FALSE
	known_recipe_nodes = clean_recipe_node_ids(known_recipe_nodes)
	known_recipe_nodes |= node_id
	return TRUE

// ---------------------------------------------------------------- light reading

/obj/item/outbreak_book/novel
	icon_state = "book3"
	/// What kind of thing it is, picked when it is made.
	var/number = 0

/obj/item/outbreak_book/novel/on_runtime_spawn()
	..()
	number = rand(1, 12)
	put_title()

/obj/item/outbreak_book/novel/after_load()
	. = ..()
	put_title()

/obj/item/outbreak_book/novel/proc/put_title()
	var/static/list/titles = list("The Lighthouse Keeper's Daughter", "Murder on the Night Bus", "A Winter in the Valley", "Captain Falk and the Glass Moon", "The Last Ferry", "Dust on the Saddle", "Her Brother's Letters", "The Man Who Sold Clocks", "Puzzles for a Long Train Ride", "Thirteen Stories for Dark Evenings", "The Orchard War", "Letters from a Small Harbour")
	name = titles[clamp(number, 1, titles.len)]
	desc = "A novel. It takes the mind off things."

/obj/item/outbreak_book/novel/read_by(mob/living/human/H)
	var/key = "novel[number]"
	var/again = H.survivor.books[key] >= 1
	if (again)
		H.survivor.books[key] = 0
	if (read_through(H, key, 90))
		H.adjust_mood(again ? 3 : 8, "a good book")
		H.survivor.stress = max(0, H.survivor.stress - (again ? 8 : 20))
		to_chat(H, SPAN_NOTICE(again ? "It was better the first time." : "You close the book, and the world comes back."))

// ---------------------------------------------------------------- television

/// What the stations send at each hour of the game day: hour -> list(channel, skill or null, words).
/proc/outbreak_programmes()
	var/static/list/programmes = list(
		"6" = list("the morning news", null, "The newsreader says that everything is under control. They do not look as if they slept."),
		"8" = list("a cooking hour", "farming", "Someone shows how to keep herbs and beans on a balcony."),
		"10" = list("a home workshop", "carpentry", "A man in dungarees builds a shelf, and then a stronger one."),
		"12" = list("a nature film", "hunting", "A quiet voice explains how a fox finds its supper."),
		"14" = list("a sewing circle", "tailoring", "Four people talk and mend trousers at the same time."),
		"16" = list("a car programme", "mechanics", "They take an engine apart and give every piece its name."),
		"18" = list("a hobby hour", "electrical", "A girl builds a radio on a kitchen table."),
		"19" = list("a first aid course", "medical", "A nurse shows how to tie off a wound, slowly, three times."),
		"20" = list("the evening news", null, "The evening news has pictures from a helicopter. Then it has none."),
		"22" = list("an old film", null, "An old film. Nobody in it is afraid of anything."))
	return programmes

/// Returns the hour on the world's clock, 0 to 23.
/proc/outbreak_hour()
	var/list/parts = clock_display_parts(clock_time())
	return parts[1] % 12 + (parts[3] == "PM" ? 12 : 0)

/// Returns the programme on now as list(channel, skill, words, key), or null when the stations are silent.
/datum/outbreak/proc/on_television()
	if (days() >= STATIONS_DAYS)
		return null
	var/hour = outbreak_hour()
	for (var/back in 0 to 1)
		var/list/programme = outbreak_programmes()["[hour - back]"]
		if (programme)
			return programme + "[round(days())]:[hour - back]"
	return null

/// A tape with a recorded programme on it, for any television.
/obj/item/outbreak_tape
	name = "video tape"
	desc = "A recorded programme. Put it into a television that has power."
	icon = 'icons/obj/computers.dmi'
	icon_state = "blacktape"
	w_class = ITEM_SIZE_SMALL
	/// The hour in outbreak_programmes() it was recorded from, as text.
	var/programme = null

/obj/item/outbreak_tape/New(newloc, recorded)
	programme = recorded
	..(newloc)

/obj/item/outbreak_tape/on_runtime_spawn()
	..()
	programme = programme || pick("8", "10", "12", "14", "16", "18", "19", "22")
	put_title()

/obj/item/outbreak_tape/after_load()
	. = ..()
	put_title()

/obj/item/outbreak_tape/proc/put_title()
	var/list/entry = outbreak_programmes()[programme]
	if (entry)
		name = "video tape: [entry[1]]"

/// Lets a survivor turn the television on, or put a tape in it. Returns TRUE when that is what they did.
/obj/structure/TV/proc/outbreak_used(mob/living/human/user, obj/item/outbreak_tape/tape)
	if (!istype(user) || !user.survivor || (tape && !istype(tape)))
		return FALSE
	. = TRUE
	if (!outbreak_powered(src))
		to_chat(user, SPAN_WARNING("The screen stays dark. There is no power."))
		return
	if (tape)
		var/list/recorded = outbreak_programmes()[tape.programme]
		if (recorded)
			outbreak_watch(user, recorded, "tape[tape.programme]")
		return
	var/list/programme = outbreak().on_television()
	if (!programme)
		to_chat(user, SPAN_WARNING(outbreak().days() >= STATIONS_DAYS ? "Nothing but snow on every channel. The stations have gone." : "Only a test picture. There may be something on later."))
		return
	outbreak_watch(user, programme, programme[4])

/// Lets everybody around the television follow programme while viewer stays with it. What has been seen under key teaches nothing twice.
/obj/structure/TV/proc/outbreak_watch(mob/living/human/viewer, list/programme, key)
	if (icon_state == "TV_wn")
		to_chat(viewer, SPAN_NOTICE("Somebody is watching already."))
		return
	icon_state = "TV_wn"
	visible_message(SPAN_NOTICE("[viewer] turns on [src]. It is [programme[1]]."))
	outbreak_noise(src, 7)
	if (do_after(viewer, 30 SECONDS, src) && !QDELETED(src))
		visible_message(SPAN_NOTICE(programme[3]))
		outbreak_noise(src, 7)
		for (var/mob/living/human/H in view(5, src))
			if (!H.survivor || H.stat || H.blinded)
				continue
			H.survivor.boredom = max(0, H.survivor.boredom - 25)
			if (key in H.survivor.watched)
				continue
			H.survivor.watched += key
			if (H.survivor.watched.len > 100)
				H.survivor.watched.Cut(1, 2)
			if (programme[2])
				H.outbreak_lesson(programme[2])
			else
				H.survivor.stress = max(0, H.survivor.stress - 6)
	if (!QDELETED(src))
		icon_state = "TV"

/// A lesson watched: worth a good deal of practice to a beginner, and little to a master.
/mob/living/human/proc/outbreak_lesson(skill)
	var/list/entry = outbreak_skills()[skill]
	if (length(entry) >= 3)
		outbreak_practise(skill, 8)
	else if (islist(stats[skill]) && stats[skill][1] < 190)
		var/value = stats[skill][1] + 5 * min(2, outbreak_learning(skill))
		stats[skill] = list(value, max(stats[skill][2], value))
	to_chat(src, SPAN_NOTICE("You learned something about [lowertext(entry[1])]."))

#undef VOLUME_TIME
#undef VOLUME_HELP
#undef STATIONS_DAYS
