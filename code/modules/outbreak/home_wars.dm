// Fights over a safehouse, where the host allows them (Outbreak Settings). The
// keeper of one safehouse declares it on the Safehouse display while standing
// in the other. After a notice the people of both may hurt each other around
// the place, also where survivors otherwise cannot. Whoever declared it wins by
// standing in the building for five minutes without anyone who lives there:
// then the claim on it is gone. Doors, locks and boards work as always.
//
// Times are ground_minute()s, real minutes that also pass while the server is down.

#define WAR_NOTICE 30
#define WAR_LASTS 60
/// Minutes before the same place can be fought over again.
#define WAR_REST 1440
/// Seconds the building has to be held.
#define WAR_HOLD 300
/// Tiles around the building where it counts.
#define WAR_AROUND 25

/datum/outbreak
	/// Name of the safehouse fought over -> list("by" = name of the other, "starts", "ends" = ground minutes, "held" = seconds, "over" = TRUE once decided). Kept in the world's record.
	var/list/wars = list()

/// Returns why H may not declare a fight for safehouse name, or null.
/datum/outbreak/proc/war_refusal(mob/living/human/H, name)
	var/datum/ground_home/target = streamed_ground.homes[name]
	var/mine = streamed_ground.home_of(H.ckey)
	if (settings.wars != "yes" || !target || mine == name)
		return "There is nothing to fight for here."
	if (!mine || streamed_ground.homes[mine].keeper != H.ckey)
		return "Only the keeper of another safehouse can fight for this one."
	for (var/place in wars)
		var/list/war = wars[place]
		if (place == name)
			return war["over"] ? "This place was fought over not long ago." : "This place is being fought over already."
		if (!war["over"] && (place == mine || war["by"] == mine || war["by"] == name))
			return "One fight at a time."
	if (!war_people(target).len)
		return "Nobody who lives here is about. Come back when they are."
	return null

/// Returns the conscious people of safehouse H who are in the world, inside the building only when asked.
/datum/outbreak/proc/war_people(datum/ground_home/H, datum/ground_home/inside = null)
	. = list()
	for (var/mob/living/human/M as anything in dead.people)
		if (!(M.ckey in H?.people) || M.stat != CONSCIOUS)
			continue
		var/turf/T = get_turf(M)
		var/wx = streamed_ground.world_x(T)
		var/wy = streamed_ground.world_y(T)
		if (!inside || (wx >= inside.x1 && wx <= inside.x2 && wy >= inside.y1 && wy <= inside.y2))
			. += M

/// H declares a fight for safehouse name. Returns what happened, in words.
/datum/outbreak/proc/declare_war(mob/living/human/H, name, datum/mfd/view = null)
	var/why = war_refusal(H, name)
	if (why)
		return why
	var/mine = streamed_ground.home_of(H.ckey)
	wars[name] = list("by" = mine, "starts" = ground_minute() + WAR_NOTICE, "ends" = ground_minute() + WAR_NOTICE + WAR_LASTS, "held" = 0)
	war_tell(name, "[H.real_name] wants your safehouse. In [WAR_NOTICE] minutes their people may fight you for it, for an hour. They win if they hold it for five minutes without any of you inside.", "[H.real_name] has declared a fight for another safehouse. It begins in [WAR_NOTICE] minutes and lasts an hour. Hold the place for five minutes without anyone who lives there inside.")
	log_game("Outbreak: [key_name(H)] of safehouse [mine] declared a fight for safehouse [name].")
	write_world()
	return mfd_done(view, "Declared. It begins in [WAR_NOTICE] minutes.")

/// Tells the people of the safehouse fought over and those who want it.
/datum/outbreak/proc/war_tell(name, words, other_words)
	var/datum/ground_home/target = streamed_ground.homes[name]
	var/datum/ground_home/other = streamed_ground.homes[wars[name]["by"]]
	for (var/client/C in clients)
		if (C.ckey in target?.people)
			to_chat(C.mob, SPAN_DANGER(words))
		else if (C.ckey in other?.people)
			to_chat(C.mob, SPAN_DANGER(other_words))

/// Returns TRUE while the fight for a safehouse is on.
/datum/outbreak/proc/war_on(name)
	var/list/war = wars[name]
	return war && !war["over"] && ground_minute() >= war["starts"] && ground_minute() < war["ends"]

/// Returns TRUE when these two are on the two sides of a fight and at the place.
/datum/outbreak/proc/at_war(mob/living/human/one, mob/living/human/two)
	for (var/name in wars)
		if (!war_on(name))
			continue
		var/datum/ground_home/target = streamed_ground.homes[name]
		var/datum/ground_home/other = streamed_ground.homes[wars[name]["by"]]
		if (!target || !other || !(((one.ckey in target.people) && (two.ckey in other.people)) || ((two.ckey in target.people) && (one.ckey in other.people))))
			continue
		var/turf/T = get_turf(two)
		var/wx = streamed_ground.world_x(T)
		var/wy = streamed_ground.world_y(T)
		if (wx >= target.x1 - WAR_AROUND && wx <= target.x2 + WAR_AROUND && wy >= target.y1 - WAR_AROUND && wy <= target.y2 + WAR_AROUND)
			return TRUE
	return FALSE

/// Moves the fights on by a second.
/datum/outbreak/proc/work_wars()
	if (!wars.len)
		return
	var/now = ground_minute()
	for (var/name in wars.Copy())
		var/list/war = wars[name]
		var/datum/ground_home/target = streamed_ground.homes[name]
		if (war["over"])
			if (now > war["ends"] + WAR_REST)
				wars -= name
			continue
		if (!target || !streamed_ground.homes[war["by"]])
			wars -= name // one of the two was given up
			continue
		if (now >= war["ends"])
			war["over"] = TRUE
			war_tell(name, "The fight is over. The safehouse is still yours.", "The fight is over. They have kept their safehouse.")
			write_world()
			continue
		if (now < war["starts"])
			continue
		if (!war["told"])
			war["told"] = TRUE
			war_tell(name, "The fight for your safehouse begins now.", "The fight begins now.")
		var/list/holding = war_people(streamed_ground.homes[war["by"]], target)
		if (!holding.len || war_people(target, target).len)
			war["held"] = 0
			continue
		war["held"]++
		if (war["held"] % 60 == 0 && war["held"] < WAR_HOLD)
			var/left = (WAR_HOLD - war["held"]) / 60
			war_tell(name, "They hold your safehouse. In [left] minute\s it is lost.", "You hold the place. [left] minute\s more.")
		if (war["held"] >= WAR_HOLD)
			war["over"] = TRUE
			war_tell(name, "Your safehouse is lost.", "The place is yours to claim, once you give up the safehouse you have.")
			log_game("Outbreak: safehouse [name] was lost to safehouse [war["by"]].")
			streamed_ground.drop_home(name)
			write_world()

/// What the Safehouse display says about fighting over the building H stands in or lives in: list("can", "text"), or null.
/obj/map_metadata/proc/home_fight(mob/living/human/H, here, mine)
	return null

/obj/map_metadata/nomads/outbreak/home_fight(mob/living/human/H, here, mine)
	var/datum/outbreak/O = outbreak()
	if (!O || O.settings.wars != "yes")
		return null
	for (var/name in O.wars)
		var/list/war = O.wars[name]
		if (war["over"] || !mine || (name != mine && war["by"] != mine))
			continue
		var/now = ground_minute()
		var/what = name == mine ? "Your safehouse is fought over" : "You fight for another safehouse"
		return list("can" = FALSE, "text" = "[what]. [now < war["starts"] ? "It begins in [round(war["starts"] - now) + 1] min." : "It ends in [round(war["ends"] - now) + 1] min."]")
	if (!here || here == mine)
		return null
	var/why = O.war_refusal(H, here)
	return list("can" = !why, "text" = why || "You can fight for this place. Its people get half an hour's notice.")

/// H orders a fight for the safehouse they stand in. Returns what came of it, in words.
/obj/map_metadata/proc/home_fight_order(mob/living/human/H, here, datum/mfd/view = null)
	return "Nothing answers."

/obj/map_metadata/nomads/outbreak/home_fight_order(mob/living/human/H, here, datum/mfd/view = null)
	return here && outbreak() ? outbreak().declare_war(H, here, view) : ..()

#undef WAR_NOTICE
#undef WAR_LASTS
#undef WAR_REST
#undef WAR_HOLD
#undef WAR_AROUND
