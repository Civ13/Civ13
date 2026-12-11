// ============================================================
// Multi-function displays (docs/vehicle-mfd.md)
// ------------------------------------------------------------
// An optional window of pages for whoever works a vehicle: what the small HUD
// panel shows and more, laid out large, with soft keys round the screen. Each
// display is a window of its own, so it can be dragged onto a second monitor;
// a player may have MFD_SLOTS of them open at once, each on its own page.
//
// Any atom can offer displays by answering the mfd_* procs below. The frame
// here owns the windows, the timed readings, page changes and the pace of
// orders; the vehicle decides who may watch, what each page reads and what
// an order does, so its own checks, costs and refusals stand.
//
// The window is vehicle_mfd_page() (mfd_page.dm). It sends
// ?src=REF;mfd=<order>;p=<page>;v=<value> and the server answers with
// mfdData(json of reading()) and mfdSay(text). Nothing here is saved.
// ============================================================

#define MFD_WINDOW "vehicle_mfd"
#define MFD_SLOTS 2        // displays one player may have open at once
#define MFD_STEP 5         // deciseconds between readings
#define MFD_REPEAT 50      // resend a steady reading after five seconds
#define MFD_ORDER_GAP 2    // deciseconds between orders from one display: a held key repeats no faster
#define MFD_SIZE "900x640"

// "\ref[mob]#slot" -> /datum/vehicle_mfd. A proc with a static list, not a
// global: the world's global init proc has no room for more.
/// Returns the static list of open displays.
/proc/vehicle_mfds()
	var/static/list/open
	if (!open)
		open = list()
	return open

/// Returns the open display of mob M in slot, or null.
/proc/vehicle_mfd_of(mob/M, slot)
	return vehicle_mfds()["\ref[M]#[slot]"]

// ---------------------------------------------------------------- what a vehicle answers

// The pages it offers user, in the order of the soft keys, or null when it
// offers none to them. Page ids are short upper-case words ("DRIVE").
/// Returns the list of display pages this object offers user, or null.
/atom/proc/mfd_pages(mob/user)
	return null

// Which family of page layouts draws its pages ("train", "hull"): two
// vehicles may both have a page called DRIVE that look nothing alike.
/// Returns the layout family the display window draws this object's pages with.
/atom/proc/mfd_kind()
	return ""

/// Returns the name shown at the top of this object's displays.
/atom/proc/mfd_title(mob/user)
	return "[name]"

// TRUE while user may keep a display of it open: where they stand, whether
// they are awake. Checked before every reading and every order.
/// Returns TRUE while user may watch this object's displays.
/atom/proc/mfd_usable(mob/user)
	return FALSE

// What page shows now: an associative list the window draws. view holds the
// page's own settings (view.setting()).
/// Returns the reading of page for user's display view.
/atom/proc/mfd_reading(page, mob/user, datum/vehicle_mfd/view)
	return list()

// Carries out an order pressed on page. Returns a refusal text, or null.
/// Carries out order with value from page of user's display view. Returns a refusal text or null.
/atom/proc/mfd_order(page, order, value, mob/user, datum/vehicle_mfd/view)
	return "Nothing answers."

// ---------------------------------------------------------------- the display

/datum/vehicle_mfd
	var/mob/living/viewer = null
	var/atom/source = null
	var/slot = 1
	var/page = null
	// Settings a page keeps while the display is open, such as a range: key -> value.
	var/list/settings = null
	var/timer = null
	var/last_order = -100
	var/last_reading_json = null
	var/last_reading_sent = 0

/datum/vehicle_mfd/Destroy()
	if (timer)
		deltimer(timer)
		timer = null
	var/list/open = vehicle_mfds()
	var/key = "\ref[viewer]#[slot]"
	if (viewer && open[key] == src)
		open -= key
	viewer = null
	source = null
	settings = null
	return ..()

/// Returns the window id of this display.
/datum/vehicle_mfd/proc/window()
	return "[MFD_WINDOW][slot]"

/// Returns the page setting key, or default when it was never set.
/datum/vehicle_mfd/proc/setting(key, default = null)
	if (settings && !isnull(settings[key]))
		return settings[key]
	return default

/// Keeps value as the page setting key while the display is open.
/datum/vehicle_mfd/proc/set_setting(key, value)
	LAZYINITLIST(settings)
	settings[key] = value

/// Returns TRUE while the viewer may keep this display open.
/datum/vehicle_mfd/proc/usable()
	if (!viewer || QDELETED(viewer) || !viewer.client || viewer.stat != CONSCIOUS)
		return FALSE
	if (!source || QDELETED(source) || !source.mfd_usable(viewer))
		return FALSE
	return TRUE

/// Returns the pages the source offers the viewer now.
/datum/vehicle_mfd/proc/pages()
	var/list/P = source.mfd_pages(viewer)
	return islist(P) ? P : list()

/// Returns what the window shows now.
/datum/vehicle_mfd/proc/reading()
	var/list/P = pages()
	if (!(page in P))
		page = P.len ? P[1] : null
	var/list/R = list(
		"title" = source.mfd_title(viewer),
		"kind" = source.mfd_kind(),
		"slot" = slot,
		"slots" = MFD_SLOTS,
		"page" = page,
		"pages" = P,
		"other" = !!vehicle_mfd_of(viewer, slot == 1 ? 2 : 1))
	R["d"] = page ? source.mfd_reading(page, viewer, src) : list()
	return R

/// Sends a reading to the window. Only timer-driven identical readings can be skipped.
/datum/vehicle_mfd/proc/send(force = TRUE)
	var/json = json_encode(reading())
	if (!force && json == last_reading_json && world.time - last_reading_sent < MFD_REPEAT)
		return
	// The browser can still be loading when a reading goes out. Resend a
	// steady reading periodically, and always answer page changes and orders.
	last_reading_json = json
	last_reading_sent = world.time
	viewer << output(list2params(list(json)), "[window()].browser:mfdData")

/// Shows a line of text in the window.
/datum/vehicle_mfd/proc/say(text)
	viewer << output(list2params(list("[text]")), "[window()].browser:mfdSay")

/// Closes the window and ends the display.
/datum/vehicle_mfd/proc/close()
	if (viewer && viewer.client)
		show_browse(viewer, null, "window=[window()]")
	qdel(src)

/// Polls for a changed reading, or shuts the display.
/datum/vehicle_mfd/proc/tick()
	timer = null
	if (!usable())
		close()
		return
	send(FALSE)
	timer = addtimer(CALLBACK(src, PROC_REF(tick)), MFD_STEP, TIMER_STOPPABLE)

// Opens a display of source for M. slot 0 takes the first free one; a page
// not given is the first one no other display of M already shows.
/// Opens a display of source for M. Returns null when it opened, or a refusal text.
/proc/vehicle_mfd_open(mob/living/M, atom/source, slot = 0, page = null)
	if (!istype(M) || !M.client || !source || QDELETED(source))
		return "There is nothing to show."
	if (!source.mfd_usable(M))
		return "You are not where you could read it."
	var/list/P = source.mfd_pages(M)
	if (!islist(P) || !P.len)
		return "It has no display for you."
	if (!slot)
		for (var/i in 1 to MFD_SLOTS)
			if (!vehicle_mfd_of(M, i))
				slot = i
				break
		if (!slot)
			return "Both displays are open already."
	if (slot < 1 || slot > MFD_SLOTS)
		return "There is no such display."
	var/datum/vehicle_mfd/old = vehicle_mfd_of(M, slot)
	if (old)
		qdel(old)
	if (!(page in P))
		page = null
		var/list/shown = list()
		for (var/i in 1 to MFD_SLOTS)
			var/datum/vehicle_mfd/other = vehicle_mfd_of(M, i)
			if (other && other.source == source)
				shown += other.page
		for (var/p in P)
			if (!(p in shown))
				page = p
				break
		if (!page)
			page = P[1]
	var/datum/vehicle_mfd/V = new
	V.viewer = M
	V.source = source
	V.slot = slot
	V.page = page
	vehicle_mfds()["\ref[M]#[slot]"] = V
	var/list/data = list("REF" = "\ref[V]", "FIRST" = V.reading())
	// Names are players' words: no "<" may close the page's script block.
	var/json = replacetext(json_encode(data), "<", "\\u003c")
	show_browse(M, replacetext(vehicle_mfd_page(), "@@DATA@@", json), "window=[V.window()];size=[MFD_SIZE]")
	onclose(M, V.window(), V)
	V.timer = addtimer(CALLBACK(V, TYPE_PROC_REF(/datum/vehicle_mfd, tick)), MFD_STEP, TIMER_STOPPABLE)
	return null

/// Closes every display M has open of source, or of anything when source is null.
/proc/vehicle_mfd_close_all(mob/M, atom/source = null)
	for (var/i in 1 to MFD_SLOTS)
		var/datum/vehicle_mfd/V = vehicle_mfd_of(M, i)
		if (V && (!source || V.source == source))
			V.close()

/datum/vehicle_mfd/Topic(href, list/href_list)
	var/mob/living/M = usr
	if (M != viewer || vehicle_mfd_of(M, slot) != src)
		return
	if (href_list["close"])
		qdel(src)
		return
	var/order = href_list["mfd"]
	if (!order || !usable())
		return
	var/value = href_list["v"]
	if (!isnull(value) && (!istext(value) || length(value) > 60))
		return
	switch (order)
		// Turning pages and opening the other display cost nothing and are never held back.
		if ("page")
			if (value in pages())
				page = value
				send()
			return
		if ("other")
			var/why = vehicle_mfd_open(M, source, slot == 1 ? 2 : 1)
			if (why)
				say(why)
			else
				send()
			return
	// An order pressed on a page that is no longer shown is dropped.
	if (href_list["p"] != page)
		return
	if (world.time < last_order + MFD_ORDER_GAP)
		return
	last_order = world.time
	var/why = source.mfd_order(page, order, value, M, src)
	say(why ? "[why]" : "")
	if (!QDELETED(src))
		send()

#undef MFD_WINDOW
#undef MFD_SLOTS
#undef MFD_STEP
#undef MFD_REPEAT
#undef MFD_ORDER_GAP
#undef MFD_SIZE
