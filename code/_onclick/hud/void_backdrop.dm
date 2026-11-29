// A black sheet under everything on the map.
//
// Dream Seeker does not clear the map between frames where nothing draws:
// past the edge of the map, and on cells whose turf has no icon. The lighting
// multiply only darkens what is already there, so those pixels kept the old
// frames and smeared into streaks as the camera moved (most often near a map
// edge after a ladder or hole changed the level). This sheet is drawn first
// every frame, on the lowest plane, so anything nothing else covers is black.
// The scale reaches well past the widest view and any zoom.
/obj/screen/void_backdrop
	name = ""
	icon = 'icons/mob/screen/effects.dmi'
	icon_state = "black"
	screen_loc = "CENTER"
	plane = VOID_BACKDROP_PLANE
	layer = 0
	blend_mode = BLEND_OVERLAY
	appearance_flags = NO_CLIENT_COLOR | RESET_COLOR | RESET_ALPHA
	mouse_opacity = 0
	should_save = FALSE

/obj/screen/void_backdrop/New()
	..()
	transform = matrix(200, 0, 0, 0, 200, 0)
