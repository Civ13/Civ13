// Body Status: one personal window for the calorie store, the stomach, the
// nutrient reserves, malnourishment, and the bladder and bowels, plus the small
// HUD tile that appears when the character needs the toilet. The numbers come
// from body_status_data() (calories.dm). Its buttons use the existing emote verbs.

// How often the window re-reads which way each nutrient reserve is moving.
#define BODY_TREND_WINDOW (1 MINUTE)
// A change this large inside one window shows at once (a meal just eaten).
#define BODY_TREND_JUMP 2

/// Player verb: opens the Body Status window.
/mob/living/human/verb/body_status()
	set name = "Body Status"
	set category = "IC"
	set desc = "See your calories, stomach, nutrients, bladder and bowels."
	show_body_status()

/// Opens the Body Status window for this human, or refreshes the one already open.
/mob/living/human/proc/show_body_status()
	if (!nano_viewer_present(src))
		return
	var/mob/living/human/user = src
	var/ui_key = "body_status"
	var/datum/nanoui/tgui/body_status/ui = GLOB.nanomanager.get_open_ui(user, src, ui_key)
	if (istype(ui))
		ui.update(TRUE)
		return
	var/list/data = body_status_data()
	// Keep the status readable when the player cannot act.
	ui = new /datum/nanoui/tgui/body_status(user, src, ui_key, "body_status.tmpl", "Body Status", 520, 720, _state = body_status_state)
	ui.settle_trends(data)
	// Closing this reader must not unset an unrelated machine interaction.
	ui.use_on_close_logic(FALSE)
	ui.set_initial_data(data)
	ui.open()
	// Refreshes while it is open; an update that changes nothing is not sent.
	ui.set_auto_update(TRUE)

var/global/datum/topic_state/body_status/body_status_state = new

/datum/topic_state/body_status/can_use_topic(src_object, mob/user)
	if (src_object != user || !ishuman(user) || !nano_viewer_present(user))
		return STATUS_CLOSE
	return max(STATUS_UPDATE, user.shared_nano_interaction())

/datum/nanoui/tgui/body_status
	// Reserves at the start of the current trend window, by group name.
	var/list/trend_base = null
	// The trend last worked out for each group.
	var/list/trend_shown = null
	var/trend_time = 0

/datum/nanoui/tgui/body_status/allowed_actions()
	return list("pee", "poop")

/datum/nanoui/tgui/body_status/act_typed(action, list/params)
	var/mob/living/human/H = user
	if (!istype(H) || src_object != H || !state || H.CanUseTopic(H, state) != STATUS_INTERACTIVE)
		return TRUE
	var/verb_path
	switch (action)
		if ("pee")
			verb_path = /mob/living/human/verb/pee
		if ("poop")
			verb_path = /mob/living/human/verb/poop
		else
			return TRUE
	if (!(verb_path in H.verbs))
		to_chat(H, SPAN_WARNING("That action is unavailable."))
	else if (world.time < H.next_emote["normal"])
		to_chat(H, SPAN_NOTICE("Wait a moment before trying again."))
	else
		call(H, verb_path)()
	update()
	return TRUE

// body_status_data() compares each reserve with its value at the previous call.
// This window calls it every refresh, where that difference is always about
// zero, so it keeps its own baseline: the first look keeps the proc's answer
// (the change since the player last looked), later looks compare over a minute.
/// Replaces each group's trend in data with the trend over this window's own baseline.
/datum/nanoui/tgui/body_status/proc/settle_trends(list/data)
	var/list/groups = data ? data["groups"] : null
	if (!islist(groups))
		return
	var/first = !islist(trend_shown)
	if (first)
		trend_shown = list()
		trend_base = list()
		trend_time = world.time
	var/window_over = world.time - trend_time >= BODY_TREND_WINDOW
	for (var/list/G in groups)
		var/group = G["name"]
		var/value = G["value"]
		if (!istext(group) || !isnum(value))
			continue
		if (first || !isnum(trend_base[group]))
			trend_shown[group] = G["trend"]
			trend_base[group] = value
			continue
		var/delta = value - trend_base[group]
		if (window_over)
			trend_shown[group] = delta >= 1 ? "rising" : (delta <= -1 ? "falling" : "steady")
			trend_base[group] = value
		else if (delta >= BODY_TREND_JUMP)
			trend_shown[group] = "rising"
		else if (delta <= -BODY_TREND_JUMP)
			trend_shown[group] = "falling"
		G["trend"] = trend_shown[group]
	if (window_over)
		trend_time = world.time

// The window belongs to one body and shows only that body to its own player.
/datum/nanoui/tgui/body_status/update(var/force_open = FALSE)
	var/mob/living/human/H = user
	if (!istype(H) || src_object != user || !state)
		close()
		return
	var/list/data = H.body_status_data()
	settle_trends(data)
	if (force_open)
		reinitialise(new_initial_data = data)
	else
		push_data(data)

// ---------------------------------------------------------------- toilet tile
// Hidden until the bladder or the bowels ask for attention, then coloured by
// the worse of the two: 1 need to go, 2 really need to go, 3 urgent.
/obj/screen/toilet
	name = "toilet"
	desc = "You need the toilet. Click to open Body Status."
	icon_state = "toilet1"
	invisibility = 101
	process_flag = TRUE
	// The stage on screen, so the tile is touched only when it changes.
	var/shown = 0

/obj/screen/toilet/New()
	..()
	update_icon()

/obj/screen/toilet/process()
	update_icon()

/obj/screen/toilet/update_icon()
	var/mob/living/human/H = parentmob
	var/stage = 0
	if (istype(H) && H.stat != DEAD)
		stage = max(H.excrement_stage_of("bladder"), H.excrement_stage_of("bowels"))
	if (stage == shown)
		return
	shown = stage
	if (!stage)
		invisibility = 101
		scoped_invisible = FALSE
		return
	icon_state = "toilet[stage]"
	name = stage >= 3 ? "urgently need the toilet" : (stage == 2 ? "really need the toilet" : "need the toilet")
	// Scope mode hides the HUD controls (handle_ui_visibility); a tile that
	// turns up meanwhile waits for the scope to come down.
	var/scoped = H.client && H.using_look()
	invisibility = scoped ? 100 : 0
	scoped_invisible = scoped ? TRUE : FALSE

/obj/screen/toilet/Click()
	var/mob/living/human/H = parentmob
	if (usr != H || !istype(H))
		return TRUE
	H.show_body_status()
	return TRUE

#undef BODY_TREND_WINDOW
#undef BODY_TREND_JUMP
