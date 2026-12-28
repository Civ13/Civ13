/// Refreshes this wall's name, description and explosion resistance from its material.
/turf/wall/proc/update_material()

	var/material/M = effective_material()
	if (!M)
		return

	if (explosion_resistance != M.explosion_resistance)
		explosion_resistance = M.explosion_resistance

	var/want_name = "[M.display_name] wall"
	if (name != want_name)
		name = want_name
	var/want_desc = "It seems to be a [M.display_name] wall."
	if (desc != want_desc)
		desc = want_desc

	set_wall_state("[M.icon_base]0")

	if (M.opacity > 0.5 && !opacity)
		set_light(1)
	else if (M.opacity < 0.5 && opacity)
		set_light(0)

	update_icon()
	check_relatives(1,1)

/// Sets the wall icon state to new_state, or reuses the last state when none is given.
/turf/wall/proc/set_wall_state(var/new_state)

	var/material/M = effective_material()
	if (!M)
		return

	if (!new_state)
		new_state = last_state || icon_state
	if (!new_state)
		return

	// Untinted walls on wall_masks.dmi draw directly via icon_state with zero overlays allocation.
	if (!M.icon_colour && icon == 'icons/turf/wall_masks.dmi')
		if (overlays.len)
			overlays.Cut()
		if (damage_overlay != FALSE)
			damage_overlay = FALSE
		if (icon_state != new_state)
			icon_state = new_state
		return

	last_state = new_state
	if (icon_state && icon_state != "blank")
		icon_state = "blank"
	overlays.Cut()
	damage_overlay = FALSE

	var/ckey = "[new_state]-[M.icon_colour]"
	var/image/I = wall_cache[ckey]
	if (!I)
		I = image(icon='icons/turf/wall_masks.dmi',icon_state="[new_state]")
		if (M.icon_colour)
			I.color = M.icon_colour
		wall_cache[ckey] = I
	overlays |= I

/// Changes the wall's material to newmaterial and updates its properties.
/turf/wall/proc/set_material(var/material/newmaterial)
	material = newmaterial
	if (!newmaterial)
		initial_material = null
	update_material()

/turf/wall/update_icon()
	var/material/M = effective_material()
	if (!M)
		return

	if (!damage_overlays.len || !damage_overlays[1]) //list hasn't been populated
		generate_overlays()

	if (density)
		check_relatives(1,1)
	else
		set_wall_state("[M.icon_base]fwall_open")

	if (damage == FALSE)
		if (damage_overlay != FALSE)
			overlays -= damage_overlays[damage_overlay]
			damage_overlay = FALSE
	else if (density)
		var/integrity = M.integrity
		var/overlay = round(damage / integrity * damage_overlays.len) + 1
		if (overlay > damage_overlays.len)
			overlay = damage_overlays.len

		if (damage_overlay && overlay == damage_overlay) //No need to update.
			return

		if (damage_overlay)
			overlays -= damage_overlays[damage_overlay]
		if (damage_overlays.Find(overlay)) // runtime prevention
			overlays += damage_overlays[overlay]
		damage_overlay = overlay
	return

/// Builds the list of damage overlay images with increasing alpha.
/turf/wall/proc/generate_overlays()
	var/alpha_inc = 256 / max(damage_overlays.len, 1)

	for (var/i = 1; i <= damage_overlays.len; i++)
		var/image/img = image(icon = 'icons/turf/walls.dmi', icon_state = "overlay_damage")
		img.blend_mode = BLEND_MULTIPLY
		img.alpha = (i * alpha_inc) - 1
		damage_overlays[i] = img

///Smoothwall code. update_self for relativewall(), not for relativewall_neighbors()
/turf/wall/check_relatives(var/update_self = FALSE, var/update_others = FALSE)
	if (wall_joins_deferred)
		LAZYSET(wall_joins_waiting, src, TRUE)
		return
	var/material/M = effective_material()
	if (!M)
		return
	var/junction
	if (update_self)
		junction = FALSE
	for (var/checkdir in cardinal)
		var/turf/wall/T = get_step(src, checkdir)
		if (!istype(T) || !T.effective_material())
			continue
		if (!can_join_with(T))
			continue
		if (update_self)
			junction |= get_dir(src,T)
		if (update_others)
			T.check_relatives(1,0)
	if (!isnull(junction))
		set_wall_state("[M.icon_base][junction]")
		if (istype(src, /turf/wall/sub_bulkhead))
			var/turf/wall/sub_bulkhead/SB = src
			if (SB.draw_color_lines)
				var/image/line_ov = image(icon = 'icons/turf/wall_masks.dmi', icon_state = "wall_line_ov[junction]")
				line_ov.color = SB.color_lines_color
				overlays += line_ov
	return
/turf/wall/can_join_with(var/atom/W)
	if (istype(W,src))
		return TRUE
	return FALSE
