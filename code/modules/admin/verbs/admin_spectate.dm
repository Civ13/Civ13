// Admin spectating tools (admins and moderators).
//
// "Hide Ghost" makes the admin's observer ghost invisible to every other
// player and ghost. It stays on for later aghosts until switched off.
//
// "View As Player" shares a player's camera: the admin's ghost follows the
// player, and the admin's client mirrors that player's eye, view size, screen
// (HUD, plane masters, darkness and line-of-sight masks) and client images, and
// copies the body's sight flags, so the admin sees what the player sees. A
// transparent shield over the mirrored screen swallows clicks, so nothing on the
// player's HUD can be used from the admin's side. Moving the ghost, following
// someone else, re-entering a body or "Stop Viewing Player" ends it. The
// mirrored view also ends when the player no longer has a live view to share.

#define ADMIN_VIEW_SYNC_DELAY 1 // deciseconds between camera syncs

var/global/list/datum/admin_player_view/admin_player_views = list()

/client/var/tmp/admin_ghost_hidden = FALSE
/client/var/tmp/datum/admin_player_view/admin_player_view

/mob/observer/ghost/var/tmp/admin_hidden = FALSE

/// Returns TRUE when client C may spectate players as an admin.
/proc/admin_spectate_allowed(client/C)
	return C && C.holder && (C.holder.rights & (R_ADMIN|R_MOD))

// Hides or shows this ghost to everyone else. SEE_SELF keeps it visible to its owner.
/// Hides or shows this admin ghost to players and other ghosts.
/mob/observer/ghost/proc/set_admin_hidden(hidden)
	hidden = hidden ? TRUE : FALSE
	if (admin_hidden == hidden)
		return
	admin_hidden = hidden
	if (hidden)
		invisibility = INVISIBILITY_MAXIMUM
		if (ghost_image)
			ghost_darkness_images -= ghost_image
			ghost_sightless_images -= ghost_image
			for (var/client/C in clients)
				C.images -= ghost_image
	else
		invisibility = initial(invisibility)
		if (ghost_image)
			if (ghost_image_flag & GHOST_IMAGE_DARKNESS)
				ghost_darkness_images |= ghost_image
			if (ghost_image_flag & GHOST_IMAGE_SIGHTLESS)
				ghost_sightless_images |= ghost_image
	updateallghostimages()

// True when this ghost should be left out of lists shown to user (players' follow/jump lists).
/// Returns TRUE when this ghost is an admin ghost that user cannot see.
/mob/observer/ghost/proc/admin_hidden_from(mob/user)
	return admin_hidden && !(user && user.client && user.client.holder)

// getfitmobs() for the ghost Follow / Jump to Mob verbs, without hidden admin ghosts for non-staff.
/// Returns the follow targets list, leaving out hidden admin ghosts.
/proc/ghost_follow_targets()
	var/list/mobs = getfitmobs()
	for (var/name in mobs.Copy())
		var/mob/observer/ghost/G = mobs[name]
		if (istype(G) && G.admin_hidden_from(usr))
			mobs -= name
	if (names_masked() && !(usr && usr.client && usr.client.holder))
		mobs = masked_follow_names(mobs)
	return mobs

/// Returns the follow list with each living character listed under what can be seen of them, so ghosts on masked worlds learn no names (recognition.dm).
/proc/masked_follow_names(list/mobs)
	. = list()
	for (var/name in mobs)
		var/mob/living/human/H = mobs[name]
		var/shown = name
		if (istype(H) && length(H.real_name))
			shown = replacetextEx(name, H.real_name, H.name)
		var/base = shown
		var/n = 1
		while (shown in .)
			shown = "[base] ([++n])"
		.[shown] = mobs[name]

/// Admin verb that toggles whether your admin ghost is visible to players and other ghosts.
/client/proc/toggle_admin_ghost_hidden()
	set category = "Admin"
	set name = "Hide Ghost"
	set desc = "Toggle whether your admin ghost is visible to players and other ghosts."
	if (!check_rights(R_ADMIN|R_MOD))
		return
	admin_ghost_hidden = !admin_ghost_hidden
	if (isghost(mob))
		var/mob/observer/ghost/G = mob
		G.set_admin_hidden(admin_ghost_hidden)
	if (admin_ghost_hidden)
		to_chat(src, SPAN_NOTICE("Your ghost is now hidden from players and other ghosts. It stays hidden whenever you aghost until you switch this off."))
	else
		to_chat(src, SPAN_NOTICE("Your ghost is visible again."))
	log_admin("[key_name(src)] [admin_ghost_hidden ? "hid" : "unhid"] their admin ghost")

// Keep the mode on this aghost only, never on the account or the living mob.
/// Admin verb that switches an admin ghost between seeing as a living body and full-bright sight through walls.
/client/proc/toggle_admin_ghost_sight()
	set category = "Admin"
	set name = "Toggle Aghost Sight"
	set desc = "Switch between seeing as a living body (lighting and line of sight) and full-bright sight through walls."
	if (!check_rights(R_ADMIN, TRUE, mob))
		return
	var/mob/observer/ghost/G = mob
	if (!istype(G) || !G.admin_ghosted)
		to_chat(src, SPAN_WARNING("Use Aghost before changing your ghost sight."))
		return
	if (admin_player_view)
		to_chat(src, SPAN_WARNING("Stop viewing the player before changing your ghost sight."))
		return
	G.admin_sight_selected = TRUE
	G.seedarkness = !G.seedarkness
	G.updateghostsight()
	to_chat(src, SPAN_NOTICE(G.seedarkness ? "Aghost sight: you see what a living body standing here would see." : "Aghost sight: full brightness through walls."))

// TRUE while this admin ghost sees as a living body: world lighting, wall
// occlusion and the living line-of-sight masks (los_lifecycle.dm).
/// Returns TRUE when this admin ghost has chosen to see the world as a living body.
/mob/observer/ghost/proc/admin_body_sight()
	return admin_ghosted && admin_sight_selected && seedarkness && client && !client.admin_player_view && client.holder && (client.holder.rights & R_ADMIN)

/// Admin verb that lets you see exactly what a chosen player sees, sharing their camera.
/client/proc/admin_view_player()
	set category = "Admin"
	set name = "View As Player"
	set desc = "See exactly what a player sees, sharing their camera."
	if (!check_rights(R_ADMIN|R_MOD))
		return
	var/list/choices = list()
	for (var/mob/M in mob_list)
		if (!M.client || M == mob || isnewplayer(M) || !get_turf(M))
			continue
		choices["[M.real_name || M.name] ([M.ckey])"] = M
	if (!choices.len)
		to_chat(src, SPAN_WARNING("No connected player is in the game world."))
		return
	var/pick = input(src, "Whose view do you want to share?", "View As Player") as null|anything in sortList(choices)
	if (!pick)
		return
	admin_start_player_view(choices[pick])

/// Admin verb that stops viewing a player's camera.
/client/proc/admin_stop_player_view()
	set category = "Admin"
	set name = "Stop Viewing Player"
	set desc = "Stop sharing a player's camera."
	if (!admin_player_view)
		to_chat(src, SPAN_WARNING("You are not viewing anyone."))
		return
	admin_player_view.stop(TRUE)

// Starts sharing M's camera, aghosting first. Returns TRUE when the view started.
/// Starts viewing mob M as a player. Returns TRUE on success, FALSE when it cannot be done.
/client/proc/admin_start_player_view(mob/M)
	if (!admin_spectate_allowed(src))
		return FALSE
	if (!istype(M) || QDELETED(M) || !get_turf(M))
		to_chat(src, SPAN_WARNING("That mob is not in the game world any more."))
		return FALSE
	if (M == mob || isnewplayer(M))
		to_chat(src, SPAN_WARNING("You cannot view that mob."))
		return FALSE
	var/client/player_client = M.client
	if (!player_client || player_client.mob != M)
		to_chat(src, SPAN_WARNING("That player is not connected to this mob."))
		return FALSE
	if (!config.allow_admin_jump)
		WWalert(src, "Admin jumping is disabled", "View As Player")
		return FALSE
	if (!isghost(mob))
		if (istype(mob, /mob/new_player))
			to_chat(src, SPAN_WARNING("Join or Observe first."))
			return FALSE
		admin_ghost()
		sleep(2)
	if (!isghost(mob) || M == mob)
		return FALSE
	// The target can disconnect or switch bodies while aghost waits above.
	if (!player_client || QDELETED(M) || M.client != player_client || player_client.mob != M || !get_turf(M))
		to_chat(src, SPAN_WARNING("That player's live view is no longer available."))
		return FALSE
	if (admin_player_view)
		admin_player_view.stop(FALSE)
	var/datum/admin_player_view/V = new(src, mob, M)
	if (!V.start())
		return FALSE
	log_admin("[key_name(src)] started viewing as [key_name(M)]")
	message_admins("[key_name_admin(src)] is viewing as [key_name_admin(M)]")
	return TRUE

// Swallows clicks over the mirrored HUD so the admin cannot press the player's buttons.
/obj/screen/admin_view_shield
	name = ""
	icon = 'icons/mob/screen1_full.dmi'
	icon_state = "blank"
	screen_loc = "WEST,SOUTH to EAST,NORTH"
	plane = HUD_PLANE
	layer = 1000
	mouse_opacity = 2

/obj/screen/admin_view_shield/Click()
	return

/obj/screen/admin_view_label
	name = "stop viewing"
	icon = null
	screen_loc = "CENTER-3,NORTH"
	plane = HUD_PLANE
	layer = 1001
	mouse_opacity = 2
	maptext_width = 224
	maptext_height = 32
	maptext_y = 4
	var/datum/admin_player_view/view

/obj/screen/admin_view_label/Click()
	if (view && usr && usr.client == view.viewer)
		view.stop(TRUE)

/obj/screen/admin_view_label/Destroy()
	view = null
	return ..()

/datum/admin_player_view
	should_save = FALSE
	var/client/viewer
	var/mob/observer/ghost/ghost
	var/mob/target
	var/client/target_client // follows the player into a new body (death, ghosting)
	var/active = FALSE
	var/list/own_screen
	var/list/own_images
	var/own_view
	var/own_dir
	var/own_sight
	var/own_see_in_dark
	var/list/mirrored_screen = list() // atom = TRUE
	var/list/mirrored_images = list() // image = TRUE
	var/obj/screen/admin_view_shield/shield // owned
	var/obj/screen/admin_view_label/label // owned
	var/sync_timer

/datum/admin_player_view/New(client/C, mob/observer/ghost/G, mob/M)
	..()
	viewer = C
	ghost = G
	target = M
	target_client = M.client

/datum/admin_player_view/Destroy()
	if (active)
		stop(FALSE)
	admin_player_views -= src
	QDEL_NULL(shield)
	QDEL_NULL(label)
	viewer = null
	ghost = null
	target = null
	target_client = null
	return ..()

/// Starts the shared view: saves the viewer's own display and mirrors the target's. Returns TRUE on success.
/datum/admin_player_view/proc/start()
	if (!viewer || !ghost || viewer.mob != ghost || !target)
		qdel(src)
		return FALSE
	// Drop the ghost's own line-of-sight masks first, so they are not saved as
	// its display or left over the mirrored one. stop() brings them back.
	if (viewer.los_context)
		viewer.los_context.retire()
	// So with the blanks over the storeys it doesn't watch: put back later, nothing would take them off.
	ghost.ghost_storey_sight_clear()
	own_screen = viewer.screen.Copy()
	own_images = viewer.images.Copy()
	own_view = viewer.view
	own_dir = viewer.dir
	own_sight = ghost.sight
	own_see_in_dark = ghost.see_in_dark
	shield = new
	label = new
	label.view = src
	ghost.ManualFollow(target)
	if (ghost.following != target)
		qdel(src)
		return FALSE
	active = TRUE
	viewer.admin_player_view = src
	admin_player_views += src
	relabel()
	if (!sync())
		stop(FALSE)
		return FALSE
	to_chat(viewer, SPAN_NOTICE("You are now seeing what [target] sees. Click the label at the top of the screen, use \"Stop Viewing Player\" or move your ghost to stop."))
	sync_timer = addtimer(CALLBACK(src, PROC_REF(tick)), ADMIN_VIEW_SYNC_DELAY, TIMER_LOOP | TIMER_STOPPABLE)
	return TRUE

/// Periodic update that keeps the view in sync and stops it if it can no longer be shown.
/datum/admin_player_view/proc/tick()
	if (active && !sync())
		stop(TRUE, TRUE)

/// Updates the on-screen label to name the player being viewed.
/datum/admin_player_view/proc/relabel()
	if (label)
		label.maptext = "<span style='color:#ffd24a;font-family:Verdana;font-size:7pt;-dm-text-outline:1px black'>Viewing as [html_encode(target ? target.name : "?")] - click to stop</span>"

// Follows the player into another body when their client moves (death, ghosting, cloning).
/// Switches the view to the body the target player now controls.
/datum/admin_player_view/proc/follow_player_client()
	if (!target_client || QDELETED(target_client.mob) || target_client.mob == target)
		return
	var/mob/M = target_client.mob
	if (M == ghost || isnewplayer(M) || !get_turf(M))
		return
	target = M
	ghost.ManualFollow(M)
	relabel()

// One camera sync. FALSE ends the view.
/// Copies the target player's view to the viewer. Returns FALSE when the view can no longer continue.
/datum/admin_player_view/proc/sync()
	if (!active || !viewer || QDELETED(ghost) || viewer.mob != ghost || !admin_spectate_allowed(viewer))
		return FALSE
	follow_player_client()
	if (QDELETED(target) || ghost.following != target)
		return FALSE
	// Mirror the same connected player, not an unoccupied or newly occupied body.
	var/client/T = target_client
	if (!T || T.mob != target || target.client != T)
		return FALSE
	var/atom/eye = T.eye ? T.eye : target
	if (viewer.eye != eye)
		viewer.eye = eye
	if (viewer.perspective != EYE_PERSPECTIVE)
		viewer.perspective = EYE_PERSPECTIVE
	var/wanted_view = T.view
	if (viewer.view != wanted_view)
		viewer.view = wanted_view
	// A view turned with the ship or vehicle they ride (sea_view.dm).
	if (viewer.dir != T.dir)
		viewer.dir = T.dir
	var/px = T.pixel_x
	var/py = T.pixel_y
	if (viewer.pixel_x != px)
		viewer.pixel_x = px
	if (viewer.pixel_y != py)
		viewer.pixel_y = py
	ghost.sight = target.sight
	ghost.see_invisible = target.see_invisible
	ghost.see_in_dark = target.see_in_dark

	var/list/want = list()
	for (var/A in T.screen)
		want[A] = TRUE
	want[shield] = TRUE
	want[label] = TRUE
	mirrored_screen = mirror(viewer.screen, want)

	want = list()
	for (var/I in T.images)
		want[I] = TRUE
	mirrored_images = mirror(viewer.images, want)
	return TRUE

// Makes current (a client's screen or images) hold exactly the keys of want. Returns want.
/// Updates the list current so it matches want, adding and removing entries as needed.
/datum/admin_player_view/proc/mirror(list/current, list/want)
	var/list/have = list()
	var/list/remove = list()
	for (var/A in current)
		if (!A || !want[A])
			remove += A
		else
			have[A] = TRUE
	var/list/add = list()
	for (var/A in want)
		if (!have[A])
			add += A
	if (remove.len)
		current -= remove
	if (add.len)
		current += add
	return want

// Takes the mirrored player's screen and images off the admin's lists and puts
// the admin's own back, with their ghost's plane masters even when the saved
// screen lacks them. Without its plane masters the lighting plane is not
// multiplied over the world and the view draws pitch black.
/// Removes mirrored display elements and restores the viewer's own screen and images.
/datum/admin_player_view/proc/put_back(list/screen, list/images)
	screen -= mirrored_screen
	images -= mirrored_images
	for (var/atom/A in own_screen)
		if (!QDELETED(A))
			screen |= A
	if (ghost && ghost.hud_used)
		for (var/key in ghost.hud_used.plane_masters)
			var/atom/P = ghost.hud_used.plane_masters[key]
			if (P && !QDELETED(P))
				screen |= P
		if (ghost.hud_used.void_backdrop && !QDELETED(ghost.hud_used.void_backdrop))
			screen |= ghost.hud_used.void_backdrop
	for (var/I in own_images)
		if (I)
			images |= I

// Ends the view. While the admin is still in the same ghost their own screen,
// images, eye and sight always come back, also when they switch straight to
// viewing someone else: the next view saves this screen as the admin's own, so
// a view ended without it left the later one restoring a screen with no plane
// masters, pitch black once the admin moved off. announce tells the admin and
// drops the follow. A new mob's Login rebuilds everything when they left the ghost.
/// Ends the shared view and restores the viewer's own display. Optionally announces it.
/datum/admin_player_view/proc/stop(announce = TRUE, live_view_unavailable = FALSE)
	if (!active)
		return
	active = FALSE
	admin_player_views -= src
	if (sync_timer)
		deltimer(sync_timer)
		sync_timer = null
	if (viewer && viewer.admin_player_view == src)
		viewer.admin_player_view = null
	if (viewer && !QDELETED(ghost) && viewer.mob == ghost)
		put_back(viewer.screen, viewer.images)
		viewer.eye = ghost
		viewer.perspective = MOB_PERSPECTIVE
		viewer.view = own_view
		viewer.dir = own_dir
		viewer.pixel_x = 0
		viewer.pixel_y = 0
		ghost.sight = own_sight
		ghost.see_in_dark = own_see_in_dark
		ghost.updateghostsight()
		ghost.ghost_storey_sight_update(TRUE)
		if (announce)
			if (target && ghost.following == target)
				ghost.stop_following()
			if (live_view_unavailable)
				to_chat(viewer, SPAN_NOTICE("The player's live view is no longer available. Returned to your ghost view."))
			else
				to_chat(viewer, SPAN_NOTICE("You stopped viewing as [target ? target : "the player"]."))
	mirrored_screen = list()
	mirrored_images = list()
	own_screen = null
	own_images = null
	if (!QDELING(src))
		qdel(src)

#undef ADMIN_VIEW_SYNC_DELAY
