/*
 * Leaving a character and coming back to it, on the browser page (page_recap(), page_risk() and the Rest tab of the core's
 * /datum/discord_activity).
 *
 * A body keeps a short note of how it was when its player left. When somebody plays it from the page again, the story opens with what is
 * different now, and only with what the character can tell from their own body, their things and their faction's board.
 */

#define REST_SHORT_AWAY (2 MINUTES) // a shorter time away is not worth telling
#define REST_BED_LOOK (30 SECONDS) // between two searches of the world for the player's bed
#define REST_BEAST_RANGE 7 // how close a wild beast makes a spot unsafe
#define REST_GONE_NAMED 5 // things missing that are told by name

/// How this body was when its player last left it, or null. Plain values only: it is saved with the body.
/mob/living/human/var/list/left_as = null

/datum/discord_watch/civ13
	/// What the character did at work while nobody played them, until page_recap() tells it.
	var/worked = null
	/// The player's bed as last found, and when to look again.
	LAZY_VAR(/obj/structure/bed, rest_bed)
	var/rest_bed_due = 0

/// Notes how this body is as its player leaves.
/mob/living/human/proc/note_leaving()
	if (stat == DEAD || !loc)
		left_as = null
		return
	var/turf/T = get_turf(src)
	var/list/note = list("at" = world.realtime, "x" = T?.x, "y" = T?.y, "z" = T?.z, "health" = round(health), "calories" = round(calories), "water" = round(water),
		"season" = season, "asleep" = inducedSSD ? 1 : 0, "things" = leaving_things())
	var/list/boards = list()
	for (var/obj/structure/noticeboard/B in faction_work_boards)
		if (!QDELETED(B) && B.noticeboard_member(src))
			boards["[B.x],[B.y],[B.z],[storey_of(B)]"] = B.board_tick
	note["boards"] = boards
	left_as = note

/// The names of what is worn and in hand.
/mob/living/human/proc/leaving_things()
	. = list()
	var/list/slots = mfd_gear_slots()
	for (var/slot in slots)
		var/obj/item/I = slots[slot]
		if (I)
			. += "[I.name]"

/// A time in the words people use for one that they didn't measure.
/proc/discord_rest_time(time)
	var/minutes = round(time / (1 MINUTES))
	if (minutes < 55)
		return "about [minutes] minutes"
	var/hours = round(minutes / 60, 1)
	if (hours < 24)
		return hours <= 1 ? "about an hour" : "about [hours] hours"
	var/days = round(hours / 24, 1)
	return days <= 1 ? "about a day" : "about [days] days"

/datum/discord_activity/civ13/page_recap(datum/discord_watch/civ13/W, mob/M)
	var/mob/living/human/H = M
	if (!istype(W) || !istype(H) || H.stat == DEAD)
		return null
	var/worked = W.worked
	W.worked = null
	var/list/was = H.left_as
	H.left_as = null
	. = list()
	var/away = islist(was) ? world.realtime - was["at"] : 0
	if (away >= REST_SHORT_AWAY)
		var/lay = worked ? "" : (was["asleep"] ? " You slept." : " You lay where you had dropped off.")
		. += "You were away for [discord_rest_time(away)].[lay]"
	if (worked)
		. += worked
	if (away < REST_SHORT_AWAY)
		return length(.) ? . : null
	if (was["season"] != season)
		. += "It is [lowertext(season)] now."
	var/turf/T = get_turf(H)
	if (!worked && T && (T.z != was["z"] || max(abs(T.x - was["x"]), abs(T.y - was["y"])) > 1))
		. += "This is not where you were when you left."
	if (H.health <= was["health"] - 10)
		. += "You are hurt, and you weren't when you left."
		if (was["health"] < H.maxHealth * 0.9)
			.[length(.)] = "You are hurt worse than when you left."
	else if (H.health >= was["health"] + 10)
		. += "Your wounds feel better."
	if (H.calories < CALORIE_LOW)
		. += "You are starving."
	else if (H.calories <= was["calories"] - CALORIE_LEAN / 2)
		. += "You are hungrier than you were."
	if (H.water < H.max_water * 0.15)
		. += "You are parched."
	else if (H.water <= was["water"] - H.max_water * 0.25)
		. += "You are thirstier than you were."
	var/warmth = H.body_temp_step()
	var/felt = list()
	if (abs(warmth) >= 2)
		felt += personal_mfd_temp_word(warmth)
	if (H.cold_wetness >= 0.25)
		felt += lowertext(H.get_wetness_description())
	if (length(felt))
		. += "You are [english_list(felt)]."
	var/list/gone = was["things"]
	for (var/name in H.leaving_things())
		gone -= name // one of a name at a time
	if (!worked && length(gone))
		var/list/named = gone.Copy(1, min(length(gone), REST_GONE_NAMED) + 1)
		if (length(gone) > REST_GONE_NAMED)
			named += "[length(gone) - REST_GONE_NAMED] more"
		. += "Missing from your things: [english_list(named)]."
	var/posts = 0
	for (var/obj/structure/noticeboard/B in faction_work_boards)
		if (QDELETED(B) || !B.noticeboard_member(H))
			continue
		var/since = was["boards"]?["[B.x],[B.y],[B.z],[storey_of(B)]"] || 0
		for (var/obj/item/I in B.contents)
			if (noticeboard_is_new(I.board_pinned_tick, since) && B.noticeboard_may_read(H, I))
				posts++
	if (posts)
		. += "Your faction's board has [posts == 1 ? "a new notice" : "[posts] new notices"]."

/// Whether beast A would set on H left alone here: it is after H, or a wild one that would hunt people now. Most keep away from them.
/proc/discord_rest_threat(mob/living/simple_animal/A, mob/living/human/H)
	if (A.target_mob == H)
		return A.behaviour in list("hostile", "hunt", "defends")
	if (istype(A, /mob/living/simple_animal/hostile/human) || istype(A, /mob/living/simple_animal/hostile/commanded))
		return FALSE // somebody's people or dogs
	return (A.behaviour == "hostile" || (A.behaviour == "hunt" && istype(A, /mob/living/simple_animal/hostile))) && A.predator_will_hunt(H)

/datum/discord_activity/civ13/page_risk(datum/discord_watch/W, mob/M)
	var/mob/living/human/H = M
	if (!istype(H) || H.stat == DEAD || H.offline_sleep_protected())
		return null
	if (H.on_fire)
		return "You are on fire."
	var/turf/T = get_turf(H)
	if (T && !storey_of(H) && click_route_hazard_turf(T))
		return istype(T, /turf/floor/beach/water/deep) ? "You are in deep water." : "This spot will burn or drop you."
	for (var/obj/item/organ/external/E in H.organs)
		if (E.status & ORGAN_BLEEDING)
			return "You are bleeding."
	var/warmth = H.body_temp_step()
	if (abs(warmth) >= 3)
		return warmth > 0 ? "You are too hot." : "You are freezing."
	if (H.water < H.max_water * 0.1)
		return "You are close to dying of thirst."
	if (H.calories < CALORIE_LOW / 2)
		return "You are close to starving."
	for (var/mob/living/simple_animal/A in view(REST_BEAST_RANGE, H))
		if (A.stat == CONSCIOUS && !A.client && same_storey(A, H) && discord_rest_threat(A, H))
			return "There is \a [A] close by."
	return null

/// What leaving here now means for H's body.
/datum/discord_activity/civ13/proc/page_rest_meaning(mob/living/human/H)
	if (H.offline_sleep_protected())
		return "You are asleep in bed. Nobody can harm, rob or move you until you come back."
	if (H.inducedSSD)
		. = "You are asleep. Your body stays here and gets hungry slowly, but whoever finds it can harm or rob it."
		if (H.character_lobby_assigned_bed(H.persistence_owner_ckey) && away_choice_allows(H))
			. += " By day you get up and work for [H.civilization]."
		return
	return "When you leave, your body stays here and drops off to sleep. Out in the open it can get cold, hungry or hurt."

/// Where the bed is from H, in words.
/datum/discord_activity/civ13/proc/page_bed_way(mob/living/human/H, obj/structure/bed/bed)
	var/turf/here = get_turf(H)
	if (bed.z != here?.z)
		return "Far from here"
	var/dist = get_dist(here, bed)
	if (!same_storey(bed, H))
		return dist ? "[dist] tiles [dir2text(get_dir(here, bed))], on another floor" : "Here, on another floor"
	return dist ? "[dist] [dist == 1 ? "tile" : "tiles"] [dir2text(get_dir(here, bed))]" : "Here"

/datum/discord_activity/civ13/proc/page_rest(datum/discord_watch/civ13/W, mob/living/human/H)
	. = list(list("kind" = "text", "text" = page_rest_meaning(H)))
	var/owner = H.persistence_owner_ckey
	var/lasting = persistence_bed_return_enabled() && owner
	var/turf/here = get_turf(H)
	var/on_bed = FALSE
	for (var/obj/structure/bed/B in storey_contents(here, H))
		on_bed = on_bed || B.buckle_lying
	if (lasting)
		if (W.rest_bed && (QDELETED(W.rest_bed) || W.rest_bed.persistence_bed_owner_ckey != owner) || on_bed && W.rest_bed?.loc != here)
			W.rest_bed_due = min(W.rest_bed_due, world.time + 5 SECONDS)
			SET_LAZY_ON(W, rest_bed, null)
		if (world.time >= W.rest_bed_due)
			W.rest_bed_due = world.time + REST_BED_LOOK
			SET_LAZY_ON(W, rest_bed, persistence_assigned_return_bed(owner))
		var/obj/structure/bed/bed = W.rest_bed
		. += list(list("kind" = "facts", "title" = "Your bed", "rows" = list(list("Where", bed ? page_bed_way(H, bed) : "You have none in this land"))))
		if (bed && bed.z == here?.z && (bed.loc != here || !same_storey(bed, H)) && !H.inducedSSD)
			. += list(list("kind" = "go", "text" = "Go to bed", "to" = list("name" = "your bed", "x" = bed.x, "y" = bed.y, "storey" = storey_of(bed))))
		else if (!bed)
			. += list(list("kind" = "note", "text" = "Sleep in a bed that nobody has, and it is yours."))
	if (on_bed && !H.inducedSSD && !H.sleeping)
		. += list(list("kind" = "act", "text" = "Sleep here", "part" = "sleep", "value" = 1))
		if (lasting && H.saved_bed_sleep_delay() == 2 MINUTES)
			. += list(list("kind" = "note", "text" = "Nobody can harm, rob or move you while you sleep here and are away."))
	. += list(list("kind" = "leave", "text" = "Leave now"))
	if (length(W.recap))
		. += list(list("kind" = "title", "text" = "While you were away"))
		for (var/line in W.recap)
			. += list(list("kind" = "text", "text" = line))

#undef REST_SHORT_AWAY
#undef REST_BED_LOOK
#undef REST_BEAST_RANGE
#undef REST_GONE_NAMED
