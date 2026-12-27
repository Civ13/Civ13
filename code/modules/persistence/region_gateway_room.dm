// The cartographer's room: the gateway's lobby scene. Lobby players look
// through a camera into a real room on the gateway map, laid out under the
// set-design rules (region_gateway_room_set.dm). Four things in it can be
// clicked: the wall painting opens a closer view, the chart table opens the public World
// Overview, the desk opens the private Characters screen, and the door
// continues to the player's land. The room panel offers the last three as
// ordinary buttons. Nothing here claims, wakes or moves a character by
// itself; the door uses the gateway's ordinary forward (region_gateway.dm),
// and the rest only show windows.

#define GATEWAY_ROOM_CLICK_DELAY 5

/mob/new_player/var/tmp/list/gateway_room_glow = null // the outline images round what the mouse is over
/mob/new_player/var/tmp/image/gateway_room_portrait = null // their own picture over the painting
/mob/new_player/var/tmp/list/gateway_room_portrait_data = null
/mob/new_player/var/tmp/gateway_room_watching = FALSE // their camera is on the room

// Receives checked character-summary data, top row first. Use the exact same
// picture frame as the volcano and preserve the portrait's saved palette.
/proc/region_gateway_room_portrait_icon(list/art)
	var/width = art[1]
	var/height = art[2]
	var/plain = painting_unpack(art[4], width * height)
	if(!plain || !painting_max_index(plain))
		return null
	var/list/palette = splittext(art[3], ",")
	var/icon/P = icon('icons/obj/paintings.dmi', "frame_wall")
	P.Blend("#00000000", ICON_MULTIPLY)
	for(var/y = height, y >= 1, y--)
		var/i = (height - y) * width
		var/x = 1
		while(x <= width)
			var/digit = copytext(plain, i + x, i + x + 1)
			var/last = x
			while(last < width && copytext(plain, i + last + 1, i + last + 2) == digit)
				last++
			P.DrawBox(palette[hex2num(digit) + 1], x, y, last, y)
			x = last + 1
	P.Blend(icon('icons/obj/paintings.dmi', "frame_wall"), ICON_OVERLAY)
	return P

/proc/region_gateway_room_here()
	return region_gateway_here() && !!region_gateway_roster_address()

// Points this player's camera at the room (region_gateway_room_set.dm) in
// place of the lobby picture. Called by show_lobby_image(), which runs again
// whenever the view changes. The room is shared; the portrait on the wall and
// the outline under the mouse are images only this player sees.
/mob/new_player/proc/gateway_room_show()
	gateway_room_clear()
	if(!client || !region_gateway_room_here() || region_gateway_overview_session(client))
		return
	var/turf/middle = gateway_room_camera ? get_turf(gateway_room_camera) : null
	if(!middle)
		return // no room on this map: the lobby picture stays, and the panel still works
	client.screen -= lobby_image
	client.screen -= lobby_image_wide
	client.eye = middle
	client.perspective = EYE_PERSPECTIVE
	gateway_room_watching = TRUE
	var/list/summary = region_gateway_active_summary(client)
	var/list/art = summary?["portrait"]
	var/icon/portrait_icon = islist(art) ? region_gateway_room_portrait_icon(art) : null
	var/obj/structure/gateway_room_painting/painting = storey_locate(/obj/structure/gateway_room_painting, locate(middle.x, middle.y + 6, middle.z), src)
	if(portrait_icon && painting)
		gateway_room_portrait_data = art
		gateway_room_portrait = image(portrait_icon, painting)
		gateway_room_portrait.override = TRUE
		client.images += gateway_room_portrait

/mob/new_player/proc/gateway_room_clear()
	var/client/C = client || my_client
	if(C)
		if(gateway_room_glow)
			C.images -= gateway_room_glow
		if(gateway_room_portrait)
			C.images -= gateway_room_portrait
		if(gateway_room_watching && C.mob == src)
			C.eye = src
			C.perspective = MOB_PERSPECTIVE
	gateway_room_watching = FALSE
	gateway_room_portrait = null
	gateway_room_portrait_data = null
	gateway_room_glow = null

// A soft warm outline round the chart table, desk, door or painting: a copy
// of each piece under that action's spots, drawn just beneath it with an
// outline filter, so only the outline shows. Only this player sees it.
/mob/new_player/proc/gateway_room_highlight(action)
	if(!client || !gateway_room_watching)
		return
	if(gateway_room_glow)
		client.images -= gateway_room_glow
		gateway_room_glow = null
	if(!action)
		return
	var/list/glow = list()
	for(var/obj/effect/gateway_room_spot/S in gateway_room_spots)
		if(S.action != action || !isturf(S.loc))
			continue
		for(var/obj/O in S.loc)
			if(O == S || O.invisibility || !O.icon || istype(O, /obj/map_metadata))
				continue
			var/image/I = image(loc = O)
			I.appearance = gateway_room_portrait && O == gateway_room_portrait.loc ? gateway_room_portrait.appearance : O.appearance
			I.override = FALSE
			I.layer = O.layer - 0.001
			I.plane = O.plane
			I.mouse_opacity = 0
			I.appearance_flags |= KEEP_TOGETHER
			I.filters = filter(type = "outline", size = 1, color = "#ffde96")
			glow += I
	gateway_room_glow = glow
	client.images += glow

// The room panel: the same three choices as ordinary buttons.
/proc/region_gateway_room_show(mob/new_player/lobby)
	var/client/C = lobby?.client
	if(!C || C.mob != lobby || !region_gateway_room_here() || region_gateway_overview_session(C))
		return FALSE
	var/characters = ""
	var/note = ""
	if(IsGuestKey(C.key) || !accolade_client_ckey(C))
		note = "Guests have no characters. Sign in to BYOND to keep one."
	else
		characters = "byond://?gateway_room=characters"
	var/overview = region_gateway_overview_allowed(C) ? "byond://?gateway_room=overview" : ""
	show_browse(C, region_gateway_room_page(overview, characters, note, "byond://?gateway_room=wake", "", shard_group.companions), "window=gateway_room;size=420x560")
	return TRUE

// An ordinary login (Val, 2026-11-28): a player whose character is in the
// world and did not go to sleep in their bed is sent straight back to it. A
// player who logged out properly at a bed, or who has no character in the
// world yet, stops in the room. Returns FALSE when there is no room here.
/proc/region_gateway_room_login(mob/new_player/lobby)
	set waitfor = FALSE
	var/client/C = lobby?.client
	if(!C || C.mob != lobby || !region_gateway_room_here() || region_gateway_overview_session(C))
		return FALSE
	if(C.gateway_companion_mode && islist(shard_group.companions) && shard_group.companions[C.gateway_companion_mode])
		var/target_mode = C.gateway_companion_mode
		C.gateway_companion_mode = null
		region_gateway_send_companion(lobby, target_mode)
		return TRUE
	. = TRUE // what the caller gets while the lookup waits
	var/stop = region_gateway_room_wanted(C)
	if(!lobby || !C || lobby.client != C || C.mob != lobby || lobby.gateway_forwarding)
		return
	if(stop)
		region_gateway_room_show(lobby)
	else
		region_gateway_forward(lobby)

// Whether this client stops in the room. Sleeps for the read-only directory
// lookup; any answer other than "no character yet" goes on to the land, where
// the usual forward handles waits and laid-up lands.
/proc/region_gateway_room_wanted(client/C)
	if(!C || IsGuestKey(C.key))
		return TRUE
	// Explicit return from a land: stay until the player chooses where to go.
	// Only a UI hint; the door still checks the usual route.
	if(C.gateway_stop_in_room)
		return TRUE
	var/account = accolade_client_ckey(C)
	if(!account)
		return TRUE
	return region_gateway_room_stop(account, region_gateway_active_slot(C, character_slot_state(account)))

// The same answer for an account and its active slot.
/proc/region_gateway_room_stop(account, slot)
	if(character_rest_resting(account, slot))
		return TRUE
	if(!transfer_bridge || !transfer_bridge.enabled())
		return FALSE
	var/list/reply = transfer_bridge.request("/lobby/home", list("ckey" = owner_key_for(account, slot)))
	var/list/status = reply?["ok"] && islist(reply["result"]) ? reply["result"] : null
	return status?["state"] == "NO_HOME"

// One choice from the room, by click or panel button.
/proc/region_gateway_room_act(mob/new_player/lobby, action)
	var/client/C = lobby?.client
	if(!C || C.mob != lobby || !region_gateway_room_here() || region_gateway_overview_session(C))
		return FALSE
	if(C.next_gateway_tab > world.time)
		return FALSE
	C.next_gateway_tab = world.time + GATEWAY_ROOM_CLICK_DELAY
	switch(action)
		if("painting")
			return region_gateway_room_show_painting(lobby)
		if("overview")
			return region_gateway_show_overview(lobby)
		if("characters")
			if(IsGuestKey(C.key) || !accolade_client_ckey(C))
				to_chat(C, SPAN_NOTICE("Guests have no characters. Sign in to BYOND to keep one."))
				return FALSE
			// The same private screen the bed picker opens; it is shown only to
			// the signed-in account and still cannot claim or switch a body here.
			C.gateway_character_lobby = TRUE
			return region_gateway_show_roster(lobby)
		if("wake")
			if(lobby.gateway_forwarding)
				return FALSE
			show_browse(C, null, "window=gateway_room")
			// With the Characters screen open, the door continues as the
			// current character, exactly like its Continue button.
			if(region_gateway_roster_enabled(C) && !lobby.gateway_character_choice)
				return region_gateway_choose_character(lobby, region_gateway_active_slot(C, character_slot_state(accolade_client_ckey(C))))
			region_gateway_forward(lobby)
			return TRUE
	return FALSE

// The room's painting is an ordinary finished wall canvas, made on first
// look and never placed in the world, so it opens in the usual painting view.
/proc/region_gateway_room_painting()
	var/static/obj/item/canvas/painting = null
	if(!painting || QDELETED(painting))
		var/list/data = region_gateway_room_painting_data()
		painting = new
		painting.canvas_w = data[1]
		painting.canvas_h = data[2]
		painting.palette = data[3]
		painting.paint_data = data[4]
		painting.title = "The Fire Mountain"
		painting.author_name = "the cartographer"
		painting.finished = TRUE // after New(), so it stays out of the region's painting registry
	return painting

/proc/region_gateway_room_show_painting(mob/new_player/lobby)
	var/client/C = lobby?.client
	if(!C || C.mob != lobby || !region_gateway_room_here() || region_gateway_overview_session(C))
		return FALSE
	var/list/art = lobby.gateway_room_portrait_data
	if(islist(art))
		var/html = "<html><head><title>Character Portrait</title>[region_gateway_style()]<style>canvas{image-rendering:pixelated;max-width:100%;height:auto}</style></head><body><div class='gw'><h1>Character Portrait</h1><canvas id='portrait' aria-label='Your last-played character'></canvas></div><script>[painting_draw_script()]drawArt(document.getElementById('portrait'),[art[1]],[art[2]],'[art[3]]'.split(','),unpackArt('[art[4]]',[art[1] * art[2]]),10);</script></body></html>"
		show_browse(C, html, "window=painting_view;size=380x410")
		return TRUE
	painting_show_full(lobby, region_gateway_room_painting())
	return TRUE

#undef GATEWAY_ROOM_CLICK_DELAY
