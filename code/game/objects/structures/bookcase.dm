/obj/structure/bookcase
	needs_world_init = TRUE
	name = "bookcase"
	icon = 'icons/obj/library.dmi'
	icon_state = "book-0"
	anchored = TRUE
	density = TRUE
	opacity = TRUE
	var/current_research = 0
	var/sum_i = 0
	// Set during a study wait; a second study (a lagged repeat click or another
	// reader) would otherwise re-add the shelf's research to the shared sums.
	var/tmp/studying = FALSE
	var/tmp/fuel_doused = FALSE
	var/sum_m = 0
	var/sum_h = 0
	flammable = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE

/obj/structure/bookcase/initialize()
	for (var/obj/item/I in storey_contents(loc, src))
		if (istype(I, /obj/item/weapon/book))
			I.loc = src
	update_icon()

/obj/structure/bookcase/attack_hand(var/mob/user as mob)
	if (contents.len)
		// Each row is the book itself, so two books with one name stay two choices.
		var/list/rows = list()
		for (var/obj/item/I in contents)
			var/list/details = list()
			var/obj/item/weapon/book/B = I
			if (istype(B))
				if (B.author)
					details += "By [B.author]"
				if (B.title && B.title != B.name)
					details += "Title: [B.title]"
			rows += list(picker_option("[rows.len + 1]. [I.name]", null, I, details, null, I))
		var/obj/item/choice = choose_book(user, rows)
		if (istype(choice) && !QDELETED(choice) && choice.loc == src)
			// The picker may outlast a move. Check reach to the shelf, not its turf.
			if (QDELETED(src) || QDELETED(user) || !user.canmove || user.stat || user.restrained() || !Adjacent(user))
				return
			if (ishuman(user))
				if (!user.put_in_active_hand(choice) && !user.put_in_inactive_hand(choice))
					to_chat(user, SPAN_NOTICE("You need a free hand to take the book."))
					return
			else
				choice.loc = get_turf(src)
			update_icon()

/// Shows the shelf's picker and returns the player's selected item.
/obj/structure/bookcase/proc/choose_book(mob/user, list/rows)
	return pick_option(user, "Which book would you like to remove from the shelf?", "Bookcase", rows)

/obj/structure/bookcase/ex_act(severity)
	switch(severity)
		if (1.0)
			for (var/obj/item/weapon/book/b in contents.Copy())
				b.burn_book(null, "explosion", TRUE)
			qdel(src)
			return
		if (2.0)
			for (var/obj/item/weapon/book/b in contents.Copy())
				if (prob(50)) b.loc = (get_turf(src))
				else b.burn_book(null, "explosion", TRUE)
			qdel(src)
			return
		if (3.0)
			if (prob(50))
				spill_books_and_delete()
			return
		else
	return

/obj/structure/bookcase/fire_act(temperature)
	if (!flammable || QDELETED(src))
		return
	if (prob(27))
		var/turf/T = get_turf(src)
		visible_message("<span class='warning'>\The [src] and the books on it are consumed by fire.</span>")
		for (var/obj/item/weapon/book/B in contents.Copy())
			B.burn_book(null, "bookcase_fire", TRUE)
		for (var/atom/movable/A in contents.Copy())
			A.forceMove(T)
		if (prob(3) && T)
			new /obj/effect/effect/smoke(T)
		qdel(src)

/// Returns the first flammable liquid reagent id in R with at least 5 units, or null.
/proc/bookcase_fuel_reagent(datum/reagents/R)
	if (!R || !islist(R.reagent_list))
		return null
	for (var/datum/reagent/RE in R.reagent_list)
		if (RE.volume < 5)
			continue
		if (istype(RE, /datum/reagent/ethanol) || (RE.id in list("petroleum", "gasoline", "enginefuel", "pethanol", "oliveoil", "oil", "kerosene", "napalm", "turpentine")))
			return RE.id
	return null

/// Drops all the books onto the floor and removes the bookcase.
/obj/structure/bookcase/proc/spill_books_and_delete()
	for (var/obj/item/weapon/book/b in contents)
		b.loc = (get_turf(src))
	qdel(src)

/obj/structure/bookcase/update_icon()
	var/book_count = contents.len
	if (map && map.ordinal_age >= 3)
		icon_state = "book-[min(5, book_count)]"
	else
		// Older shelves advance one fullness stage for every two books.
		icon_state = "books-[min(5, CEILING(book_count / 2, 1))]"

//for civ mode

/// Checks the research totals against the anti abuse limits for user.
/obj/structure/bookcase/proc/anti_abuse(var/mob/living/user, var/tech1, var/tech2, var/tech3, var/sum1, var/sum2, var/sum3)
	var/check1 = tech1 + sum1
	var/check2 = tech2 + sum2
	var/check3 = tech3 + sum3
	if (isnull(research_blocked_until(check1 + check2 + check3)))
		return FALSE
	to_chat(user, "This holds too much information, you feel tired and can't figure it out. Maybe you should try small bits.")
	return TRUE

/// Returns TRUE when the projected research total passes the track cap before the deadline for nomad.
/obj/structure/bookcase/proc/research_limit_reached(deadline, track_cap, projected_total, mob/living/human/nomad)
	if (!(world.time < deadline))
		return FALSE
	// Before studying, Nomads use the current value of each faction track.
	// When awarding research, compare the projected total across all three tracks.
	if (nomad)
		if (!nomad.civilization || !(nomad.civilization in map.custom_civs))
			return FALSE
		var/list/research = map.custom_civs[nomad.civilization]
		if (isnull(research))
			return FALSE
		return research[1] >= track_cap || research[2] >= track_cap || research[3] >= track_cap
	return projected_total >= track_cap * 3

/// Returns the time until which further research is blocked for nomad, or 0.
/obj/structure/bookcase/proc/research_blocked_until(projected_total, mob/living/human/nomad)
	if (map.age1_done == FALSE)
		if (research_limit_reached(36000, 19, projected_total, nomad))
			return 36000
	else if (map.age1_done == TRUE && map.age2_done == FALSE)
		if (research_limit_reached(map.age2_timer, map.age1_top, projected_total, nomad))
			return map.age2_timer
	if (map.age2_done == TRUE && map.age3_done == FALSE)
		if (research_limit_reached(map.age3_timer, map.age2_top, projected_total, nomad))
			return map.age3_timer
	if (map.age3_done == TRUE && map.age4_done == FALSE)
		if (research_limit_reached(map.age4_timer, map.age3_top, projected_total, nomad))
			return map.age4_timer
	if (map.age4_done == TRUE && map.age5_done == FALSE)
		if (research_limit_reached(map.age5_timer, map.age4_top, projected_total, nomad))
			return map.age5_timer
	if (map.age5_done == TRUE && map.age6_done == FALSE)
		if (research_limit_reached(map.age6_timer, map.age5_top, projected_total, nomad))
			return map.age6_timer
	if (map.age6_done == TRUE && map.age7_done == FALSE)
		if (research_limit_reached(map.age7_timer, map.age6_top, projected_total, nomad))
			return map.age7_timer
	if (map.age7_done == TRUE && map.age8_done == FALSE)
		if (research_limit_reached(map.age8_timer, map.age7_top, projected_total, nomad))
			return map.age8_timer
	if (map.age8_done == TRUE && map.age9_done == FALSE && map.ordinal_age < 9)
		if (research_limit_reached(map.age9_timer, map.age8_top, projected_total, nomad))
			return map.age9_timer
	return null

/// Credits the research values to the faction from user's studying, after the anti abuse check.
/obj/structure/bookcase/proc/credit_research(mob/living/user, research)
	if (isnull(research))
		return FALSE
	if (anti_abuse(user, research[1], research[2], research[3], sum_i, sum_m, sum_h))
		sum_i = null
		sum_m = null
		sum_h = null
		return FALSE
	research[1] += sum_i
	research[2] += sum_m
	research[3] += sum_h
	return TRUE

/// Checks the research stored in the bookcase's books and credits it.
/obj/structure/bookcase/proc/check_research()
	if (!map.civilizations || map.tribes)
		return
	else
		sum_i = 0
		sum_m = 0
		sum_h = 0
		for (var/obj/item/weapon/book/research/RB in contents)
			if (RB.completed.len)
				var/research_track = research_book_track(RB.k_class)
				if (research_track == 1)
					sum_i += RB.k_level
				else if (research_track == 2)
					sum_m += RB.k_level
				else if (research_track == 3)
					sum_h += RB.k_level
		current_research = sum_i+sum_m+sum_h

/obj/structure/bookcase/attackby(obj/O as obj, mob/living/human/user as mob)
	if (istype(O, /obj/item/weapon/book))
		if (!istype(user) || !user.transfer_held_item_to(O, src) || QDELETED(src))
			return
		update_icon()
	else if (istype(O, /obj/item/weapon/pen))
		var/newname = sanitizeSafe(player_input(usr, "What would you like to title this bookshelf?", null, null, "text", null, FALSE), MAX_NAME_LEN)
		if (!newname)
			return
		else
			name = ("bookcase ([newname])")
	else if (is_tool(O, TOOL_WRENCH))
		toggle_anchor(user)
	else if (is_tool(O, TOOL_HAMMER))
		playsound(loc, 'sound/items/Screwdriver.ogg', 75, TRUE)
		to_chat(user, "<span class='notice'>You begin dismantling \the [src].</span>")
		if (do_after(user,25,src))
			to_chat(user, "<span class='notice'>You dismantle \the [src].</span>")
			new /obj/item/stack/material/woodplank(get_turf(src))
			spill_books_and_delete()
	else if (flammable && isflamesource(O) && istype(user))
		if (user.stat || user.restrained() || user.incapacitated())
			return
		var/turf/T = get_turf(src)
		var/obj/item/weapon/reagent_containers/offhand = null
		var/offhand_fuel = null
		var/has_fuel = fuel_doused || (T && storey_locate(/obj/effect/decal/cleanable/blood/oil, T, src))
		if (!has_fuel)
			var/obj/item/other = user.get_inactive_hand()
			if (istype(other, /obj/item/weapon/reagent_containers))
				var/obj/item/weapon/reagent_containers/RC = other
				if (RC.is_open_container())
					offhand_fuel = bookcase_fuel_reagent(RC.reagents)
					if (offhand_fuel)
						offhand = RC
						has_fuel = TRUE
		var/delay = has_fuel ? 30 : 60
		user.visible_message(SPAN_WARNING("[user] holds \the [O] to \the [src] to set it alight."), SPAN_WARNING("You hold \the [O] to \the [src] to set it alight."))
		if (!do_after(user, delay, src))
			return
		if (QDELETED(src) || QDELETED(O) || QDELETED(user) || user.stat || user.restrained() || user.incapacitated() || !flammable || !isflamesource(O) || user.get_active_hand() != O || !Adjacent(user))
			return
		if (offhand)
			if (QDELETED(offhand) || user.get_inactive_hand() != offhand || !offhand.is_open_container() || bookcase_fuel_reagent(offhand.reagents) != offhand_fuel)
				to_chat(user, SPAN_WARNING("Keep the fuel container in your other hand until \the [src] catches."))
				return
			offhand.reagents.remove_reagent(offhand_fuel, 5)
		T = get_turf(src)
		var/shelf_storey = storey_of(src)
		user.visible_message(SPAN_WARNING("[user] sets \the [src] ablaze."), SPAN_WARNING("You set \the [src] ablaze."))
		for (var/obj/item/weapon/book/B in contents.Copy())
			B.burn_book(user, "bookcase_fire", FALSE)
		for (var/atom/movable/A in contents.Copy())
			A.forceMove(T)
		if (T)
			new /obj/effect/fire(T, shelf_storey)
			new /obj/effect/decal/cleanable/ash(T)
		qdel(src)
		return
	else if (flammable && istype(O, /obj/item/weapon/reagent_containers) && istype(user))
		var/obj/item/weapon/reagent_containers/RC = O
		var/fuel_id = RC.is_open_container() ? bookcase_fuel_reagent(RC.reagents) : null
		if (fuel_id)
			RC.reagents.remove_reagent(fuel_id, 5)
			fuel_doused = TRUE
			user.visible_message(SPAN_WARNING("[user] splashes fuel over \the [src]."), SPAN_WARNING("You splash fuel over \the [src]."))
			return
	else if (istype(O, /obj/item/weapon/researchkit))
		if (!map || !map.civilizations || map.tribes || map.book_research_enabled())
			if (map && map.book_research_enabled())
				to_chat(user, SPAN_WARNING("Use a research bench and books to study subjects here."))
			return
		if(!contents.len)
			to_chat(user, "The [name] is empty.")
			return
		if (studying)
			to_chat(user, "Someone is already studying these documents.")
			return
		check_research()
		if (user.original_job_title == "Nomad")
			var/blocked_until = research_blocked_until(null, user)
			if (!isnull(blocked_until))
				to_chat(user, "You are too advanced in one of these research types or are too fast. You can research again in [(blocked_until-world.time)/600] minutes.")
				return

		var/current_tribesmen = (alive_civilians.len/map.availablefactions.len)
		if (map.nomads == TRUE)
			if (alive_civilians.len <= 12)
				current_tribesmen = alive_civilians.len
			else if (alive_civilians.len > 12 && alive_civilians.len <= 30)
				current_tribesmen = alive_civilians.len/2
			else
				current_tribesmen = alive_civilians.len/min(2+((alive_civilians.len-30)*0.1),5)
		var/studytime = (300*current_research)/max(1, current_tribesmen)

		var/displaytime = convert_to_textminute(studytime)
		var/modif = 1
		if (user.religious_clergy == "Monks")
			modif += 0.3
		to_chat(user, SPAN_NOTICE("Studying these documents... This will take [displaytime] to finish."))

		studying = TRUE
		var/studied = do_after(user,(studytime/user.getStatCoeff("philosophy"))/modif,src)
		studying = FALSE
		if (studied)
			if (!map || map.book_research_enabled())
				sum_i = null
				sum_m = null
				sum_h = null
				return
			if (user.civilization != null && user.civilization != "none")
				if (!(user.civilization in map.custom_civs) || !credit_research(user, map.custom_civs[user.civilization]))
					return
			else
				to_chat(user, "You don't belong to any faction.")
				return

			var/list/named_research = map.named_civilization_research(user.civilization)
			if (!isnull(named_research) && !credit_research(user, named_research))
				return

			user.adaptStat("philosophy", 1*current_research)
			to_chat(user, "You finish studying these documents. The knowledge gained will be useful in the development of our society.")
		sum_i = null
		sum_m = null
		sum_h = null
