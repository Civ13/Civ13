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

/datum/mfd_frame/civ13
	window_prefix = "vehicle_mfd"

/datum/mfd_frame/civ13/page_html()
	return vehicle_mfd_page()

/datum/mfd_frame/civ13/viewer_ok(mob/M)
	return ..() && isliving(M) && M.stat == CONSCIOUS

/datum/mfd_frame/civ13/show_window(mob/M, html, window)
	show_browse(M, html, "window=[window];size=[size]")

/datum/mfd_frame/civ13/close_window(mob/M, window)
	if (M && M.client)
		show_browse(M, null, "window=[window]")

/datum/mfd_frame/civ13/opened(mob/M, datum/mfd/D)
	onclose(M, D.window(), D)

/// Returns the open display of mob M in slot, or null.
/proc/vehicle_mfd_of(mob/M, slot)
	return mfd_frame().display_of(M, slot)

/// Opens a display of source for M. Returns null when it opened, or a refusal text.
/proc/vehicle_mfd_open(mob/living/M, atom/source, slot = 0, page = null)
	return mfd_frame().open_display(M, source, slot, page)

/// Closes every display M has open of source, or of anything when source is null.
/proc/vehicle_mfd_close_all(mob/M, atom/source = null)
	mfd_frame().close_all(M, source)
