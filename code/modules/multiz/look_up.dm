// Looking up: a player under open sky, in a stairwell, under a hole in a roof or
// at the foot of a ladder can turn their view to the level above, to see who
// stands on the roofs and walls around them. A roof or a floor overhead blocks
// it. The view stays on the level above until the player moves, presses again
// or can no longer look; a label at the top of the screen says so and stops it
// when clicked. The level above shows the level below through its open air
// (open_air_view.dm), so the player still sees the ground, darkened, around
// their own feet.
//
// IC > Look Up toggles it; so does Alt+clicking the HUD up arrow.

/mob/living/human/var/tmp/turf/looking_up_at = null
/mob/living/human/var/tmp/obj/screen/look_up_label/look_up_label = null // owned
/client/var/tmp/list/look_up_masks
// Clients that hold any Look Up mask. Masks are found from the client side
// only: no turf or proxy keeps a reference to a client, so a client that goes
// away (or a proxy that is deleted) leaves nothing dangling behind on the map.
var/global/list/look_up_mask_clients

/mob/living/human/persistence_runtime_var(key)
	return key == "looking_up_at" || key == "look_up_label" || ..()

// The open-air cell straight above, or null with the reason in why[1].
/// Returns the turf this mob would see by looking up, or null. Fills why with the reason.
/mob/living/human/proc/look_up_target(list/why)
	var/turf/here = loc
	if (!isturf(here))
		return look_up_refuse(why, "You can't see the sky from in here.")
	// The storeys on this very tile come before the level above.
	var/mine = storey_of(src)
	if (mine < 0)
		return look_up_refuse(why, "The floor over you blocks the view.")
	for (var/obj/structure/loft/L in here)
		if (!QDELETED(L) && L.storey > mine)
			return look_up_refuse(why, "A floor above you blocks the view.")
	var/above_z = multiz_level_above(here.z)
	var/turf/above = above_z ? locate(here.x, here.y, above_z) : null
	if (!above)
		return look_up_refuse(why, "There is only sky above you.")
	if (locate(/obj/roof) in here)
		return look_up_refuse(why, "The roof over you blocks the view.")
	if (trapdoor_shut_at(above))
		return look_up_refuse(why, "A shut trapdoor above you blocks the view.")
	var/obj/structure/multiz/ladder/ww2/tunneltop/pit/P = dug_pit_above_ladder_site(here)
	if (P && P.dug_open_to_below(here))
		return above // A real dug aperture, even when the cave area is indoors.
	if (los_turf_roofed(here))
		return look_up_refuse(why, "The roof over you blocks the view.")
	if (P || !building_open_turf(above) || (locate(/obj/covers) in above))
		return look_up_refuse(why, "A floor above you blocks the view.")
	return above

/// Sets why to reason and returns null.
/mob/living/human/proc/look_up_refuse(list/why, reason)
	if (why)
		why.Cut()
		why += reason
	return null

/// Returns TRUE when this mob is able to look up.
/mob/living/human/proc/look_up_can_see()
	if (stat || paralysis || stunned || weakened || eye_blind > 0 || using_drone)
		return FALSE
	return TRUE

/// Starts looking up at the level above. Returns TRUE on success.
/mob/living/human/proc/start_looking_up()
	if (!client)
		return FALSE
	if (!look_up_can_see())
		to_chat(src, SPAN_WARNING("You can't look up right now."))
		return FALSE
	var/list/why = list()
	var/turf/above = look_up_target(why)
	if (!above)
		to_chat(src, SPAN_WARNING(why.len ? why[1] : "You can't look up here."))
		return FALSE
	if (looking)
		look_into_distance(src, FALSE)
	if (laddervision)
		update_laddervision(null)
	los_height_sight_revoke(src)
	looking_up_at = above
	refresh_look_up_masks()
	client.perspective = EYE_PERSPECTIVE
	client.eye = above
	if (!look_up_label)
		look_up_label = new
		look_up_label.owner = src
	client.screen |= look_up_label
	to_chat(src, SPAN_NOTICE("You look up. Move, or look up again, to look back down."))
	return TRUE

/// Stops looking up, silently if quiet is TRUE.
/mob/living/human/proc/stop_looking_up(quiet = FALSE)
	if (!looking_up_at)
		return
	var/owned_eye = client && client.eye == looking_up_at
	looking_up_at = null
	if (client)
		client.screen -= look_up_label
		if (owned_eye && !laddervision)
			client.perspective = MOB_PERSPECTIVE
			client.eye = src
		client.clear_look_up_masks()
	if (look_up_label)
		qdel(look_up_label)
		look_up_label = null
	if (!quiet)
		to_chat(src, SPAN_NOTICE("You look back down."))

/// Toggles looking up. Returns TRUE when it worked.
/mob/living/human/proc/toggle_look_up()
	if (looking_up_at)
		stop_looking_up()
		return TRUE
	return start_looking_up()

// A camera that takes over the eye also ends the Look Up preview.
/// Updates the upward view, stopping it if this mob can no longer see it.
/mob/living/human/proc/look_up_vision()
	if (!looking_up_at)
		return
	if (!client || client.eye != looking_up_at)
		stop_looking_up(TRUE)
		return
	if (!look_up_can_see() || look_up_target() != looking_up_at)
		stop_looking_up()
		return
	refresh_look_up_masks()

// The eye above still decides what is visible on that level. Only the lower
// projection needs a second sight check, using the body as the native origin.
/mob/living/human/proc/look_up_occluded_projections(turf/above, rx, ry)
	var/list/occluded = list()
	// A turf origin also avoids borrowing sight flags granted to another view.
	var/list/ground_view = view(max(rx, ry), loc)
	var/turf/low = locate(max(1, above.x - rx), max(1, above.y - ry), above.z)
	var/turf/high = locate(min(world.maxx, above.x + rx), min(world.maxy, above.y + ry), above.z)
	for (var/turf/sky/building/air in block(low, high))
		var/turf/ground = locate(air.x, air.y, z)
		if (!(ground in ground_view))
			occluded += air
		for (var/obj/effect/open_air_proxy/P in air) // any storey: pictures of the level above have no storey
			if (!(ground in ground_view) || !(P.shows in ground_view))
				occluded += P
	return occluded

/mob/living/human/proc/refresh_look_up_masks()
	var/client/viewer = client
	if (!viewer || !looking_up_at)
		return
	var/list/size = getviewsize(viewer.view)
	// Include the nearby roots of sprites that can extend into the viewport.
	var/rx = round(size[1] / 2) + ceil(abs(viewer.pixel_x) / world.icon_size) + 2
	var/ry = round(size[2] / 2) + ceil(abs(viewer.pixel_y) / world.icon_size) + 2
	var/list/occluded = look_up_occluded_projections(looking_up_at, rx, ry)
	for (var/atom/A in occluded)
		viewer.set_look_up_mask(A, TRUE)
	for (var/atom/A in viewer.look_up_masks?.Copy())
		if (!(A in occluded))
			viewer.set_look_up_mask(A, FALSE)

// Some world hooks invalidate before writing opacity or moving the blocker.
// Coalesce those notifications and read the completed geometry once.
/mob/living/human/proc/queue_look_up_mask_refresh()
	addtimer(CALLBACK(src, PROC_REF(refresh_active_look_up_masks)), world.tick_lag, TIMER_UNIQUE)

/mob/living/human/proc/refresh_active_look_up_masks()
	if (client && looking_up_at && client.eye == looking_up_at)
		refresh_look_up_masks()

/proc/look_up_projection_mask(atom/A)
	var/image/mask = image(null, A)
	mask.mouse_opacity = 0
	if (isturf(A))
		// Over the projected ground and proxies, under any upper floor (1.99).
		mask.icon = 'icons/turf/areas.dmi'
		mask.icon_state = "black"
		mask.plane = FLOOR_PLANE
		mask.layer = 1.98
	else
		// Blank the proxy itself so an overhanging sprite is also concealed.
		mask.override = TRUE
		mask.alpha = 0
		mask.appearance_flags = KEEP_TOGETHER
	return mask

/client/proc/clear_look_up_masks()
	for (var/atom/A in look_up_masks?.Copy())
		set_look_up_mask(A, FALSE)
	look_up_masks = null
	LAZYREMOVE(look_up_mask_clients, src)

/client/proc/set_look_up_mask(atom/A, conceal)
	var/image/mask = look_up_masks?[A]
	if (conceal && !mask)
		// A deleted proxy must not be put back under a mask (and so be kept alive).
		if (QDELETED(A))
			return
		mask = look_up_projection_mask(A)
		LAZYSET(look_up_masks, A, mask)
		images += mask
		LAZYDISTINCTADD(look_up_mask_clients, src)
	else if (!conceal && mask)
		images -= mask
		mask.loc = null
		look_up_masks -= A
		if (!length(look_up_masks))
			look_up_masks = null
			LAZYREMOVE(look_up_mask_clients, src)

/// Takes A out of every client's Look Up masks (A is going away).
/proc/look_up_masks_drop(atom/A)
	if (!look_up_mask_clients)
		return
	for (var/client/viewer in look_up_mask_clients.Copy())
		if (viewer.look_up_masks && (A in viewer.look_up_masks))
			viewer.set_look_up_mask(A, FALSE)

/// Moves a proxy's masks to the cell it is on now: a client masking the new
/// cell masks the proxy, any other client unmasks it.
/proc/look_up_masks_follow(atom/movable/P, turf/cell)
	if (!look_up_mask_clients)
		return
	for (var/client/viewer in look_up_mask_clients.Copy())
		var/list/masks = viewer.look_up_masks
		if (!masks)
			continue
		if (cell && (cell in masks))
			viewer.set_look_up_mask(P, TRUE)
		else if (P in masks)
			viewer.set_look_up_mask(P, FALSE)

/// Toggles looking up at the level above, if nothing overhead blocks the view.
/mob/living/human/verb/look_up_verb()
	set name = "Look Up"
	set category = "IC"
	set desc = "Look up at the level above, if nothing overhead blocks the view."
	toggle_look_up()

/obj/screen/look_up_label
	name = "stop looking up"
	icon = null
	screen_loc = "CENTER-5,NORTH-2"
	plane = HUD_PLANE
	layer = 1001
	mouse_opacity = 2
	maptext_width = 352
	maptext_height = 16
	should_save = FALSE
	maptext = "<span style='font-family:Verdana;font-size:8pt;text-align:center;color:#f2e6c8;-dm-text-outline:1px #1b140c'>Looking up: click here or move to stop</span>"
	var/tmp/mob/living/human/owner // holder

/obj/screen/look_up_label/Click()
	if (owner && usr == owner)
		owner.stop_looking_up()
	return TRUE

/obj/screen/look_up_label/Destroy()
	owner = null
	return ..()
