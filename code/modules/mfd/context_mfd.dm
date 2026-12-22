// ============================================================
// The context display (docs/vehicle-mfd.md "Context display")
// ------------------------------------------------------------
// One display window that follows the character instead of the thing it was
// opened from. Every reading, the frame asks mfd_context_source() what the
// character is working now and shows that source's own pages:
//
// 1. a pinned source, while it still answers mfd_usable() (STATUS pins the
//    character's own personal status pages);
// 2. a vehicle station they are actually at: a crew seat of a car or tank,
//    the pilot's seat or a seat aboard an aircraft, the inside of a personal
//    submersible, a train cab, a tiller, helm or diving station they have
//    used and still stand at, or aboard a train;
// 3. a job: a long timed action in progress, or a station they worked and
//    stand at (the WORK page, context_work.dm);
// 4. indoors, the ROOM page of the room they stand in (context_room.dm);
// 5. elsewhere on the ground, the TRAVEL page (context_travel.dm);
// 6. otherwise (inside something that is no vehicle) their own status pages.
//
// Walking past a tiller or a helm never takes the display: those answer
// mfd_usable() to anyone within a tile, so the context display only counts
// one the character has worked (mfd_context_station_used()) and leaves it as
// soon as they step away.
//
// Every reading carries a token that changes whenever the source does, and
// the window sends it back with each order. An order with an old token is
// dropped, so a key pressed for one vehicle can never reach the next one; the
// frame then asks the source's mfd_usable() again before the order goes on.
// Page settings of the old source are dropped with it. Nothing here is saved.
// ============================================================

#define MFD_CONTEXT_SLOT 3 // the context display's key in vehicle_mfds(), clear of the two ordinary displays
#define MFD_CONTEXT_STEP 5 // deciseconds between readings, as the ordinary displays
#define MFD_CONTEXT_SIZE "900x640"

// The tiller, helm or diving station this character last worked, as a weak
// reference: kept only while they stand at it.
/mob/living/human/var/tmp/datum/weakref/mfd_station_used = null

/// Notes that H worked station, so their context display may follow it.
/proc/mfd_context_station_used(mob/living/human/H, atom/station)
	if (istype(H) && station)
		H.mfd_station_used = WEAKREF(station)

/// Returns the station H worked and still stands at, or null.
/mob/living/human/proc/mfd_worked_station()
	if (!mfd_station_used)
		return null
	var/atom/A = mfd_station_used.resolve()
	if (!A || QDELETED(A) || !A.mfd_usable(src))
		mfd_station_used = null
		return null
	return A

// The vehicle or station H is working now, or null when there is none.
/// Returns the source whose pages H's context display shows now, or null.
/proc/mfd_context_source(mob/living/human/H)
	if (!istype(H))
		return null
	// Inside a personal submersible.
	if (istype(H.loc, /obj/structure/submersible))
		var/obj/structure/submersible/S = H.loc
		if (S.mfd_usable(H))
			return S
	if (!isturf(H.loc))
		return null
	// A crew seat of a car, truck, APC or tank.
	var/list/crew = tank_crew_station(H)
	if (crew && crew[2])
		var/obj/structure/vehicleparts/axis/V = crew[2]
		if (!QDELETED(V) && V.mfd_usable(H))
			return V
	// Clamped to an orbital pod's hull (docking_view.dm).
	if (istype(H.buckled, /obj/structure/orbit_pod))
		var/obj/structure/orbit_pod/P = H.buckled
		if (!QDELETED(P) && P.mfd_usable(H))
			return P
	// The pilot's seat, or aboard an aircraft.
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in H.loc)
		var/obj/structure/vehicleparts/axis/aircraft/A = F.aircraft()
		if (A && !QDELETED(A) && A.mfd_usable(H))
			return A
	// A train cab.
	var/obj/structure/trains/locomotive/E = train_cab_engine(H)
	if (E && E.mfd_usable(H))
		return E
	// A tiller, helm or diving station worked and still stood at.
	var/atom/worked = H.mfd_worked_station()
	if (worked)
		return worked
	// Aboard a train.
	var/obj/structure/trains/T = train_beside(H)
	if (T && !QDELETED(T) && T.mfd_usable(H))
		return T
	return null

// ---------------------------------------------------------------- the display

/datum/vehicle_mfd/context
	slot = MFD_CONTEXT_SLOT
	// Bumped each time the source changes; orders must carry the current one.
	var/token = 1
	// The source held in place of the context while it lasts; the viewer for STATUS.
	var/atom/pinned = null
	// The WORK page's source, made the first time the character works.
	var/obj/context_work_survey/work = null // owned
	// The ROOM page's source, made the first time the character stands in a room.
	var/obj/context_room_survey/room = null // owned
	// The TRAVEL page's source, made the first time the character is out on foot.
	var/obj/context_travel_survey/travel = null // owned

/datum/vehicle_mfd/context/Destroy()
	pinned = null
	QDEL_NULL(work)
	QDEL_NULL(room)
	QDEL_NULL(travel)
	return ..()

/// Returns the context display M has open, or null.
/proc/mfd_context_of(mob/M)
	var/datum/vehicle_mfd/context/C = vehicle_mfd_of(M, MFD_CONTEXT_SLOT)
	return istype(C) ? C : null

/// Returns TRUE while the viewer may keep the context display open, whatever it shows.
/datum/vehicle_mfd/context/proc/viewer_ok()
	return viewer && !QDELETED(viewer) && viewer.client && viewer.stat == CONSCIOUS

// The source to show now: the pin while it lasts, else the context, else the
// character's own status.
/// Returns the source the context display shows now.
/datum/vehicle_mfd/context/proc/pick_source()
	if (pinned)
		var/list/P = !QDELETED(pinned) && pinned.mfd_usable(viewer) ? pinned.mfd_pages(viewer) : null
		if (islist(P) && P.len)
			return pinned
		pinned = null
	var/atom/A = mfd_context_source(viewer)
	if (A)
		var/list/P = A.mfd_pages(viewer)
		if (islist(P) && P.len)
			return A
	if (!work)
		work = new /obj/context_work_survey(null, viewer)
	if (work.mfd_usable(viewer))
		return work
	if (!room)
		room = new /obj/context_room_survey(null, viewer)
	if (room.mfd_usable(viewer))
		return room
	if (!travel)
		travel = new /obj/context_travel_survey(null, viewer)
	if (travel.mfd_usable(viewer))
		return travel
	return viewer

// Follows the character: a new source gets a new token, its first page and
// no settings, so nothing of the old one carries over.
/// Moves the display to the source the character works now. Returns TRUE when it changed.
/datum/vehicle_mfd/context/proc/follow()
	var/atom/A = pick_source()
	if (A == source)
		return FALSE
	source = A
	token++
	settings = null
	page = null
	return TRUE

/datum/vehicle_mfd/context/reading()
	var/list/R = ..()
	R["slot"] = "CTX"
	R["other"] = FALSE
	R["ctx"] = list(
		"t" = token,
		"status" = source == viewer,
		"pinned" = !!pinned,
		"where" = mfd_context_word())
	return R

/// Returns one word for what the context display follows now.
/datum/vehicle_mfd/context/proc/mfd_context_word()
	if (pinned)
		return pinned == viewer ? "STATUS" : "PINNED"
	if (source == viewer)
		return "STATUS"
	if (source == work)
		return "WORK"
	if (source == room)
		return "ROOM"
	return source == travel ? "TRAVEL" : "VEHICLE"

/datum/vehicle_mfd/context/tick()
	timer = null
	if (!viewer_ok())
		close()
		return
	follow()
	send(FALSE)
	timer = addtimer(CALLBACK(src, PROC_REF(tick)), MFD_CONTEXT_STEP, TIMER_STOPPABLE)

/datum/vehicle_mfd/context/Topic(href, list/href_list)
	var/mob/living/M = usr
	if (M != viewer || mfd_context_of(M) != src)
		return
	if (href_list["close"])
		qdel(src)
		return
	var/order = href_list["mfd"]
	if (!order || order == "other")
		return
	// An order from a page of the source before this one is dropped.
	if (text2num(href_list["t"]) != token)
		return
	switch (order)
		if ("status")
			pinned = pinned == viewer ? null : viewer
			follow()
			send()
			return
		if ("pin")
			pinned = pinned ? null : source
			follow()
			send()
			return
	return ..()

/// Opens the context display for M, or brings back the one open. Returns null when it opened, or a refusal.
/proc/mfd_context_open(mob/living/human/M)
	if (!istype(M) || !M.client)
		return "There is nothing to show."
	var/datum/vehicle_mfd/context/old = mfd_context_of(M)
	if (old)
		qdel(old)
	var/datum/vehicle_mfd/context/V = new
	V.viewer = M
	V.follow()
	vehicle_mfds()["\ref[M]#[MFD_CONTEXT_SLOT]"] = V
	var/list/data = list("REF" = "\ref[V]", "FIRST" = V.reading())
	// Names are players' words: no "<" may close the page's script block.
	var/json = replacetext(json_encode(data), "<", "\\u003c")
	show_browse(M, replacetext(vehicle_mfd_page(), "@@DATA@@", json), "window=[V.window()];size=[MFD_CONTEXT_SIZE]")
	onclose(M, V.window(), V)
	V.timer = addtimer(CALLBACK(V, TYPE_PROC_REF(/datum/vehicle_mfd, tick)), MFD_CONTEXT_STEP, TIMER_STOPPABLE)
	return null

/// Player verb: opens the context display.
/mob/living/human/verb/context_display()
	set name = "Context Display"
	set category = "IC"
	set desc = "Open one display that follows what you are doing: the vehicle or station you work, or your own status."
	if (usr != src)
		return
	var/why = mfd_context_open(src)
	if (why)
		to_chat(src, SPAN_WARNING(why))

// ---------------------------------------------------------------- open on login

// Saved with the player's preferences (preferences_saving&loading&del.dm).
/datum/preferences/var/context_display_login = FALSE

/// Opens H's context display a moment after they log in, when the player asked for it.
/client/proc/context_display_login(mob/living/human/H)
	if (!prefs || !prefs.context_display_login || !istype(H) || mfd_context_of(H))
		return
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(context_display_login_open), H), 20)

/// Opens the context display for H if they are still the one logged in.
/proc/context_display_login_open(mob/living/human/H)
	if (!istype(H) || QDELETED(H) || !H.client || H.stat == DEAD || mfd_context_of(H))
		return
	mfd_context_open(H)

/client/verb/toggle_context_display_login()
	set name = "Context Display On Login"
	set category = "OOC"
	set desc = "Open the Context Display by itself whenever you log in to a character."
	if (!prefs)
		return
	prefs.context_display_login = !prefs.context_display_login
	prefs.save_preferences()
	to_chat(src, SPAN_NOTICE("The Context Display will [prefs.context_display_login ? "now" : "no longer"] open when you log in. Use <b>Context Display On Login</b> again to change it."))

// ---------------------------------------------------------------- the HUD key

// The Context Display verb as a HUD button, in every HUD style (datums/hud.dm).
// A click opens the display; a click while it is open opens it afresh.
/obj/screen/context_display
	name = "context display"
	desc = "Context Display: one display that follows what you are doing - the vehicle or station you work, your job, the room, or your own status. Click to open it."
	icon_state = "context_display"

/obj/screen/context_display/Click()
	if (usr != parentmob || !ishuman(usr))
		return TRUE
	var/why = mfd_context_open(usr)
	if (why)
		to_chat(usr, SPAN_WARNING(why))
	return TRUE

#undef MFD_CONTEXT_SLOT
#undef MFD_CONTEXT_STEP
#undef MFD_CONTEXT_SIZE
