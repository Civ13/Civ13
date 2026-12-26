// The order of what stands on a tilted screen while the view turns.
//
// The nearer things are drawn over the farther ones, by a layer that goes by the bearing at the top of the screen
// (view_depth_layer()), so a turn changes it for everything at once. Sent as it changes, that is a new look for thousands of
// pictures several times a second. The client falls behind then, and draws old layers beside those of pictures made meanwhile:
// floors cut off table legs. So every picture has the layers of the whole leg in its own movement, step by step with its place.
//
// Between legs a picture's layer is the one at depth_bearing and depth_zero, which draw() puts at the end of the leg in hand.

/datum/free_view
	var/list/leg_nodes = null // the angles draw() laid the leg in hand out in, or null where they can't be gone on with
	var/leg_nodes_at = 0 // when that was
	var/leg_nodes_each = 0 // and the time from each to the next
	var/list/leg_left = null // what is left of them, as leg_rest() found last
	var/leg_left_first = 0 // and the time to the first step of that
	var/looked_sides = null // what leg_sides() was at that look
	var/look_bearing = 0 // the bearing at the last look
	var/order_x = 0 // the tile the order is counted from in the leg in hand
	var/order_y = 0
	var/list/order_leg = null // the angles that leg was laid out in, or null
	var/depth_sin = 0 // sin(depth_bearing) and cos(depth_bearing), cached for order_bring/order_layers/tilt_layer
	var/depth_cos = 1
	var/depth_trig_for = null // depth_bearing that depth_sin/depth_cos were computed for
	var/list/order_angles = null // the angles order_steps is for
	var/list/order_steps = null // for each of them list(sine, cosine) of its bearing less those of depth_bearing, or null when they are all the same
	var/list/order_steps_row = null // the same pre-multiplied by TILT_ROW
	var/list/order_shift = null // while draw() goes over the pictures: what to take from their layers, in rows, as list(for each tile east, for each tile north, for all, the bearing they were for)

/// Returns the rest of leg_nodes, from now on. What is made in the middle of a leg goes through the same steps as the rest: other ones would put it a little beside that, and a floor over what stands on it.
/datum/free_view/proc/leg_rest()
	var/gone = (world.time - leg_nodes_at) / leg_nodes_each
	var/k = min(round(gone), leg_nodes.len - 2)
	var/part = min(gone - k, 1)
	leg_left_first = (1 - part) * leg_nodes_each
	. = list(leg_nodes[k + 1] + (leg_nodes[k + 2] - leg_nodes[k + 1]) * part)
	for (var/n = k + 2 to leg_nodes.len)
		. += leg_nodes[n]
	leg_left = .
	tips = null

/// Returns the time from each of angles (leg_angles()) to the next: a number, or a list of them whose last goes for all that come after.
/datum/free_view/proc/leg_each(list/angles)
	if (angles == leg_left)
		return list(leg_left_first, leg_nodes_each)
	if (angles == swing_left && angles.len > 1)
		return swing_each
	return angles.len > 1 ? (turn_start + turn_time - world.time) / (angles.len - 1) : 0

/// Returns how long it is to step k, with each as leg_each() returns it.
/proc/free_view_step_at(each, k)
	if (!islist(each))
		return each * k
	. = 0
	var/list/L = each
	for (var/n = 1 to min(k, L.len))
		. += L[n]
	if (k > L.len)
		. += (k - L.len) * L[L.len]

/// Returns how long step k takes, with each as leg_each() returns it.
/proc/free_view_step_time(each, k)
	if (!islist(each))
		return each
	var/list/L = each
	return L.len ? L[min(k, L.len)] : 0

/// Returns the times between moments, which are in deciseconds from now and in any order, as leg_each() returns them.
/proc/free_view_steps(list/moments)
	. = list()
	var/list/left = moments.Copy()
	var/last = 0
	while (left.len)
		var/next = min(left)
		left -= next
		if (next > last + 0.001)
			. += next - last
			last = next

/// Puts the order at the end of the leg in hand, before everything on TILT_PLANE is run through angles.
/datum/free_view/proc/order_begin(list/angles)
	order_angles = null
	order_steps = null
	order_steps_row = null
	order_leg = null
	order_shift = null
	if (owner.view_squash == 1 || !centre)
		return
	var/was = depth_bearing
	var/was_zero = depth_zero
	var/ordered = raised_for == order_key()
	depth_bearing = orbit_heading_normal(quarter + angles[angles.len])
	depth_trig_for = depth_bearing
	depth_sin = sin(depth_bearing)
	depth_cos = cos(depth_bearing)
	depth_zero = view_depth_key(centre, depth_bearing)
	order_x = centre.x
	order_y = centre.y
	if (angles.len > 1 && !swing)
		order_leg = angles
	if (was != depth_bearing || was_zero != depth_zero)
		order_shift = list(depth_sin - sin(was), depth_cos - cos(was), depth_zero - was_zero, was)
	if (ordered)
		raised_for = order_key()

/// Returns a text for what the raised pieces are ordered by.
/datum/free_view/proc/order_key()
	return "[depth_bearing],[depth_zero]"

/// Returns order_steps for angles.
/datum/free_view/proc/order_through(list/angles)
	if (order_angles == angles)
		return order_steps
	order_angles = angles
	order_steps = null
	order_steps_row = null
	var/s = depth_sin
	var/c = depth_cos
	var/list/steps = list()
	var/list/steps_row = list()
	var/turns = FALSE
	for (var/off in angles)
		var/list/at = order_direction(off)
		var/ds = at[1] - s
		var/dc = at[2] - c
		if (abs(ds) > 0.0001 || abs(dc) > 0.0001)
			turns = TRUE
			steps += list(list(ds, dc))
			steps_row += list(list(ds * TILT_ROW, dc * TILT_ROW))
		else
			steps += list(list(0, 0))
			steps_row += list(list(0, 0))
	if (turns)
		order_steps = steps
		order_steps_row = steps_row
	return order_steps

/// Returns order_steps_row for angles (sine and cosine deltas pre-multiplied by TILT_ROW), or null when layers stay constant.
/datum/free_view/proc/order_through_row(list/angles)
	if (order_angles != angles)
		order_through(angles)
	return order_steps_row

/// Returns the sine and cosine that the order goes by when the view is off degrees off the quarter. Pictures go straight from one step of their leg to the next, and one made in the middle of it has to agree with them.
/datum/free_view/proc/order_direction(off)
	if (order_leg)
		var/parts = order_leg.len - 1
		var/whole = order_leg[parts + 1] - order_leg[1]
		var/at = whole ? (off - order_leg[1]) / whole * parts : -1
		if (at >= 0 && at < parts)
			var/k = round(at)
			var/first = quarter + order_leg[k + 1]
			var/next = quarter + order_leg[k + 2]
			var/part = at - k
			return list(sin(first) + (sin(next) - sin(first)) * part, cos(first) + (cos(next) - cos(first)) * part)
	return list(sin(quarter + off), cos(quarter + off))

/// Brings the layer of picture I up to date with the order draw() has just taken up.
/datum/free_view/proc/order_bring(image/I)
	if (!order_shift || I.plane != TILT_PLANE || !I.loc)
		return
	var/atom/A = I.loc
	I.layer -= (A.x * order_shift[1] + A.y * order_shift[2] + order_shift[3]) * TILT_ROW
	if (order_is_wide(A))
		I.layer += (order_wide_rows(A, depth_sin, depth_cos) - order_wide_rows(A, depth_sin - order_shift[1], depth_cos - order_shift[2])) * TILT_ROW
	if (order_turns_in_tile(A))
		I.layer += (order_in_tile(A, depth_bearing) - order_in_tile(A, order_shift[4])) * TILT_ROW
	I.layer += order_inside(A, order_shift[1], order_shift[2])

/// Returns how much A's picture is over that of somebody in the middle of the same tile, in layers, for standing nearer to the viewer inside it. s and c are the sine and cosine of the bearing.
/proc/order_inside(atom/A, s, c)
	if (!isliving(A) || !isturf(A.loc))
		return 0
	var/mob/living/M = A
	return -clamp((M.step_x * s + M.step_y * c) / 32, -1, 1) * TILT_PART * 0.1

/// Returns how many layers nearer than at the end of the leg in hand A, whose place inside its tile's order turns (order_turns_in_tile()), goes at step k of order_steps.
/datum/free_view/proc/order_in_tile_step(atom/A, k)
	var/list/step = order_steps[k]
	return (order_in_tile(A, arctan(depth_cos + step[2], depth_sin + step[1])) - order_in_tile(A, depth_bearing)) * TILT_ROW

/// Returns whether A covers more than the tile it is on.
/proc/order_is_wide(atom/A)
	if (!ismovable(A))
		return FALSE
	var/atom/movable/AM = A
	return AM.bound_width > 32 || AM.bound_height > 32

/// Returns how many rows nearer than its own tile the nearest tile that A covers is, where s and c are the sine and cosine of the bearing. It goes by that one, or the raised floor there would be drawn over it.
/proc/order_wide_rows(atom/A, s, c)
	if (!order_is_wide(A))
		return 0
	var/atom/movable/AM = A
	return max(0, (1 - AM.bound_width / 32) * s) + max(0, (1 - AM.bound_height / 32) * c)

/// Returns how many rows nearer than its own tile the tile is that A has just left, while it is drawn on its way from there (straight_slide), where s and c are the sine and cosine of the bearing; 0 when it comes nearer or stands. Until it arrives it goes by that tile, or the floor of it would be drawn over its legs. Who gets into a car or out of it goes by the tile their feet are over, which for one who comes nearer out of it is less than 0. later: that many deciseconds from now.
/proc/order_slide_rows(atom/A, s, c, later = 0)
	if (!isliving(A))
		return 0
	var/mob/living/M = A
	var/list/S = M.straight_slide
	if (!S || world.time + later >= S[3] + S[4])
		return 0
	var/list/sill = order_sill(M)
	if (!sill)
		return tilt_car_over(M.loc) ? 0 : max(0, -(S[1] * s + S[2] * c) / 32)
	if (world.time + later >= sill[3])
		return 0
	. = -(sill[1] * s + sill[2] * c)
	if (. < 0 && tilt_car_over(M.loc))
		return 0 // from the far side they are behind the car either way

/// Returns how long from now what order_slide_rows() says of M, who slides, holds.
/proc/order_slide_left(mob/living/M)
	var/list/S = M.straight_slide
	var/list/sill = order_sill(M)
	return max(0, (sill ? sill[3] : S[3] + S[4]) - world.time)

/// Returns list(tiles east, tiles north, moment) when M, who slides, gets into a car or out of it on the way: up to that moment, when their feet cross the edge, they go by the tile so far from their own, the last one before that edge. Else null.
/proc/order_sill(mob/living/M)
	var/list/S = M.straight_slide
	var/turf/T = M.loc
	if (!isturf(T))
		return null
	var/from_x = round((M.step_x + S[1]) / 32, 1)
	var/from_y = round((M.step_y + S[2]) / 32, 1)
	var/inside = !!tilt_car_over(T)
	for (var/n = 1 to max(abs(from_x), abs(from_y))) // more than one while they take the next step before they have arrived
		var/east = clamp(from_x, -n, n)
		var/north = clamp(from_y, -n, n)
		if (!!tilt_car_over(locate(T.x + east, T.y + north, T.z)) == inside)
			continue
		var/across = abs(S[1]) > abs(S[2])
		var/off = abs(across ? M.step_x + S[1] : M.step_y + S[2]) - (n * 32 - 16) // how far from the edge the slide begins
		return list(east, north, S[3] + S[4] * clamp(off / max(1, abs(across ? S[1] : S[2])), 0, 1))
	return null

/// Returns picture I's layer at each of angles, or null when it stays the same. each: the time between two.
/datum/free_view/proc/order_layers(image/I, list/angles, each = 0)
	var/atom/A = I.loc
	if (owner.view_squash == 1 || I.plane != TILT_PLANE || !A)
		return null
	var/list/steps = order_through(angles)
	if (!steps)
		return null
	var/list/slide = isliving(A) ? straight_slide_of(A) : null
	var/wide = order_is_wide(A)
	var/in_tile = order_turns_in_tile(A) // a leg or a seat, which comes before or goes behind what it shares its tile with
	. = list()
	for (var/k = 1 to steps.len)
		var/list/step = steps[k]
		var/layer = I.layer - ((A.x - order_x) * step[1] + (A.y - order_y) * step[2]) * TILT_ROW
		if (wide)
			layer += (order_wide_rows(A, depth_sin + step[1], depth_cos + step[2]) - order_wide_rows(A, depth_sin, depth_cos)) * TILT_ROW
		if (in_tile)
			layer += order_in_tile_step(A, k)
		if (slide) // up to the first step after it has arrived
			layer += order_slide_rows(A, depth_sin + step[1], depth_cos + step[2], free_view_step_at(each, k - 2)) * TILT_ROW
		layer += order_inside(A, step[1], step[2])
		. += layer
