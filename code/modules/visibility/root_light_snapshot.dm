// A copied committed light-mask matrix, not a tree color or visibility decision.
/proc/root_light_mask_snapshot(turf/root, allow_pending = FALSE)
	if(!root || lighting_startup_in_progress || !created_lighting_corners_and_overlays)
		return null
	var/atom/movable/lighting_overlay/owner = root.lighting_overlay
	if(!owner || owner.loc != root || (owner.needs_update && !allow_pending))
		return null
	if(!owner.color_committed || !islist(owner.color))
		return null
	var/list/current = owner.color
	if(current.len != 20)
		return null
	var/list/result = list()
	for(var/i in 1 to 20)
		var/coefficient = current[i]
		if(!isnum(coefficient))
			return null
		result += coefficient
	return result

// Sample the actual four-channel mask texture after applying its matrix. That
// matrix must never be assigned directly to the unrelated RGB tree texture.
// A supplied sample is the validated matrix from this synchronous read.
/proc/root_light_rgb(turf/root, mob/viewer, allow_pending = FALSE, list/sample = null)
	if(!CIV13_ROOT_TREE_PRESENTATION || !root || !viewer)
		return null
	if(viewer.see_invisible >= INVISIBILITY_LEVEL_TWO)
		return "#ffffff"
	if(!root.lighting_overlay && root.needs_fullbright_coverage())
		return "#ffffff"
	if(root.plain_daylight())
		var/list/day = root.plain_daylight_colour()
		return rgb(255 * day[1], 255 * day[2], 255 * day[3])
	if(isnull(sample))
		sample = root_light_mask_snapshot(root, allow_pending)
	if(!sample)
		return null
	var/atom/movable/lighting_overlay/L = root.lighting_overlay
	if(!L)
		return null
	var/icon/mask = icon(L.icon, L.icon_state, L.dir, 1)
	if(mask.Width() != 32 || mask.Height() != 32)
		return null
	mask.MapColors(arglist(sample))
	var/rgb = mask.GetPixel(16, 16)
	// With daylight on the client the mask's alpha is a daylight weight, not a colour.
	if(istext(rgb) && length(rgb) == 9)
		rgb = copytext(rgb, 1, 8)
	return istext(rgb) && length(rgb) == 7 ? rgb : null
