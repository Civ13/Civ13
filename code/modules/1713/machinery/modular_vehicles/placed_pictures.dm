// Pictures that stand beside the tile they belong to: a wheel in its arch, the
// lights on a roof.
//
// A vehicle leans by its transform, and a player's whole view can be turned by
// client.dir (naval/sea_view.dm, free_view/). A pixel offset turns with the view
// but not with the lean, and an offset in a transform turns with the lean but
// not with the view. So the offset is drawn into the picture: each direction
// has its own, round the middle of the tile, and the client shows the direction
// that fits the view and turns it with the vehicle. Such a picture is centred
// with pixel_w and pixel_z, which stay put on the screen.

#define PLACED_SIZE 96 // a tile and one more on each side

/// Returns image I drawn off its tile, with whatever lies on it: places is where it stands on a vehicle heading NORTH, SOUTH, EAST and WEST, each list(x, y) in pixels or null where it is out of sight. facing is the vehicle's heading now, off the pixel_w and pixel_z of what it lies on.
/proc/placed_image(image/I, facing, list/places, off = 0)
	place_picture(I, facing, places)
	I.pixel_x = 0
	I.pixel_y = 0
	I.pixel_w = (world.icon_size - PLACED_SIZE) / 2 - off
	I.pixel_z = (world.icon_size - PLACED_SIZE) / 2 - off
	if (I.overlays.len)
		var/list/on = list()
		for (var/piece in I.overlays)
			var/mutable_appearance/P = new(piece)
			place_picture(P, facing, places)
			on += P
		I.overlays = on
	return I

/// Returns the way picture I, an image or an appearance, is drawn on a thing facing facing. One never given a direction is drawn the way of the thing, but its dir reads SOUTH, as if it had been given that.
/proc/picture_dir(I, facing)
	var/mutable_appearance/P = new(I)
	if (P.dir != SOUTH)
		return P.dir || facing
	var/before = P.appearance
	P.dir = SOUTH
	return P.appearance == before ? SOUTH : facing

/// Gives I, an image or an appearance, the placed picture of its own state.
/proc/place_picture(image/I, facing, list/places)
	I.icon = placed_sheet(I.icon, I.icon_state, places, dir2angle(picture_dir(I, facing)) - dir2angle(facing))
	I.icon_state = ""

/// Returns state of sheet moved off the middle of a larger picture, a direction for every heading in places. turned is how many degrees clockwise from the vehicle's heading the picture faces.
/proc/placed_sheet(sheet, state, list/places, turned = 0)
	var/static/list/made // "sheet|state|turned|places" = the picture
	LAZYINITLIST(made)
	var/list/key = list("\ref[sheet]", state, turned)
	for (var/list/at in places)
		key += at ? "[at[1]],[at[2]]" : "-"
	key = jointext(key, "|")
	if (made[key])
		return made[key]
	var/icon/out = null
	for (var/i in 1 to cardinal.len)
		var/list/at = places[i]
		var/facing = turn(cardinal[i], -turned)
		var/icon/piece = icon(sheet, state, facing)
		var/edge = (PLACED_SIZE - piece.Width()) / 2
		// Never crop to a part wholly outside the picture: BYOND 516.1693 crashes. What is out of sight is wiped instead.
		var/left = 1 - edge - (at ? at[1] : 0)
		var/bottom = 1 - edge - (at ? at[2] : 0)
		piece.Crop(left, bottom, left + PLACED_SIZE - 1, bottom + PLACED_SIZE - 1)
		if (!at)
			piece.DrawBox(null, 1, 1, PLACED_SIZE, PLACED_SIZE)
		// Begun from a picture, so that it knows its size.
		if (!out)
			out = icon(piece)
		out.Insert(piece, "", facing)
	made[key] = out
	return out

#undef PLACED_SIZE
