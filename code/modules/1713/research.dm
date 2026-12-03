//////////////////////////////////////////////////////////////////
//  Research books  //////////////////////////////////////////////
//////////////////////////////////////////////////////////////////

// Return the original pool so research from a book or bookcase is credited in place.
/// Returns the research datum of the named civilization, or null if none matches.
/obj/map_metadata/proc/named_civilization_research(civilization)
	if (civilization == civname_a)
		return civa_research
	if (civilization == civname_b)
		return civb_research
	if (civilization == civname_c)
		return civc_research
	if (civilization == civname_d)
		return civd_research
	if (civilization == civname_e)
		return cive_research
	if (civilization == civname_f)
		return civf_research
	return null

// Returns the faction research slot for a legacy research-book subject.
/proc/research_book_track(subject)
	if (subject == "industry" || subject == "philosophy")
		return 1
	if (subject == "gunpowder" || subject == "fencing" || subject == "archery")
		return 2
	if (subject == "medicine" || subject == "anatomy")
		return 3
	return null

//TO DO: Split research book items to diiferent items
/obj/item/weapon/book/research
	name = "blank scroll"
	icon_state = "scroll0"
	title = "Blank Scroll"
	desc = "A blank parchement scroll."
	var/list/completed = list()
	var/k_class = "none"
	var/k_level = 0
	var/styleb = "scroll"
	unique = TRUE

/obj/item/weapon/book/research/examine(mob/user)
	return

// completed holds the author first, then each reader, as text rather than mob
// references: a saved book kept readers who were on another level or logged
// off as nulls, so its author could study their own book after a load.
/// Returns an id text identifying the mob M as a book reader.
/proc/research_book_reader_id(mob/M)
	if (!M)
		return ""
	return "[M.ckey]|[M.real_name]"

/// Returns TRUE when mob M has already read this research book.
/obj/item/weapon/book/research/proc/has_read(mob/M)
	return (research_book_reader_id(M) in completed) || (M in completed)

/obj/item/weapon/book/research/after_load()
	..()
	if (!islist(completed))
		completed = list()
		return
	for (var/i in 1 to completed.len)
		var/entry = completed[i]
		if (ismob(entry))
			completed[i] = research_book_reader_id(entry)
		else if (!istext(entry))
			completed[i] = ""

/obj/item/weapon/book/research/New()
	..()
	if (map.ordinal_age >= 3)
		name = "blank research book"
		icon_state = "research0"
		title = "Blank Book"
		desc = "A blank scientific book."
		styleb = "book"
	else if (map.ordinal_age == 0)
		name = "blank slate"
		icon_state = "research_rock0"
		title = "Blank Slate"
		desc = "A blank slate, where you can carve scientific information."
		styleb = "research_rock"

/obj/item/weapon/book/research/attack_self(var/mob/living/human/user as mob)
	if (!completed.len)
		if (!ishuman(user) || !map)
			return
		var/list/subjects = list(
			picker_option("Industry", "Write about woodcutting, mining, furniture, or construction.", src, list("Crafting")),
			picker_option("Anatomy", "Write about the human body, athletics, or building muscle.", src, list("Strength", "Dexterity")),
			picker_option("Fencing", "Write about swordfighting and other bladed weapons.", src, list("Swords")),
			picker_option("Archery", "Write about bows, accuracy, and the physics of archery.", src, list("Bows")))
		if (map.ordinal_age >= 3)
			subjects += list(picker_option("Gunpowder", "Write about firearms and gunpowder weapons.", src, list("Pistols", "Rifles")))
		subjects += list(
			picker_option("Medicine", "Write about diseases, remedies, or surgery.", src, list("Medical")),
			picker_option("Philosophy", "Write about rhetoric, ethics, religion, or politics.", src, list("Philosophy")))
		var/choice = pick_option(user, "Which subject do you wish to write about?", "Scientific [name] production", subjects)
		if (!choice || QDELETED(src) || QDELETED(user) || user.incapacitated() || user.restrained() || loc != user || user.get_active_hand() != src || completed.len || !map)
			return
		if (choice == "Gunpowder" && map.ordinal_age < 3)
			return
		var/modif = 1
		if (user.religious_clergy == "Monks")
			modif += 0.3
		to_chat(user, "<span class='notice'>You begin to transpose your knowledge to the [name].</span>")
		var/success = FALSE
		switch (choice)
			if ("Industry")
				if (do_after(user, (300*(user.getStatCoeff("crafting")))/modif, src))
					success = TRUE
					k_level = (user.getStatCoeff("crafting"))
					name = pick("Woodcutting Basics, by [user]", "Mining and Industrialization, by [user]", "Furniture: How to Complete a Home, by [user]", "Building and Construction Basics, by [user]")
			if ("Anatomy")
				if (do_after(user, (300*((user.getStatCoeff("dexterity")+user.getStatCoeff("strength"))))/modif, src))
					success = TRUE
					k_level = ((user.getStatCoeff("dexterity")+user.getStatCoeff("strength")))
					name = pick("Human Body Limits, by [user]", "Increasing Muscular Mass, by [user]", "Complete Guide to Human Anatomy, by [user]", "Athletics Guide, by [user]")
			if ("Fencing")
				if (do_after(user, (300*(user.getStatCoeff("swords")))/modif, src))
					success = TRUE
					k_level = (user.getStatCoeff("swords"))
					name = pick("Swords & Swordfighting, by [user]", "Fencing: The Human Art, by [user]", "Introduction to Swordfighting, by [user]", "From Spears to Pikes, by [user]")
			if ("Archery")
				if (do_after(user, (300*(user.getStatCoeff("bows")))/modif, src))
					success = TRUE
					k_level = (user.getStatCoeff("bows"))
					name = pick("Bows & Longbows, by [user]", "On Archery Physics, by [user]", "Archery and Accuracy, by [user]", "The Archer's Guide, by [user]")
			if ("Gunpowder")
				if (do_after(user, (300*((user.getStatCoeff("pistol")+user.getStatCoeff("rifle"))))/modif, src))
					success = TRUE
					k_level = ((user.getStatCoeff("pistol")+user.getStatCoeff("rifle")))
					name = pick("Muskets and Pistols: The Complete Guide, by [user]", "Gun Rifling, by [user]", "Cannons, Muskets & Blunderbusses, by [user]", "The Soldiers Companion, by [user]")
			if ("Medicine")
				if (do_after(user, (300*(user.getStatCoeff("medical")))/modif, src))
					success = TRUE
					k_level = (user.getStatCoeff("medical"))
					name = pick("Diseases of the Blood, by [user]", "Religion & Cures, by [user]", "Surgery Guide, by [user]", "Amputation: A Beginners Guide, by [user]")
			if ("Philosophy")
				if (do_after(user, (300*(user.getStatCoeff("philosophy")))/modif, src))
					success = TRUE
					k_level = (user.getStatCoeff("philosophy"))
					name = pick("Discourse Rethoric, by [user]", "Metaphysics of Religion, by [user]", "Politics, by [user]", "Human Ethics, by [user]")
			else 
				return
		if (success)
			k_class = lowertext(choice)
			switch (choice)
				if ("Industry") 
					choice = "crafting"
				if ("Anatomy")
					choice = "strength and dexterity"
				if ("Fencing")
					choice = "swords"
				if ("Gunpowder")
					choice = "gunpowder weapons"
				else
					choice = k_class
			user.adaptStat("philosophy", 1)
			author = "[user]"
			completed += research_book_reader_id(user)
			icon_state = "[styleb]1"
			desc = "A scientific [replacetext(styleb,"research_rock","slate")], with knowledge in [choice]."
			to_chat(user, "<span class='notice'>You finish the [name].</span>")
			update_icon()
	else
		if (completed[1] == user || completed[1] == research_book_reader_id(user))
			to_chat(user, "<span class='warning'>This book was written by you! You will not learn anything from reading it.</span>")
			return
		if (has_read(user))
			to_chat(user, "<span class='warning'>You have already read this book and it is unlikely that it will bring you new knowledge.</span>")
			return
		var/choice = player_input(usr, "This is a book by [author] on [k_class]. Do you want to study it?", null, null, "anything", list("Yes", "No"), FALSE)
		if (choice == "No")
			return
		var/modif = 1
		if (user.religious_clergy == "Monks")
			modif += 0.3
		to_chat(user, "<span class='notice'>You begin reading the [name] attently...</span>")
		if (do_after(user, (600*k_level)/modif, src))
			to_chat(user, "<span class='notice'>You finish studying the [name]. You feel smarter already.</span>")
			if (k_class == "industry")
				user.adaptStat("crafting", (16*k_level)/modif)
			if (k_class == "medicine")
				user.adaptStat("medical", (16*k_level)/modif)
			if (k_class == "archery")
				user.adaptStat("bows", (16*k_level)/modif)
			if (k_class == "fencing")
				user.adaptStat("swords", (16*k_level)/modif)
			if (k_class == "anatomy")
				user.adaptStat("strength", (8*k_level)/modif)
				user.adaptStat("dexterity", (8*k_level)/modif)
			if (k_class == "gunpowder")
				user.adaptStat("pistol", (8*k_level)/modif)
				user.adaptStat("rifle", (8*k_level)/modif)
			if (k_class == "philosophy")
				user.adaptStat("philosophy", (16*k_level)/modif)
			completed += research_book_reader_id(user)

//////////////////////////////////////////////////////////////////
//  Research kit  ////////////////////////////////////////////////
//////////////////////////////////////////////////////////////////
/obj/item/weapon/researchkit
	name = "research kit"
	icon_state = "scrolls1"
	icon = 'icons/obj/library.dmi'
	desc = "A set of instruments used to study ancient knowledge."
	weight = 1.0
	flammable = TRUE

/obj/item/weapon/researchkit/New()
	..()
	icon_state = "scrolls[map.ordinal_age]"

/obj/item/weapon/researchkit/update_icon()
	..()
	icon_state = "scrolls[map.ordinal_age]"

/obj/item/weapon/book/research/attackby(obj/O as obj, mob/living/human/user as mob)
	if (istype(O, /obj/item/weapon/researchkit))
		if (!map.civilizations || map.tribes)
			return
		if (!completed.len)
			to_chat(user, "The book is blank.")
			return
		if (user.original_job_title == "Nomad")
			if (map.age1_done == FALSE)
				if (map.research_time() < 36000 && ( (map.custom_civs[user.civilization][1] >= 19) || (map.custom_civs[user.civilization][2] >= 19) || (map.custom_civs[user.civilization][3] >= 19)) )
					to_chat(user, "You are too advanced in one of these research types or are too fast. You can research again in [(36000-map.research_time())/600] minutes.")
					return
			else if (map.age1_done == TRUE && map.age2_done == FALSE)
				if (map.research_time() < map.age2_timer && ( (map.custom_civs[user.civilization][1] >= map.age1_top) || (map.custom_civs[user.civilization][2] >= map.age1_top) || (map.custom_civs[user.civilization][3] >= map.age1_top)) )
					to_chat(user, "You are too advanced in one of these research types or are too fast. You can research again in [(map.age2_timer-map.research_time())/600] minutes.")
					return
			if (map.age2_done == TRUE && map.age3_done == FALSE)
				if (map.research_time() < map.age3_timer && ( (map.custom_civs[user.civilization][1] >= map.age2_top) || (map.custom_civs[user.civilization][2] >= map.age2_top) || (map.custom_civs[user.civilization][3] >= map.age2_top)) )
					to_chat(user, "You are too advanced in one of these research types or are too fast. You can research again in [(map.age3_timer-map.research_time())/600] minutes.")
					return
			if (map.age3_done == TRUE && map.age4_done == FALSE)
				if (map.research_time() < map.age4_timer && ( (map.custom_civs[user.civilization][1] >= map.age3_top) || (map.custom_civs[user.civilization][2] >= map.age3_top) || (map.custom_civs[user.civilization][3] >= map.age3_top)) )
					to_chat(user, "You are too advanced in one of these research types or are too fast. You can research again in [(map.age4_timer-map.research_time())/600] minutes.")
					return
			if (map.age4_done == TRUE && map.age5_done == FALSE)
				if (map.research_time() < map.age5_timer && ( (map.custom_civs[user.civilization][1] >= map.age4_top) || (map.custom_civs[user.civilization][2] >= map.age4_top) || (map.custom_civs[user.civilization][3] >= map.age4_top)) )
					to_chat(user, "You are too advanced in one of these research types or are too fast. You can research again in [(map.age5_timer-map.research_time())/600] minutes.")
					return

		var/current_tribesmen = 0
		var/studytime = 150*k_level
		var/modif = 1
		if (user.religious_clergy == "Monks")
			modif += 0.3

		var/displaytime = convert_to_textminute(studytime)
		to_chat(user, "Studying this document... This will take [displaytime] to finish.")
		if (do_after(user,(studytime/user.getStatCoeff("philosophy"))/modif,src))

			var/research_track = research_book_track(k_class)
			if (user.civilization != null && user.civilization != "none")
				if (alive_civilians.len <= 12)
					current_tribesmen = alive_civilians.len
				else if (alive_civilians.len > 12 && alive_civilians.len <= 30)
					current_tribesmen = alive_civilians.len/2
				else
					current_tribesmen = alive_civilians.len/min(2+((alive_civilians.len-30)*0.1),5)
				if (research_track)
					map.custom_civs[user.civilization][research_track] += k_level/current_tribesmen
			else
				to_chat(user, "You don't belong to any faction.")
				return

			var/list/named_research = map.named_civilization_research(user.civilization)
			if (!isnull(named_research))
				current_tribesmen = (alive_civilians.len/map.availablefactions.len)
				if (research_track)
					named_research[research_track] += k_level/current_tribesmen

			to_chat(user, "You finish studying this document. The knowledge gained will be useful in the development of our society.")
			user.adaptStat("philosophy", 1*k_level*modif)
	else
		..()
