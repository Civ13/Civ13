// Global slide-ordering wrappers for Civ13 probes (core/core/modules/free_view/order.dm
// owns /datum/free_view/proc/order_slide_rows, order_slide_left, order_sill, and order_layers).

/// Returns how many rows nearer than its own tile the tile is that A has just left while sliding (straight_slide).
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
		return 0

/// Returns how long from now what order_slide_rows() says of M, who slides, holds.
/proc/order_slide_left(mob/living/M)
	var/list/S = M.straight_slide
	if (!S)
		return 0
	var/list/sill = order_sill(M)
	return max(0, (sill ? sill[3] : S[3] + S[4]) - world.time)

/// Returns list(tiles east, tiles north, moment) when M crosses a car sill while sliding, else null.
/proc/order_sill(mob/living/M)
	var/list/S = M.straight_slide
	var/turf/T = M.loc
	if (!S || !isturf(T))
		return null
	var/from_x = round((M.step_x + S[1]) / 32, 1)
	var/from_y = round((M.step_y + S[2]) / 32, 1)
	var/inside = !!tilt_car_over(T)
	for (var/n = 1 to max(abs(from_x), abs(from_y)))
		var/east = clamp(from_x, -n, n)
		var/north = clamp(from_y, -n, n)
		if (!!tilt_car_over(locate(T.x + east, T.y + north, T.z)) == inside)
			continue
		var/across = abs(S[1]) > abs(S[2])
		var/off = abs(across ? M.step_x + S[1] : M.step_y + S[2]) - (n * 32 - 16)
		return list(east, north, S[3] + S[4] * clamp(off / max(1, abs(across ? S[1] : S[2])), 0, 1))
	return null
