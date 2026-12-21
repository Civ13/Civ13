// The cartographer's room as a real room on the gateway map (maps/special/gateway.dmm).
// Lobby players look into it through a camera (region_gateway_room.dm); nobody
// walks in it. The house follows the video set-design rules (Val, 2026-12-21):
// a stone study with one door onto a lane, windows east and west, and flame
// light only. Walls, furniture and the wild growth outside are game sprites on
// inert props, set in the map; the torches and candles are real lit lights
// that never burn down. The map is the lobby's widest view, 21x15.

/var/obj/effect/gateway_room_camera/gateway_room_camera = null
/var/list/gateway_room_spots = null // made by the first spot

// Where the lobby camera looks: the middle tile of the room.
/obj/effect/gateway_room_camera
	name = ""
	icon = 'icons/mob/screen/1713Style.dmi'
	icon_state = "blank"
	invisibility = 101
	anchored = TRUE
	mouse_opacity = 0

/obj/effect/gateway_room_camera/New()
	..()
	gateway_room_camera = src

/obj/effect/gateway_room_camera/Destroy()
	if(gateway_room_camera == src)
		gateway_room_camera = null
	return ..()

// Furniture and walls: pictures only. A lobby player's click does nothing
// (/mob/new_player/ClickOn), and nobody else is ever in the room.
/obj/structure/gateway_room_prop
	name = "bookcase"
	desc = "Shelves of charts and travellers' journals."
	icon = 'icons/obj/library.dmi'
	icon_state = "book-0"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE

/obj/structure/gateway_room_prop/New()
	..()
	// the faint shadow the picture draws under each piece of furniture
	filters += filter(type = "drop_shadow", x = 1, y = -2, size = 0, color = "#00000046")

/obj/structure/gateway_room_prop/wall
	name = "stone wall"
	desc = "A smooth stone wall."
	icon = 'icons/turf/walls.dmi'
	icon_state = "b_stone_wall"
	layer = TURF_LAYER + 0.1

/obj/structure/gateway_room_prop/wall/New()
	..()
	filters = null

/obj/structure/gateway_room_prop/wall/brick
	name = "brick wall"
	desc = "A brick wall."
	icon_state = "new_brick12"

// The volcano on the back wall, hung as an ordinary finished wall canvas
// would look. Each viewer may see their own character's portrait over it
// instead (gateway_room_show()).
/obj/structure/gateway_room_painting
	name = "painting of a volcano"
	desc = "A small framed painting of the fire mountain of Gaia."
	icon = 'icons/obj/paintings.dmi'
	icon_state = "canvas_wall"
	anchored = TRUE
	density = FALSE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	layer = TURF_LAYER + 0.4

/obj/structure/gateway_room_painting/New()
	..()
	var/obj/item/canvas/C = region_gateway_room_painting()
	if(C && C.refresh_small())
		C.update_icon()
		icon = C.icon
		icon_state = C.icon_state
		overlays = C.overlays.Copy()

// A candle that stays lit and never burns down.
/obj/item/weapon/flame/candle/eternal
	name = "candle"
	desc = "A tall candle. It never seems to burn any lower."
	anchored = TRUE
	wax = 650 // the half-burnt candle of the picture

// Kept where the picture stands it and as tall as drawn: the plain candle's
// first spawn puts it at a random spot with a random length of wax.
/obj/item/weapon/flame/candle/eternal/New()
	var/x_offset = pixel_x
	var/y_offset = pixel_y
	..()
	wax = initial(wax)
	pixel_x = x_offset
	pixel_y = y_offset
	lit = TRUE
	set_light(CANDLE_LUM)
	update_icon()

/obj/item/weapon/flame/candle/eternal/process_interval(configured_seconds = 2)
	return

/obj/item/weapon/flame/candle/eternal/attack_self(mob/user)
	return

// A spot in the room that does something: the painting, the chart table,
// the desk and the door. It only takes the mouse; what is drawn there is the
// furniture under it.
/obj/effect/gateway_room_spot
	name = "spot"
	icon = 'icons/mob/screen/1713Style.dmi'
	icon_state = "blank"
	anchored = TRUE
	layer = 20
	mouse_opacity = 2
	var/action = ""

/obj/effect/gateway_room_spot/New()
	..()
	LAZYADD(gateway_room_spots, src)

/obj/effect/gateway_room_spot/Destroy()
	LAZYREMOVE(gateway_room_spots, src)
	return ..()

/obj/effect/gateway_room_spot/Click(location, control, params)
	var/mob/new_player/lobby = usr
	if(!istype(lobby) || !lobby.client)
		return
	var/list/modifiers = params2list(params)
	if(modifiers["shift"])
		if(action == "painting" && lobby.gateway_room_portrait_data)
			to_chat(lobby, "That's a framed portrait of your last-played character.")
		else
			to_chat(lobby, "That's \the [name]. [desc]")
		if(action != "painting")
			return
	region_gateway_room_act(lobby, action)

/obj/effect/gateway_room_spot/MouseEntered()
	var/mob/new_player/lobby = usr
	if(istype(lobby))
		lobby.gateway_room_highlight(action)

/obj/effect/gateway_room_spot/MouseExited()
	var/mob/new_player/lobby = usr
	if(istype(lobby))
		lobby.gateway_room_highlight(null)

/obj/effect/gateway_room_spot/painting
	name = "painting of a volcano"
	desc = "A small framed painting of the fire mountain of Gaia."
	action = "painting"

/obj/effect/gateway_room_spot/overview
	name = "World Overview"
	desc = "The chart table: the public map, region status and player counts."
	action = "overview"

/obj/effect/gateway_room_spot/characters
	name = "Your Characters"
	desc = "The desk: your own characters and where they are."
	action = "characters"

/obj/effect/gateway_room_spot/wake
	name = "Wake up"
	desc = "The door: continue as your character."
	action = "wake"
