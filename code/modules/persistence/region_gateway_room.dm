// The cartographer's room: the gateway's lobby scene. The lobby picture is the
// room (icons/lobby/gateway_room.dmi, drawn by Fable from existing sprites).
// Four things in it can be clicked: the wall painting opens a closer view, the chart table opens the public World
// Overview, the desk opens the private Characters screen, and the door
// continues to the player's land. The room panel offers the last three as
// ordinary buttons. Nothing here claims, wakes or moves a character by
// itself; the door uses the gateway's ordinary forward (region_gateway.dm),
// and the rest only show windows.

#define GATEWAY_ROOM_CLICK_DELAY 5

/mob/new_player/var/tmp/list/gateway_room_spots = null // their clickable room objects
/mob/new_player/var/tmp/obj/screen/gateway_room_glow/gateway_room_glow = null
/mob/new_player/var/tmp/obj/screen/gateway_room_portrait/gateway_room_portrait = null
/mob/new_player/var/tmp/list/gateway_room_portrait_data = null

// A clickable part of the room. Its tiles are drawn by the lobby picture
// underneath; the object itself only takes the mouse.
/obj/screen/gateway_room_spot
	icon = 'icons/mob/screen/1713Style.dmi'
	icon_state = "blank"
	plane = HUD_PLANE
	layer = 22 // above the lobby picture
	mouse_opacity = 2
	var/action = ""
	var/mob/new_player/lobby = null

/obj/screen/gateway_room_spot/New(mob/new_player/owner, spot_action, spot_name, spot_desc, spot_loc)
	lobby = owner
	action = spot_action
	name = spot_name
	desc = spot_desc
	screen_loc = spot_loc
	// /obj/screen/New takes (name, screen_loc, parentmob): never pass this
	// proc's own arguments up, or the base reads the spot name as a mob.
	..(spot_name, spot_loc)

/obj/screen/gateway_room_spot/Destroy()
	lobby = null
	return ..()

/obj/screen/gateway_room_spot/Click()
	if(!lobby || usr != lobby || !lobby.client)
		return
	region_gateway_room_act(lobby, action)

// Examining the painting opens it, like a painting on a wall.
/obj/screen/gateway_room_spot/examine(mob/user, distance = -1, infix = "", suffix = "")
	..()
	if(action == "painting" && lobby && user == lobby)
		region_gateway_room_show_painting(lobby)

/obj/screen/gateway_room_spot/MouseEntered()
	if(lobby && usr == lobby)
		lobby.gateway_room_highlight(action)

/obj/screen/gateway_room_spot/MouseExited()
	if(lobby && usr == lobby)
		lobby.gateway_room_highlight(null)

// The soft outline drawn round whatever the mouse is over.
/obj/screen/gateway_room_glow
	name = ""
	plane = HUD_PLANE
	layer = 21.5
	mouse_opacity = 0

// Private art over the baked volcano tile; the click target and glow are
// separate objects. Never change the shared lobby image.
/obj/screen/gateway_room_portrait
	name = ""
	plane = HUD_PLANE
	layer = 21.25
	mouse_opacity = 0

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

// Places the room's clickable objects over the lobby picture this player sees.
// Called by show_lobby_image(), which runs again whenever the view changes.
/mob/new_player/proc/gateway_room_show()
	gateway_room_clear()
	if(!client || !region_gateway_room_here() || region_gateway_overview_session(client))
		return
	// The wide picture is the same room with three more tiles each side.
	var/wide = (client.screen.Find(lobby_image_wide)) ? TRUE : FALSE
	var/left = wide ? -10 : -7
	var/frame_loc = region_gateway_room_rect(left, wide, 7, 13, 7, 13)
	var/list/summary = region_gateway_active_summary(client)
	var/list/art = summary?["portrait"]
	var/icon/portrait_icon = islist(art) ? region_gateway_room_portrait_icon(art) : null
	if(portrait_icon)
		gateway_room_portrait_data = art
		gateway_room_portrait = new
		gateway_room_portrait.icon = portrait_icon
		gateway_room_portrait.screen_loc = frame_loc
		client.screen += gateway_room_portrait
	gateway_room_spots = list(
		new /obj/screen/gateway_room_spot(src, "painting", portrait_icon ? "character portrait" : "painting of a volcano", portrait_icon ? "A framed portrait of your last-played character." : "A small framed painting of the fire mountain of Gaia.", frame_loc),
		new /obj/screen/gateway_room_spot(src, "overview", "World Overview", "The chart table: the public map, region status and player counts.", region_gateway_room_rect(left, wide, 7, 9, 12, 11)),
		new /obj/screen/gateway_room_spot(src, "characters", "Your Characters", "The desk: your own characters and where they are.", region_gateway_room_rect(left, wide, 1, 6, 3, 8)),
		new /obj/screen/gateway_room_spot(src, "wake", "Wake up", "The door: continue as your character.", region_gateway_room_rect(left, wide, 6, 0, 8, 1)))
	client.screen += gateway_room_spots
	gateway_room_glow = new
	gateway_room_glow.icon = wide ? 'icons/lobby/gateway_room_wide.dmi' : 'icons/lobby/gateway_room.dmi'
	gateway_room_glow.screen_loc = "CENTER[left],CENTER-7"

// A screen_loc covering tiles x1..x2, y1..y2 of the 15x15 room, counted from
// its bottom-left tile; left is the picture's left edge from the view centre.
/proc/region_gateway_room_rect(left, wide, x1, y1, x2, y2)
	var/shift = wide ? 3 : 0
	return "[region_gateway_room_axis(left + x1 + shift)],[region_gateway_room_axis(y1 - 7)] to [region_gateway_room_axis(left + x2 + shift)],[region_gateway_room_axis(y2 - 7)]"

/proc/region_gateway_room_axis(offset)
	return offset < 0 ? "CENTER[offset]" : "CENTER+[offset]"

/mob/new_player/proc/gateway_room_clear()
	var/client/C = client || my_client
	if(C)
		if(gateway_room_spots)
			C.screen -= gateway_room_spots
		if(gateway_room_glow)
			C.screen -= gateway_room_glow
		if(gateway_room_portrait)
			C.screen -= gateway_room_portrait
	if(gateway_room_portrait)
		qdel(gateway_room_portrait)
	gateway_room_portrait = null
	gateway_room_portrait_data = null
	QDEL_NULL_LIST(gateway_room_spots)
	if(gateway_room_glow)
		qdel(gateway_room_glow)
	gateway_room_glow = null

/mob/new_player/proc/gateway_room_highlight(action)
	if(!client || !gateway_room_glow)
		return
	if(!action)
		client.screen -= gateway_room_glow
		return
	var/list/states = list("painting" = "hover_painting", "overview" = "hover_atlas", "characters" = "hover_desk", "wake" = "hover_door")
	gateway_room_glow.icon_state = states[action]
	client.screen |= gateway_room_glow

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
	show_browse(C, region_gateway_room_page(overview, characters, note, "byond://?gateway_room=wake", ""), "window=gateway_room;size=420x560")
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
