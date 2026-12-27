// Glasses, cups and bottles without an in-hand sprite: the drink's own picture at
// half size, in the fist. Food, books, papers, small instruments, satellites,
// survey probes and orbital shells are shown the same way. Worked out once for each look of a thing.

/// Look of a drink and hand = its in-hand picture.
var/global/list/held_drink_icons = null

/// Returns TRUE for a thing that shows its own small picture in the hand when it has no in-hand sprite.
/proc/held_shown_small(obj/item/I)
	if (istype(I, /obj/item/weapon/reagent_containers/food) || istype(I, /obj/item/satellite) || istype(I, /obj/item/space_probe) || istype(I, /obj/item/orbital_shell))
		return TRUE
	return I.use_act in list("read", "look down", "look far", "radio", "phone", "cards", "comb")

/// Returns the in-hand picture of a drink with everything in and on it, for the right or the left hand.
/proc/held_drink_icon(obj/item/I, right)
	var/key = "[right]-\ref[I.icon]-[I.icon_state]"
	for (var/image/over as anything in I.overlays)
		key += "-\ref[over.icon]-[over.icon_state]-[over.color]"
	LAZYINITLIST(held_drink_icons)
	if (held_drink_icons[key])
		return held_drink_icons[key]
	var/icon/small = icon(I.icon, I.icon_state, SOUTH, 1)
	for (var/image/over as anything in I.overlays)
		if (!over.icon)
			continue
		var/icon/on_top = icon(over.icon, over.icon_state, SOUTH, 1)
		if (istext(over.color))
			on_top.Blend(over.color, ICON_MULTIPLY)
		small.Blend(on_top, ICON_OVERLAY)
	small.Scale(16, 16)
	var/icon/held = new
	for (var/way in list(SOUTH, NORTH, EAST, WEST))
		// The fist is 12 pixels up; the right one is on the left of a body seen from the front.
		var/fist = way == EAST ? 14 : 19
		if (way == SOUTH || way == NORTH)
			fist = (way == SOUTH) == !!right ? 10 : 23
		var/icon/placed = icon(small)
		placed.Crop(9 - fist, -4, 40 - fist, 27)
		held.Insert(placed, "", way)
	held_drink_icons[key] = held
	return held
