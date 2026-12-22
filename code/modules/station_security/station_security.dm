// ============================================================
// Station security: records, brig cell timers, cameras and stun batons
// ------------------------------------------------------------
// - Security records (station_security()): one record per name with a status
//   (None, Wanted, Arrested, Released, Parole), crimes and notes. The records
//   console shows them to anyone with security access and lets them change
//   them; every change is said on the Security channel.
// - Brig cell timers: a wall timer holds every cell door with the same
//   cell_id shut for the time set, marks the prisoner Arrested, and opens the
//   doors and marks them Released when time runs out (one addtimer, no tick).
// - Cameras on the walls and a camera console that watches through them,
//   like the overwatch laptop: stay at the console, step away to stop.
// - Stun batons: a power cell inside; switched on, each hit spends charge and
//   knocks the target down. Recharge the cell in a cell charger.
// Security access is the access word "security" (access.dm).
// ============================================================

#define SECURITY_STATUSES list("None", "Wanted", "Arrested", "Released", "Parole")
#define SECURITY_CHANNEL "Security"
#define BRIG_MAX_MINUTES 30
#define BATON_HIT_COST 100 // Wh of a power cell per stunning hit
#define BATON_STUN 5
#define SECURITY_CONSOLE_ICON 'icons/obj/computers.dmi'

// ---------------------------------------------------------------- records

/datum/security_record
	var/name = ""
	var/status = "None"
	var/list/crimes = list()
	var/list/notes = list()

/datum/station_security
	var/list/records = list() // name -> /datum/security_record
	var/list/brig_timers = list()

/// Returns the station's security office, made the first time it is asked for.
/proc/station_security()
	var/static/datum/station_security/office = null
	if (!office)
		office = new
	return office

/// Returns the record for name, making it when it does not exist yet.
/datum/station_security/proc/record(name)
	if (!istext(name) || !length(name))
		return null
	var/datum/security_record/R = records[name]
	if (!R)
		R = new
		R.name = name
		records[name] = R
	return R

/// Sets name's status, says so on the Security channel, and returns the record. By is who changed it, for the log.
/datum/station_security/proc/set_status(name, status, by = null)
	if (!(status in SECURITY_STATUSES))
		return null
	var/datum/security_record/R = record(name)
	if (!R || R.status == status)
		return R
	R.status = status
	R.notes += "[station_time_text()] status set to [status][by ? " by [by]" : ""]."
	crew_channel_notice(SECURITY_CHANNEL, "[name] is now marked [status].")
	return R

/// Adds a crime to name's record. Returns the record.
/datum/station_security/proc/add_crime(name, crime, by = null)
	var/datum/security_record/R = record(name)
	crime = trim(sanitize(copytext("[crime]", 1, 121)))
	if (!R || !length(crime))
		return R
	R.crimes += crime
	R.notes += "[station_time_text()] crime added: [crime][by ? " by [by]" : ""]."
	return R

/// Shows a line to everyone wearing a crew headset that carries channel (crew_comms.dm).
/proc/crew_channel_notice(channel, text)
	for (var/obj/item/weapon/radio/walkietalkie/headset/crew/H in world_crew_headsets())
		var/mob/living/L = H.loc
		if (istype(L) && H.receiver_on && (H.freq == channel || (channel in H.channels)))
			to_chat(L, SPAN_NOTICE("<b>\[[channel]\]</b> [text]"))

// ---------------------------------------------------------------- records console

/obj/structure/security_records
	name = "security records console"
	desc = "Holds the station's security records: everyone's status, crimes and notes. Changing them needs security access."
	icon = SECURITY_CONSOLE_ICON
	icon_state = "computer"
	anchored = TRUE
	density = TRUE

/obj/structure/security_records/New()
	..()
	overlays += image(SECURITY_CONSOLE_ICON, "comm_logs")

/obj/structure/security_records/attack_hand(mob/living/user)
	if (!istype(user) || !within_reach(user, src))
		return
	if (!access_allows(user, list("security")))
		to_chat(user, SPAN_WARNING("\The [src] needs security access."))
		return
	var/datum/station_security/office = station_security()
	var/list/names = list()
	var/datum/crew_roster/roster = crew_roster()
	for (var/datum/crew_member/M in roster?.members)
		if (M.mind)
			names |= M.mind.name
	for (var/name in office.records)
		names |= name
	var/list/choices = list()
	for (var/name in sortList(names))
		var/datum/security_record/R = office.records[name]
		choices["[name] - [R ? R.status : "None"]"] = name
	choices["Someone not listed"] = "*new"
	var/pick = player_input(user, "Whose record?", name, null, "anything", choices, TRUE)
	if (!pick || !within_reach(user, src))
		return
	var/who = choices[pick]
	if (who == "*new")
		who = trim(sanitize(player_input(user, "Their name:", name, "", "text", null, TRUE)))
		if (!length(who) || !within_reach(user, src))
			return
	if (!access_allows(user, list("security")))
		to_chat(user, SPAN_WARNING("\The [src] needs security access."))
		return
	show_record(user, who)

/// Shows who's record to user and offers what to change.
/obj/structure/security_records/proc/show_record(mob/living/user, who)
	var/datum/station_security/office = station_security()
	var/datum/security_record/R = office.records[who]
	var/list/lines = list("<b>[html_encode(who)]</b> - [R ? R.status : "None"]")
	if (R?.crimes.len)
		lines += "Crimes: [html_encode(jointext(R.crimes, "; "))]"
	for (var/note in R?.notes)
		lines += html_encode(note)
	to_chat(user, SPAN_NOTICE(jointext(lines, "<br>")))
	var/action = player_input(user, "Change [who]'s record?", name, null, "anything", list("Set status", "Add a crime"), TRUE)
	if (!action || !within_reach(user, src) || !access_allows(user, list("security")))
		return
	if (action == "Set status")
		var/status = player_input(user, "New status for [who]:", name, null, "anything", SECURITY_STATUSES, TRUE)
		if (status && within_reach(user, src) && access_allows(user, list("security")))
			office.set_status(who, status, badge_signature(user))
		return
	var/crime = player_input(user, "Crime:", name, "", "text", null, TRUE)
	if (!isnull(crime) && within_reach(user, src) && access_allows(user, list("security")))
		office.add_crime(who, crime, badge_signature(user))

// ---------------------------------------------------------------- brig cells

/obj/structure/simple_door
	// Brig cell doors share an id with their cell timer (station_security.dm).
	var/brig_cell = null
	var/tmp/brig_held = FALSE

// Called from canOpen (door.dm) and access_refuses (access.dm).
/// Returns TRUE when a cell timer holds this door shut; tells user so.
/obj/structure/simple_door/proc/brig_refuses(mob/user)
	if (!brig_held || state)
		return FALSE
	to_chat(user, SPAN_WARNING("\The [src] is held shut by its cell timer."))
	return TRUE

/obj/structure/brig_timer
	name = "cell timer"
	desc = "Holds a brig cell's doors shut for the time set, then opens them. Setting or ending it needs security access."
	icon = SECURITY_CONSOLE_ICON
	icon_state = "wallconsole"
	anchored = TRUE
	density = FALSE
	var/cell_id = null
	var/tmp/prisoner = null
	var/tmp/release_at = 0 // world.time stamp: never saved
	var/tmp/timer_id = null
	// Goes up with every hold and release, so an answer to an old prompt or a late callback changes nothing.
	var/tmp/hold_gen = 0

/obj/structure/brig_timer/persistence_runtime_var(key)
	return (key in list("release_at", "prisoner", "timer_id", "hold_gen")) || ..()

/obj/structure/brig_timer/New()
	..()
	var/datum/station_security/office = station_security()
	office.brig_timers |= src

/obj/structure/brig_timer/Destroy()
	var/datum/station_security/office = station_security()
	office.brig_timers -= src
	if (release_at)
		release(null)
	return ..()

/obj/structure/brig_timer/examine(mob/user, distance)
	..(user, distance)
	if (release_at)
		to_chat(user, SPAN_NOTICE("Holding [prisoner || "the cell"] for [round(max(0, release_at - world.time) / 600, 0.1)] more minutes."))
	else
		to_chat(user, SPAN_NOTICE("Not running."))

/// Returns the doors this timer holds.
/obj/structure/brig_timer/proc/cell_doors()
	. = list()
	if (!cell_id)
		return
	for (var/obj/structure/simple_door/D in range(7, src))
		if (D.brig_cell == cell_id)
			. += D

/// Holds the cell for minutes with prisoner inside. Returns a refusal message, or null.
/obj/structure/brig_timer/proc/start(minutes, who = null, by = null)
	minutes = round(minutes)
	if (minutes < 1 || minutes > BRIG_MAX_MINUTES)
		return "Set between 1 and [BRIG_MAX_MINUTES] minutes."
	var/list/doors = cell_doors()
	if (!doors.len)
		return "No cell doors answer this timer."
	if (timer_id)
		deltimer(timer_id)
	prisoner = who
	release_at = world.time + minutes * 600
	hold_gen++
	for (var/obj/structure/simple_door/D in doors)
		D.brig_held = TRUE
	hold_doors(hold_gen)
	timer_id = addtimer(CALLBACK(src, PROC_REF(release), "Time is up."), minutes * 600, TIMER_STOPPABLE)
	icon_state = "wallconsole_airbridge"
	if (who)
		station_security().set_status(who, "Arrested", by)
	crew_channel_notice(SECURITY_CHANNEL, "[who || "A prisoner"] is held in [name] for [minutes] minutes.")
	return null

/// Lets the cell go: opens its doors and marks the prisoner Released.
/obj/structure/brig_timer/proc/release(reason = null)
	if (timer_id)
		deltimer(timer_id)
		timer_id = null
	release_at = 0
	hold_gen++
	icon_state = "wallconsole"
	for (var/obj/structure/simple_door/D in cell_doors())
		D.brig_held = FALSE
	open_released(hold_gen)
	if (prisoner)
		station_security().set_status(prisoner, "Released")
	if (reason)
		crew_channel_notice(SECURITY_CHANNEL, "[name]: [reason] [prisoner || "The cell"] is let out.")
	prisoner = null

/// Shuts the held doors that are still open; looks again in two seconds while one is moving or blocked. gen is the hold it belongs to.
/obj/structure/brig_timer/proc/hold_doors(gen)
	if (gen != hold_gen || !release_at || QDELETED(src))
		return
	var/open = 0
	for (var/obj/structure/simple_door/D in cell_doors())
		if (!D.brig_held || !D.state)
			continue
		if (!D.isSwitchingStates)
			D.Close(TRUE)
		if (D.state || D.isSwitchingStates)
			open++
	if (open)
		addtimer(CALLBACK(src, PROC_REF(hold_doors), gen), 20)

/// Opens the released doors; one still closing is opened once it has shut. gen is the release it belongs to.
/obj/structure/brig_timer/proc/open_released(gen)
	if (gen != hold_gen || release_at || QDELETED(src))
		return
	var/moving = 0
	for (var/obj/structure/simple_door/D in cell_doors())
		if (D.brig_held || D.state)
			continue
		if (D.isSwitchingStates)
			moving++
			continue
		D.Open()
	if (moving)
		addtimer(CALLBACK(src, PROC_REF(open_released), gen), 15)

/obj/structure/brig_timer/attack_hand(mob/living/user)
	if (!istype(user) || !within_reach(user, src))
		return
	if (!access_allows(user, list("security")))
		to_chat(user, SPAN_WARNING("\The [src] needs security access."))
		return
	var/gen = hold_gen
	if (release_at)
		var/choice = player_input(user, "[prisoner || "The cell"] is held for [round(max(0, release_at - world.time) / 600, 0.1)] more minutes.", name, null, "anything", list("Let them out now"), TRUE)
		if (choice && within_reach(user, src) && access_allows(user, list("security")) && release_at && gen == hold_gen)
			release("Ended early by [badge_signature(user)].")
		return
	var/minutes = player_input(user, "Hold the cell for how many minutes (1 - [BRIG_MAX_MINUTES])?", name, 5, "num", null, TRUE)
	if (isnull(minutes) || !within_reach(user, src))
		return
	var/who = player_input(user, "Prisoner's name (leave empty if unknown):", name, "", "text", null, TRUE)
	if (isnull(who) || !within_reach(user, src) || !access_allows(user, list("security")) || gen != hold_gen || release_at)
		return
	who = trim(sanitize(who))
	var/refusal = start(minutes, length(who) ? who : null, badge_signature(user))
	if (refusal)
		to_chat(user, SPAN_WARNING(refusal))

// ---------------------------------------------------------------- cameras

/obj/structure/security_camera
	name = "security camera"
	desc = "A camera on the wall. The camera console watches through it."
	icon = 'icons/obj/device.dmi'
	icon_state = "camera1"
	anchored = TRUE
	density = FALSE
	layer = 4.1
	var/c_tag = null
	var/broken = FALSE

/obj/structure/security_camera/New()
	..()
	var/list/all = world_security_cameras()
	all |= src

/// Returns the camera's tag: the one it was given, else the room it watches on its own storey.
/obj/structure/security_camera/proc/camera_tag()
	if (!c_tag)
		c_tag = room_name_of(src) || "Camera"
	return c_tag

/obj/structure/security_camera/Destroy()
	var/list/all = world_security_cameras()
	all -= src
	return ..()

/obj/structure/security_camera/ex_act(severity)
	break_camera()

/obj/structure/security_camera/bullet_act(obj/item/projectile/P)
	break_camera()
	return ..()

/obj/structure/security_camera/attackby(obj/item/W, mob/user)
	if (broken && is_tool(W, TOOL_WELDER))
		if (!do_after(user, 50, src) || !broken)
			return
		broken = FALSE
		icon_state = "camera1"
		user.visible_message(SPAN_NOTICE("[user] mends \the [src]."), SPAN_NOTICE("You mend \the [src]."))
		return
	if (!broken && W.force >= 10)
		user.do_attack_animation(src)
		break_camera()
		user.visible_message(SPAN_WARNING("[user] smashes \the [src]!"))
		return
	return ..()

/// Breaks the camera; a welder mends it.
/obj/structure/security_camera/proc/break_camera()
	if (broken)
		return
	broken = TRUE
	icon_state = "camerax"

/// Every security camera in the world.
/proc/world_security_cameras()
	var/static/list/cameras = list()
	return cameras

/obj/structure/camera_console
	name = "camera console"
	desc = "Shows what the station's cameras see. Watching needs security access; step away to stop."
	icon = SECURITY_CONSOLE_ICON
	icon_state = "computer"
	anchored = TRUE
	density = TRUE
	var/tmp/mob/living/watcher = null
	var/tmp/obj/structure/security_camera/watching = null
	var/tmp/turf/watch_from = null

/obj/structure/camera_console/New()
	..()
	overlays += image(SECURITY_CONSOLE_ICON, "comm_monitor")

/obj/structure/camera_console/persistence_runtime_var(key)
	return (key in list("watcher", "watching", "watch_from")) || ..()

/obj/structure/camera_console/attack_hand(mob/living/user)
	if (!istype(user) || !within_reach(user, src))
		return
	if (watcher == user)
		stop_watching("You look away from the screen.")
		return
	if (!access_allows(user, list("security")))
		to_chat(user, SPAN_WARNING("\The [src] needs security access."))
		return
	var/list/names = list()
	for (var/obj/structure/security_camera/C in world_security_cameras())
		if (!C.broken && C.z == z)
			names["[C.camera_tag()] ([C.x], [C.y])"] = C
	if (!names.len)
		to_chat(user, SPAN_WARNING("No working cameras answer."))
		return
	var/pick = player_input(user, "Which camera?", name, null, "anything", names, TRUE)
	if (!pick || !within_reach(user, src))
		return
	if (!access_allows(user, list("security")))
		to_chat(user, SPAN_WARNING("\The [src] needs security access."))
		return
	start_watching(user, names[pick])

/// Starts user watching through camera C. Returns FALSE when it cannot.
/obj/structure/camera_console/proc/start_watching(mob/living/user, obj/structure/security_camera/C)
	if (!C || C.broken || QDELETED(C))
		return FALSE
	if (watcher && watcher != user)
		stop_watching()
	// Watching at another console already: that console lets go first, without resetting this view.
	var/obj/structure/camera_console/other = user.using_object
	if (istype(other) && other != src && other.watcher == user)
		SET_WEAK_ON(other, watcher, null)
		SET_WEAK_ON(other, watching, null)
		other.watch_from = null
	SET_WEAK(watcher, user)
	SET_WEAK(watching, C)
	watch_from = get_turf(user)
	user.set_using_object(src)
	user.reset_view(C)
	to_chat(user, SPAN_NOTICE("You watch through the [C.camera_tag()] camera. Step away, or use the console again, to stop."))
	return TRUE

/// Returns TRUE while the watcher can still see through the camera.
/obj/structure/camera_console/proc/feed_ok()
	return watcher && watching && !watching.broken && !QDELETED(watching) && get_turf(watcher) == watch_from && watcher.stat == CONSCIOUS

/// Ends the watch, showing message to the watcher.
/obj/structure/camera_console/proc/stop_watching(message = "The picture cuts out.")
	var/mob/living/user = watcher
	SET_WEAK(watcher, null)
	SET_WEAK(watching, null)
	watch_from = null
	if (user)
		// Only the console whose picture they see puts their view back.
		if (user.using_object != src)
			return
		user.unset_using_object()
		user.reset_view(null)
		if (message)
			to_chat(user, SPAN_NOTICE(message))

// Called by the viewer's vision update every life tick.
/obj/structure/camera_console/check_eye(mob/user)
	if (user == watcher && feed_ok())
		return 0
	if (user == watcher)
		stop_watching()
	return -1

/obj/structure/camera_console/Destroy()
	if (watcher)
		stop_watching(null)
	return ..()

// ---------------------------------------------------------------- stun baton

/obj/item/weapon/melee/stunbaton
	name = "stun baton"
	desc = "A baton with a power cell in the grip. Switched on, a hit knocks a person down and spends some of the cell's charge. Recharge the cell in a cell charger."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "baton"
	item_state = "baton"
	slot_flags = SLOT_BELT
	force = WEAPON_FORCE_WEAK
	weakens = 0
	flammable = FALSE
	var/on = FALSE
	var/obj/item/weapon/cell/cell = null // carried: the cell sits inside the baton
	var/start_cell = /obj/item/weapon/cell/standard

/obj/item/weapon/melee/stunbaton/New()
	..()
	if (start_cell)
		cell = new start_cell(src)

/obj/item/weapon/melee/stunbaton/Destroy()
	if (cell)
		qdel(cell)
		cell = null
	return ..()

/obj/item/weapon/melee/stunbaton/examine(mob/user, distance = -1, infix = "", suffix = "")
	..()
	if (!cell)
		to_chat(user, SPAN_NOTICE("It has no power cell."))
	else
		to_chat(user, SPAN_NOTICE("It is [on ? "on" : "off"]. Charge: [round(cell.charge)] of [cell.maxcharge] Wh, enough for [round(cell.charge / BATON_HIT_COST)] hits."))

/obj/item/weapon/melee/stunbaton/attack_self(mob/user)
	if (!on && (!cell || cell.charge < BATON_HIT_COST))
		to_chat(user, SPAN_WARNING("\The [src] has no charge."))
		return
	on = !on
	playsound(get_turf(src), 'sound/effects/sparks1.ogg', 30, TRUE)
	to_chat(user, SPAN_NOTICE("You switch \the [src] [on ? "on" : "off"]."))

/obj/item/weapon/melee/stunbaton/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/cell) && !cell)
		user.drop_from_inventory(W)
		W.forceMove(src)
		cell = W
		to_chat(user, SPAN_NOTICE("You fit \the [W] into \the [src]."))
		return
	if (is_tool(W, TOOL_SCREWDRIVER) && cell)
		on = FALSE
		cell.forceMove(get_turf(user))
		user.put_in_hands(cell)
		to_chat(user, SPAN_NOTICE("You take \the [cell] out of \the [src]."))
		cell = null
		return
	return ..()

/obj/item/weapon/melee/stunbaton/on_weapon_contact(mob/living/M, mob/living/user)
	..()
	baton_stun(M, user)

/// Knocks M down when the baton is on and has charge. Returns TRUE when it did.
/obj/item/weapon/melee/stunbaton/proc/baton_stun(mob/living/M, mob/living/user)
	if (!on || !istype(M))
		return FALSE
	if (!cell || cell.charge < BATON_HIT_COST)
		on = FALSE
		to_chat(user, SPAN_WARNING("\The [src] is out of charge."))
		return FALSE
	cell.charge -= BATON_HIT_COST
	M.Stun(BATON_STUN)
	M.Weaken(BATON_STUN)
	M.visible_message(SPAN_DANGER("[M] is knocked down by \the [src]!"))
	playsound(get_turf(M), 'sound/weapons/Egloves.ogg', 50, TRUE)
	return TRUE

#undef SECURITY_STATUSES
#undef SECURITY_CHANNEL
#undef BRIG_MAX_MINUTES
#undef BATON_HIT_COST
#undef BATON_STUN
#undef SECURITY_CONSOLE_ICON
