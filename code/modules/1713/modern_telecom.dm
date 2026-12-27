// Independent Civ13 implementation. No upstream telecom source or assets copied.
#define CIV_TELECOM_LIMIT 128
#define CIV_BROADCAST_SKILL_CAP 125
// _map_metadata.dm:set_ordinal_age() maps 2013 (Modern) to ordinal 8.
#define CIV_TELECOM_MODERN_AGE 8
#define CIV_TELECOM_RADIO_AGE 5
#define CIV_TELECOM_TV_AGE 7
#define CIV_BROADCAST_CYCLE 6000
var/global/list/civ_telecom_devices = list()
var/global/civ_telecom_cursor = 1

/// Returns the current time used to schedule broadcasts.
/proc/civ_broadcast_time()
	return world.time

/// Returns the minimum map era needed to build the given telecom result_type.
/proc/civ_telecom_required_age(result_type)
	if (ispath(result_type, /obj/structure/telecom/tv) || ispath(result_type, /obj/structure/telecom/station/tv) || ispath(result_type, /obj/item/tv_camera))
		return CIV_TELECOM_TV_AGE
	if (result_type == /obj/structure/telecom || result_type == /obj/structure/telecom/station || result_type == /obj/structure/telecom/antenna)
		return CIV_TELECOM_RADIO_AGE
	return CIV_TELECOM_MODERN_AGE

// The five player-built television devices all have an Automation unlock.
// Keep other telecom products and scenario variants out of this exception.
/// Returns TRUE when this telecom device is available under the map's progression rules.
/proc/civ_telecom_era_allowed(result_type)
	if (!map)
		return FALSE
	if (persistence_era_gate_waived())
		return TRUE
	if (map.persistence)
		switch (result_type)
			if (/obj/structure/telecom/tv, /obj/structure/telecom/station/tv, /obj/item/tv_camera, /obj/item/tv_camera/street, /obj/item/tv_camera/helmet)
				return TRUE
	return map.ordinal_age >= civ_telecom_required_age(result_type)

/// Returns the crafting skill needed to build the given telecom result_type, 0 if none.
/proc/civ_telecom_crafting_skill(result_type)
	if (ispath(result_type, /obj/item/tv_camera))
		return 160
	if (ispath(result_type, /obj/item/weapon/telephone/landline))
		return 100
	if (ispath(result_type, /obj/structure/telecom/tv) || ispath(result_type, /obj/structure/telecom/station/tv) || ispath(result_type, /obj/structure/telecom/terminal))
		return 160
	return ispath(result_type, /obj/structure/telecom) ? 105 : 0

/// Returns TRUE when H meets the era, skill and research requirements to build result_type.
/proc/civ_telecom_can_build(mob/living/human/H, result_type)
	var/required_skill = civ_telecom_crafting_skill(result_type)
	if (!required_skill)
		return TRUE
	return H && H.stat == CONSCIOUS && civ_telecom_era_allowed(result_type) && H.getStat("crafting") >= required_skill && crafting_node_allowed(H, get_recipe_node_req("[result_type]"))

// Authoritative running-server time, not wall time or per-device timers.
// Each course occupies one minute in a repeating ten-minute schedule.
/// Returns the broadcast lesson slot for a skill at time now, or 0 when no broadcast is on air.
/proc/civ_broadcast_slot(skill, now)
	if (!map || (!persistence_era_gate_waived() && map.ordinal_age < CIV_TELECOM_RADIO_AGE) || !isnum(now) || now < 0)
		return 0
	var/start
	var/list/allowed_seasons
	switch (skill)
		if ("crafting")
			start = 600
			allowed_seasons = list("FALL", "WINTER")
		if ("farming")
			start = 1800
			allowed_seasons = list("SPRING", "SUMMER")
		if ("medical")
			start = 3000
			allowed_seasons = list("SPRING", "SUMMER", "FALL", "WINTER")
		else
			return 0
	// Use the existing map cycle declaration without recording or aging debris.
	// Fixed-season and disabled-cycle maps have an explicit evergreen schedule.
	if (map.abandonment_uses_seasons() && !(season in allowed_seasons))
		return 0
	var/phase = now % CIV_BROADCAST_CYCLE
	if (phase < start || phase >= start + 600)
		return 0
	return round((phase - start) / 100) + 1

/obj/structure/telecom
	name = "broadcast receiver"
	desc = "A cable-powered receiver. Tune it to a station on the same level."
	icon = 'icons/obj/device.dmi'
	icon_state = "radio_vintage"
	anchored = TRUE
	density = FALSE
	powerneeded = 5
	var/frequency = 200
	var/enabled = FALSE
	var/television = FALSE
	var/program = "crafting"
	var/announcement = ""
	var/prepared = FALSE
	var/tmp/next_broadcast = 0
	var/tmp/program_line = 0
	var/tmp/retired = FALSE

/obj/structure/telecom/New()
	..()
	if (civ_telecom_devices.len < CIV_TELECOM_LIMIT)
		civ_telecom_devices |= src
	civ_radio_subscribe(src, frequency)

/obj/structure/telecom/Destroy()
	retired = TRUE
	civ_telecom_devices -= src
	civ_radio_unsubscribe(src, frequency)
	return ..()

/obj/structure/telecom/Del()
	civ_telecom_devices -= src
	civ_radio_unsubscribe(src, frequency)
	..()

/obj/structure/telecom/after_load()
	. = ..()
	civ_radio_subscribe(src, frequency)

/// Updates frequency and keeps the pub-sub frequency registry in sync.
/obj/structure/telecom/proc/set_frequency(new_frequency)
	if (new_frequency == frequency)
		return
	var/old_frequency = frequency
	frequency = new_frequency
	civ_radio_retune(src, old_frequency, frequency)

/obj/structure/telecom/persistence_runtime_var(var_name)
	if (var_name in list("next_broadcast", "program_line", "retired"))
		return TRUE
	return ..()

/// Returns TRUE when the device is allowed, enabled, anchored and powered.
/obj/structure/telecom/proc/operational()
	return civ_telecom_era_allowed(type) && !retired && (src in civ_telecom_devices) && enabled && anchored && isturf(loc) && draw_cable_power()

/obj/structure/telecom/MouseDrop_T(atom/movable/O, mob/living/human/H)
	civ_attach_cable(O, H)

/// Connects this object to the cable O for H if they can reach both.
/obj/proc/civ_attach_cable(atom/movable/O, mob/living/human/H)
	if (!istype(O, /obj/structure/cable) || !H || H.stat != CONSCIOUS || !H.can_use_hands() || H.z != z || O.z != z || !within_reach(H, src) || !within_reach(H, O) || get_dist(src, O) > 1 || !anchored || !isturf(loc))
		return
	power_point_forget_owner()
	var/obj/structure/cable/previous = powersource
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)
		powersource.connections -= src
	SET_LAZY(powersource, O)
	powersource.connections |= src
	if (previous && previous != powersource)
		previous.update_power_leads()
	powersource.update_power_leads()

/// Switches the equipment on or off and releases its power draw when off.
/obj/structure/telecom/proc/toggle_equipment_power()
	interrupt_node_reception()
	enabled = !enabled
	if (!enabled && powersource)
		powersource.update_power(-powerneeded, 1, src)

/obj/structure/telecom/attack_hand(mob/living/human/H)
	if (!istype(H) || H.stat != CONSCIOUS || !H.can_use_hands() || !within_reach(H, src))
		return
	var/list/controls = list("Power", "Frequency", "Program", "Announcement")
	if (type == /obj/structure/telecom && civ_radio_music_service().has_radio_tracks)
		controls += "Listen to music"
	controls += "Cancel"
	var/choice = player_input(H, "Tune or switch. Drag an adjacent laid cable onto the equipment to power it.", name, null, "anything", controls, FALSE)
	if (!H || H.stat != CONSCIOUS || !within_reach(H, src) || !H.can_use_hands())
		return
	if (choice == "Listen to music")
		return civ_radio_music_service().open_receiver(src, H)
	if (choice == "Power")
		toggle_equipment_power()
	if (choice == "Frequency")
		var/value = player_input(H, "Frequency (150-300)", name, frequency, "num", null, TRUE)
		if (!isnull(value) && H && within_reach(H, src) && H.stat == CONSCIOUS && H.can_use_hands())
			var/new_frequency = sanitize_integer(value, 150, 300, 200)
			if (new_frequency != frequency)
				interrupt_node_reception()
				set_frequency(new_frequency)
	if (choice == "Program" && istype(src, /obj/structure/telecom/station))
		var/value = player_input(H, "Educational program", name, null, "anything", list("crafting", "farming", "medical"), FALSE)
		if (H && within_reach(H, src) && H.stat == CONSCIOUS && H.can_use_hands() && H.stats[value][1] >= 100)
			program = value
			prepared = TRUE
			program_line = 0
			to_chat(H, "You prepare the [program] course. Check the station schedule; six lessons air ten seconds apart during its one-minute window.")
	if (choice == "Announcement" && istype(src, /obj/structure/telecom/station))
		var/value = player_input(H, "Station announcement (maximum 200 characters)", name, null, "text", null, TRUE)
		if (H && within_reach(H, src) && H.stat == CONSCIOUS && H.can_use_hands())
			announcement = sanitize(apply_dictionary_replacements(value), 200)

/obj/structure/telecom/tv
	name = "educational television receiver"
	icon = 'icons/obj/modern_structures.dmi'
	icon_state = "TV"
	television = TRUE
	powerneeded = 10
	density = TRUE

/obj/structure/telecom/station
	name = "radio program desk"
	desc = "Powered station and program production desk. An adjacent antenna reaches 60 tiles. Prepare courses with a raw skill of at least 100."
	icon_state = "radio_vintage"
	powerneeded = 20
	var/station_name = "Radio"
	var/faction_tag = ""
	var/tmp/mob/living/human/presenter
	var/tmp/next_live_broadcast = 0

/obj/structure/telecom/station/persistence_runtime_var(var_name)
	if (var_name in list("presenter", "next_live_broadcast", "node_lesson_id", "node_lesson_teacher", "node_lesson_listeners", "node_lesson_progress", "node_lesson_last_tick", "node_lesson_cooldown_until"))
		return TRUE
	return ..()

/obj/structure/telecom/station/Destroy()
	if (civ_radio_music)
		civ_radio_music.stop_station(src)
	stop_node_lesson(FALSE)
	presenter = null
	return ..()

/obj/structure/telecom/station/toggle_equipment_power()
	. = ..()
	if (!enabled && presenter)
		stop_presenting(presenter)

/// Returns TRUE when H is able to present at this station.
/obj/structure/telecom/station/proc/can_present(mob/living/human/H)
	return istype(H) && H.broadcast_online() && H.stat == CONSCIOUS && !H.sleeping && !H.choked_by && !H.is_muzzled() && H.z == z && within_reach(H, src) && (!H.client || !(H.client.prefs.muted & MUTE_IC))

/obj/structure/telecom/station/attack_hand(mob/living/human/H)
	if (!can_present(H) || !H.can_use_hands())
		return
	var/list/controls = list("Equipment", "Present live", "Stop presenting", "Station name", "Faction tag", "Teach recipe node", "Cancel recipe lesson", "Cancel")
	if (television) controls += list("Video feed", "Stop video")
	else if (civ_radio_music_service().has_radio_tracks)
		controls += list("Play approved music", "Stop music")
	var/choice = player_input(H, "Station controls", name, null, "anything", controls, FALSE)
	if (!can_present(H) || !H.can_use_hands())
		return
	if (television && (choice == "Video feed" || choice == "Stop video"))
		var/obj/structure/telecom/station/tv/T = src
		if (choice == "Stop video") T.stop_video()
		else T.prompt_video(H)
		return
	if (choice == "Teach recipe node")
		return prompt_node_lesson(H)
	if (choice == "Cancel recipe lesson" && H == node_lesson_teacher)
		stop_node_lesson()
		return
	if (choice == "Equipment")
		return ..()
	if (!television && choice == "Play approved music")
		return civ_radio_music_service().prompt_track(src, H)
	if (choice == "Stop music" && H == presenter && civ_radio_music)
		return civ_radio_music.stop_station(src)
	if (choice == "Present live")
		if (presenter && presenter != H && can_present(presenter))
			to_chat(H, "Someone is already presenting here.")
			return
		if (presenter != H && civ_radio_music)
			civ_radio_music.stop_station(src)
		presenter = H
		to_chat(H, "Your normal speech will air while you remain at this powered desk with an antenna. Use Stop presenting to end the broadcast.")
	if (choice == "Stop presenting")
		stop_presenting(H)
	if (choice == "Station name" || choice == "Faction tag")
		var/value = player_input(H, "Display text (32 characters; faction tag is roleplay only)", name, null, "text", null, TRUE)
		if (isnull(value) || !can_present(H) || !H.can_use_hands())
			return
		value = sanitize(apply_dictionary_replacements(value), 32)
		if (choice == "Station name")
			station_name = length(value) ? value : "Radio"
		else
			faction_tag = value

/// Returns the label this station broadcasts under.
/obj/structure/telecom/station/proc/broadcast_label()
	return "[station_name][length(faction_tag) ? " ([faction_tag])" : ""]"

/obj/structure/telecom/station/hear_talk(mob/M, text, verb, datum/language/speaking)
	// Normal say dispatch has already applied speech checks and dictionary filters.
	if (M != presenter || (speaking && (speaking.flags & (NONVERBAL|SIGNLANG))))
		return
	return transmit_live(M, text, speaking)

/// Broadcasts the live message from presenter H in the given language. Returns 0 if it cannot.
/obj/structure/telecom/station/proc/transmit_live(mob/living/human/H, message, datum/language/speaking)
	if (H != presenter || !can_present(H) || say_disabled || !operational() || !has_antenna() || world.time < next_live_broadcast)
		return 0
	message = sanitize(apply_dictionary_replacements(html_decode(strip_html_properly(message))), 200)
	if (!length(message))
		return 0
	next_live_broadcast = world.time + 10
	var/label = broadcast_label()
	var/voice = sanitize(H.GetVoice(), 64)
	civ_relay_log_line("STATION", "[key_name(H)] at [label] ([frequency]): [message]")
	var/list/delivered = list()
	for (var/obj/structure/telecom/R in civ_radio_subscribers(frequency))
		if (!istype(R) || !node_receiver_available(R))
			continue
		for (var/mob/living/human/listener in view(3, R))
			if (delivered.len >= 32)
				break
			if ((listener in delivered) || !listener.station_can_hear())
				continue
			delivered |= listener
			var/heard = speaking && !listener.say_understands(H, speaking) ? speaking.scramble(message, listener) : message
			listener.hear_station_line("\[[label]\] [voice]: [heard]")
	if (!television) civ_relay_outbound(frequency, H, "\[[label]\] [voice]: [message]")
	if (!television) rusty_bolt_reradiate(src, message, speaking)
	return delivered.len

/// Returns TRUE when this mob is awake, hearing and able to listen to a broadcast.
/mob/living/human/proc/station_can_hear()
	return broadcast_online() && stat == CONSCIOUS && !sleeping && !(sdisabilities & DEAF) && !ear_deaf && !find_trait("Deaf")

/// Delivers a broadcast line to this mob as a heard radio message.
/mob/living/human/proc/hear_station_line(message)
	on_hear_radio(null, message)

/obj/structure/telecom/station/tv
	name = "television program desk"
	station_name = "Television"
	television = TRUE
	powerneeded = 60

/obj/structure/telecom/antenna
	name = "broadcast antenna"
	desc = "A passive station antenna. Place within one tile of the program desk."
	icon = 'icons/obj/obj32x64.dmi'
	icon_state = "radio_powered"
	powerneeded = 0

/// Returns TRUE when an antenna is connected next to the station.
/obj/structure/telecom/station/proc/has_antenna()
	for (var/obj/structure/telecom/antenna/A in range(1, src))
		if (!A.retired && (A in civ_telecom_devices) && A.anchored && isturf(A.loc) && A.z == z && storey_same_actual_floor(A, src))
			return TRUE
	return FALSE

/obj/structure/telecom/station/examine(mob/user)
	. = ..()
	to_chat(user, "Educational schedule repeats every ten running-server minutes: crafting 1:00-1:59 (Fall/Winter), farming 3:00-3:59 (Spring/Summer), medical 5:00-5:59 (all seasons). Fixed/no-cycle maps use all courses in every season. Radio from 1903; television from 1969. Six unique lessons per course, once per character.")

/// Sends the next scheduled lesson broadcast from the station when due.
/obj/structure/telecom/station/proc/transmit_lesson()
	if (presenter && (!enabled || !can_present(presenter)))
		presenter = null
	var/now = civ_broadcast_time()
	if (now < next_broadcast)
		return
	next_broadcast = now - (now % 100) + 100
	var/line = civ_broadcast_slot(program, now)
	if (!prepared || !line || !operational() || !has_antenna())
		program_line = 0
		return
	program_line = line
	if (!television)
		rusty_bolt_reradiate(src, telecom_lesson_text(program, line), null)
	civ_relay_log_line("COURSE", "[broadcast_label()] ([frequency]): [announcement] [program] lesson [line]: [telecom_lesson_text(program, line)]")
	var/list/delivered = list()
	for (var/obj/structure/telecom/R in civ_radio_subscribers(frequency))
		if (!istype(R) || !node_receiver_available(R))
			continue
		for (var/mob/living/human/H in view(3, R))
			if (delivered.len >= 32)
				break
			if ((H in delivered) || !H.station_can_hear())
				continue
			delivered |= H
			if (announcement)
				H.hear_station_line("[R]: [announcement]")
			H.hear_station_line("[R]: [program] workshop, lesson [line] of 6. [telecom_lesson_text(program, line)]")
			H.learn_broadcast(program, line)

/// Returns the text of the given lesson line for a skill, or an empty string.
/proc/telecom_lesson_text(skill, line)
	var/list/lessons
	if (skill == "crafting")
		lessons = list("Check the recipe and count your materials before starting.", "Use the workbench specified by the recipe.", "Research unlocks and personal skill requirements are separate.", "Connect powered equipment to a working cable network.", "Keep the required tools and ingredients within reach during assembly.", "Inspect the finished item and maintain it through use.")
	else if (skill == "farming")
		lessons = list("Choose a crop suited to the local climate.", "Inspect your crop before adding water or nutrients.", "Use freshwater for irrigation.", "Connected channels carry irrigation water between fields.", "Saltwater can spoil connected irrigation channels.", "Keep seed stock for the next planting.")
	else if (skill == "medical")
		lessons = list("Examine the patient's condition before selecting a treatment.", "Check the game's medicine ingredients before mixing.", "Different medicines require different feedstocks.", "Keep your treatment tools accessible.", "Observe the patient after administering medicine.", "Use medical books and ordinary practice to continue training.")
	return lessons && line >= 1 && line <= lessons.len ? lessons[line] : ""

/mob/living/human
	// Fixed 18-entry curriculum, durable on the actual human save graph.
	var/list/broadcast_lessons = list()

/// Credits a small skill gain for hearing a unique broadcast lesson. Returns FALSE if no gain applied.
/mob/living/human/proc/learn_broadcast(skill, line)
	if (!broadcast_online() || stat != CONSCIOUS || (sdisabilities & DEAF) || ear_deaf || find_trait("Deaf") || !(skill in list("crafting", "farming", "medical")) || line != round(line) || line < 1 || line > 6 || line != civ_broadcast_slot(skill, civ_broadcast_time()))
		return FALSE
	var/list/values = stats[skill]
	if (!islist(values) || values.len < 2 || values[1] < 10 || values[1] >= CIV_BROADCAST_SKILL_CAP || values[2] >= CIV_BROADCAST_SKILL_CAP)
		return FALSE
	var/key = "[skill]:[line]"
	if (key in broadcast_lessons)
		return FALSE
	broadcast_lessons |= key
	// Novices gain 1%; intermediate learners gain 0.5%. Existing practice
	// formulas remain unchanged, and advanced training requires practice/books.
	var/divisor = skill == "crafting" ? 500 : (skill == "farming" ? 200 : 100)
	var/rate = values[2] < 100 ? 0.01 : 0.005
	adaptStat(skill, divisor * rate)
	values[1] = min(values[1], CIV_BROADCAST_SKILL_CAP)
	values[2] = min(CIV_BROADCAST_SKILL_CAP, max(values[1], values[2]))
	return TRUE

/// Returns TRUE when this mob has a connected client or Discord play session and can receive broadcasts.
/mob/living/human/proc/broadcast_online()
	return !!(client || discord_play_session(src))

/// Returns the practice level, 0 to 10, of a skill from its trained value.
/mob/living/human/proc/practice_level(skill)
	var/list/value = stats[skill]
	if (!islist(value) || value.len < 2)
		return 0
	var/list/thresholds = list(20, 40, 60, 80, 100, 125, 150, 180, 215, 250)
	var/level = 0
	var/trained = skill == "magic" ? value[2] * 2.5 : value[2]
	for (var/threshold in thresholds)
		if (trained >= threshold)
			level++
	return level

/// Verb that lists the practice level of each skill and the broadcast lessons credited.
/mob/living/human/verb/show_practice_progress()
	set name = "Skill Progress"
	set category = "IC"
	to_chat(src, "Practice levels reflect your existing trained maximum; mood and injuries still affect current effectiveness. Books retain their existing training rewards.")
	for (var/skill in stats)
		to_chat(src, "[skill]: level [practice_level(skill)]/10, trained [round(stats[skill][2], 0.1)], current [round(stats[skill][1], 0.1)].")
	to_chat(src, "Educational lessons credited: [broadcast_lessons.len]/18. Courses teach crafting, farming and medicine below 125 trained skill. Unique lessons grant 1% below 100, then 0.5%, once per character. Practice and books train beyond that limit.")

/process/civ_telecom/setup()
	name = "bounded civilian telecom"
	schedule_interval = 1 SECOND
	start_delay = 1 SECOND
	priority = PROCESS_PRIORITY_LOW
	fires_at_gamestates = list(GAME_STATE_PLAYING)
	processes.civ_telecom = src

/process/civ_telecom/fire()
	civ_check_landlines()
	civ_relay_tick()
	civ_tick_node_lessons()
	civ_tick_television()
	if (civ_radio_music)
		civ_radio_music.tick()
	var/checks = min(16, civ_telecom_devices.len)
	while (checks-- > 0 && civ_telecom_devices.len)
		if (civ_telecom_cursor > civ_telecom_devices.len)
			civ_telecom_cursor = 1
		var/obj/structure/telecom/O = civ_telecom_devices[civ_telecom_cursor++]
		if (istype(O, /obj/structure/telecom/station))
			var/obj/structure/telecom/station/S = O
			S.transmit_lesson()

/process/civ_telecom/reset_current_list()
	return

// Stack recipe guard: telecom equipment needs its era, research and skill.
/datum/craft_guard/skill_gate/civ_telecom
	order = 30
	message = "This equipment requires Modern research and sufficient crafting skill."

/datum/craft_guard/skill_gate/civ_telecom/allowed(mob/living/human/H, result_type)
	return civ_telecom_can_build(H, result_type)
