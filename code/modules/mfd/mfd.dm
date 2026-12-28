// ============================================================
// Multi-function displays (docs/vehicle-mfd.md)
// ------------------------------------------------------------
// An optional window of pages for whoever works a vehicle: what the small HUD
// panel shows and more, laid out large, with soft keys round the screen. The
// frame - windows, timed readings, page changes and the pace of orders - and
// the mfd_* procs an atom answers are the shared core's
// (core/core/modules/mfd/mfd.dm). This file gives it Civ13's window,
// vehicle_mfd_page() (mfd_page.dm), and the names Civ13 code calls it by.
// ============================================================

/// Called when a display of this source closes. Ephemeral surveys override it to clean up.
/datum/proc/mfd_closed(mob/user, datum/mfd/view)
	return

/// Returns TRUE when any open display other than closing still shows source.
/proc/mfd_source_still_open(datum/source, datum/mfd/closing = null)
	var/datum/mfd_frame/F = mfd_frame()
	if (!F || !F.open)
		return FALSE
	for (var/key in F.open)
		var/datum/mfd/D = F.open[key]
		if (D && D != closing && !QDELETED(D) && D.source == source)
			return TRUE
	return FALSE

/datum/mfd_frame/civ13
	window_prefix = "vehicle_mfd"

/datum/mfd_frame/civ13/page_html()
	return vehicle_mfd_page()

/datum/mfd_frame/civ13/viewer_ok(mob/M)
	return ..() && isliving(M) && M.stat == CONSCIOUS

/datum/mfd_frame/civ13/show_window(mob/M, html, window)
	mfd_send_assets(M)
	show_browse(M, html, "window=[window];size=[size]")

/datum/mfd_frame/civ13/close_window(mob/M, window)
	if (M && M.client)
		show_browse(M, null, "window=[window]")

/datum/mfd_frame/civ13/opened(mob/M, datum/mfd/D)
	onclose(M, D.window(), D)
	if (D && !QDELETED(D))
		if (D.source)
			RegisterSignal(D, COMSIG_QDELETING, PROC_REF(on_display_closing))
		if (D.setting("steady_reset"))
			D.set_setting("steady_reset", FALSE)
			D.last_reading_digest = md5(json_encode(D.reading()))
			D.last_reading_sent = world.time

/datum/mfd_frame/civ13/push(mob/M, window, fn, text)
	..()
	if (fn != "mfdData" || !M)
		return
	var/slot_num = text2num(copytext(window, length(window_prefix) + 1))
	var/datum/mfd/D = isnum(slot_num) ? display_of(M, slot_num) : null
	if (D && D.setting("steady_reset"))
		D.set_setting("steady_reset", FALSE)
		D.last_reading_digest = md5(json_encode(D.reading()))

/// Notifies a display's source when the display closes.
/datum/mfd_frame/civ13/proc/on_display_closing(datum/mfd/D, force)
	SIGNAL_HANDLER
	if (!D)
		return
	var/datum/S = D.source
	var/mob/M = D.viewer
	if (S && !QDELETED(S))
		S.mfd_closed(M, D)

/datum/mfd_frame/civ13/close_all(mob/M, datum/source = null)
	..()
	var/datum/mfd/context/C = mfd_context_of(M)
	if (C && (!source || C.source == source))
		C.close()

/// Shows on view that an order worked, in the green of good news, and returns null. Without a view it returns text, as a refusal would be.
/proc/mfd_done(datum/mfd/view, text)
	if (!view || !view.viewer)
		return text
	mfd_frame().push(view.viewer, view.window(), "mfdDone", "[text]")
	return null

/// Returns the open display of mob M in slot, or null.
/proc/vehicle_mfd_of(mob/M, slot)
	return mfd_frame().display_of(M, slot)

/// Opens a display of source for M. Returns null when it opened, or a refusal text.
/proc/vehicle_mfd_open(mob/living/M, datum/source, slot = 0, page = null)
	return mfd_frame().open_display(M, source, slot, page)

/// Closes every display M has open of source, or of anything when source is null.
/proc/vehicle_mfd_close_all(mob/M, datum/source = null)
	mfd_frame().close_all(M, source)
