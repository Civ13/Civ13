var/list/flooring_cache = list()

/turf/floor/New()
	..()
	if (flooring)
		// Set initial icon and strings.
		name = flooring.name
		desc = flooring.desc
		icon = flooring.icon
		if (!isnull(set_update_icon) && istext(set_update_icon))
			icon_state = set_update_icon
		else if (flooring_override)
			icon_state = flooring_override
		else
			if (overrided_icon_state)
				icon_state = overrided_icon_state
				flooring_override = icon_state
			else
				icon_state = flooring.icon_base
				if (flooring.has_base_range)
					icon_state = "[icon_state][rand(0,flooring.has_base_range)]"
					flooring_override = icon_state

	snowfall_ground_register()

/turf/floor/update_icon(var/update_neighbors)
	if (flooring)
		// Clear all overlays and rebuild from scratch
		overlays.Cut()

		// Set initial icon and strings.
		name = flooring.name
		desc = flooring.desc
		icon = flooring.icon
		if (!isnull(set_update_icon) && istext(set_update_icon))
			icon_state = set_update_icon
		else if (flooring_override)
			icon_state = flooring_override
		else
			if (overrided_icon_state)
				icon_state = overrided_icon_state
				flooring_override = icon_state
			else
				icon_state = flooring.icon_base
				if (flooring.has_base_range)
					icon_state = "[icon_state][rand(0,flooring.has_base_range)]"
					flooring_override = icon_state

		// Apply edges, corners, and inner corners.
		var/has_border = FALSE
		if (flooring.flags & SMOOTH_ONLY_WITH_ITSELF) // for carpets and stuff like that
			if (isnull(set_update_icon) && (flooring.flags & TURF_HAS_EDGES))
				for (var/step_dir in cardinal)
					var/turf/floor/T = get_step(src, step_dir)
					if (!istype(T) || !T.flooring || T.flooring.name != flooring.name)
						has_border |= step_dir
						overlays |= get_flooring_overlay("[flooring.icon_base]-edge-[step_dir]", "[flooring.icon_base]_edges", step_dir)

				if ((has_border & NORTH) && (has_border & EAST))
					overlays |= get_flooring_overlay("[flooring.icon_base]-edge-[NORTHEAST]", "[flooring.icon_base]_edges", NORTHEAST)
				if ((has_border & NORTH) && (has_border & WEST))
					overlays |= get_flooring_overlay("[flooring.icon_base]-edge-[NORTHWEST]", "[flooring.icon_base]_edges", NORTHWEST)
				if ((has_border & SOUTH) && (has_border & EAST))
					overlays |= get_flooring_overlay("[flooring.icon_base]-edge-[SOUTHEAST]", "[flooring.icon_base]_edges", SOUTHEAST)
				if ((has_border & SOUTH) && (has_border & WEST))
					overlays |= get_flooring_overlay("[flooring.icon_base]-edge-[SOUTHWEST]", "[flooring.icon_base]_edges", SOUTHWEST)
				if (has_border && flooring.icon == 'icons/turf/flooring/carpet.dmi')
					carpet_turf_fringe(has_border)

				if (flooring.flags & TURF_HAS_CORNERS)
					if (!(has_border & NORTH))
						if (!(has_border & EAST))
							var/turf/floor/T = get_step(src, NORTHEAST)
							if (!istype(T) || !T.flooring || T.flooring.name != flooring.name)
								overlays |= get_flooring_overlay("[flooring.icon_base]-corner-[NORTHEAST]", "[flooring.icon_base]_corners", NORTHEAST)
						if (!(has_border & WEST))
							var/turf/floor/T = get_step(src, NORTHWEST)
							if (!istype(T) || !T.flooring || T.flooring.name != flooring.name)
								overlays |= get_flooring_overlay("[flooring.icon_base]-corner-[NORTHWEST]", "[flooring.icon_base]_corners", NORTHWEST)
					if (!(has_border & SOUTH))
						if (!(has_border & EAST))
							var/turf/floor/T = get_step(src, SOUTHEAST)
							if (!istype(T) || !T.flooring || T.flooring.name != flooring.name)
								overlays |= get_flooring_overlay("[flooring.icon_base]-corner-[SOUTHEAST]", "[flooring.icon_base]_corners", SOUTHEAST)
						if (!(has_border & WEST))
							var/turf/floor/T = get_step(src, SOUTHWEST)
							if (!istype(T) || !T.flooring || T.flooring.name != flooring.name)
								overlays |= get_flooring_overlay("[flooring.icon_base]-corner-[SOUTHWEST]", "[flooring.icon_base]_corners", SOUTHWEST)

		else if (flooring.flags & TURF_HAS_EDGES) // Natural floor edges: higher tier bleeds onto lower
			if (isnull(set_update_icon))
				var/list/unique_TFs = list()
				var/list/cardinal_TFs = list() // maps step_dir string to TF

				for (var/step_dir in cardinal)
					var/turf/T = get_step(src, step_dir)
					var/decl/flooring/TF = null

					if (!T)
						TF = flooring
					else if (!istype(T, /turf/floor))
						TF = flooring
					else
						var/turf/floor/FT = T
						if (!FT.flooring)
							TF = flooring
						else if (FT.flooring.tier == 0)
							TF = flooring
						// Special water (tier 2) vs sand (tier 3) rules
						else if (flooring.tier == 2 && FT.flooring.tier == 3)
							TF = flooring
						else if (flooring.tier == 3 && FT.flooring.tier == 2)
							TF = FT.flooring
						// General tier-based bleeding (excluding water/sand special case)
						else if (FT.flooring.tier > flooring.tier)
							TF = FT.flooring

					if (TF)
						cardinal_TFs["[step_dir]"] = TF
						unique_TFs |= TF

				for (var/decl/flooring/TF in unique_TFs)
					has_border = FALSE
					var/use_reverse = (TF != flooring && !findtext(TF.icon_base, "grass"))
					var/static/list/ns_flip = list(
						"[NORTH]" = SOUTH,
						"[SOUTH]" = NORTH,
						"[EAST]" = EAST,
						"[WEST]" = WEST,
						"[NORTHEAST]" = SOUTHEAST,
						"[SOUTHEAST]" = NORTHEAST,
						"[NORTHWEST]" = SOUTHWEST,
						"[SOUTHWEST]" = NORTHWEST
					)
					for (var/step_dir in cardinal)
						if (cardinal_TFs["[step_dir]"] == TF)
							has_border |= step_dir

							var/render_dir = use_reverse ? reverse_dir[step_dir] : ns_flip["[step_dir]"]
							overlays |= get_flooring_overlay("[TF.icon_base]-edge-[render_dir]", "[TF.icon_base]_edges", render_dir, TF.icon)

					// Outer corners
					if ((has_border & NORTH) && (has_border & EAST))
						var/render_dir = use_reverse ? reverse_dir[NORTHEAST] : ns_flip["[NORTHEAST]"]
						overlays |= get_flooring_overlay("[TF.icon_base]-edge-[render_dir]", "[TF.icon_base]_edges", render_dir, TF.icon)

					if ((has_border & NORTH) && (has_border & WEST))
						var/render_dir = use_reverse ? reverse_dir[NORTHWEST] : ns_flip["[NORTHWEST]"]
						overlays |= get_flooring_overlay("[TF.icon_base]-edge-[render_dir]", "[TF.icon_base]_edges", render_dir, TF.icon)

					if ((has_border & SOUTH) && (has_border & EAST))
						var/render_dir = use_reverse ? reverse_dir[SOUTHEAST] : ns_flip["[SOUTHEAST]"]
						overlays |= get_flooring_overlay("[TF.icon_base]-edge-[render_dir]", "[TF.icon_base]_edges", render_dir, TF.icon)

					if ((has_border & SOUTH) && (has_border & WEST))
						var/render_dir = use_reverse ? reverse_dir[SOUTHWEST] : ns_flip["[SOUTHWEST]"]
						overlays |= get_flooring_overlay("[TF.icon_base]-edge-[render_dir]", "[TF.icon_base]_edges", render_dir, TF.icon)

					// Inner corners
					if (TF.flags & TURF_HAS_CORNERS)
						if (!(has_border & NORTH))
							if (!(has_border & EAST))
								var/turf/T = get_step(src, NORTHEAST)
								var/is_corner = FALSE
								if (!T || !istype(T, /turf/floor))
									is_corner = (TF == flooring)
								else
									var/turf/floor/FT = T
									if (TF == flooring)
										is_corner = (!FT.flooring || FT.flooring.tier == 0)
									else
										is_corner = (FT.flooring && FT.flooring.name == TF.name)
								
								if (is_corner)
									var/render_dir = use_reverse ? reverse_dir[NORTHEAST] : ns_flip["[NORTHEAST]"]
									overlays |= get_flooring_overlay("[TF.icon_base]-corner-[render_dir]", "[TF.icon_base]_corners", render_dir, TF.icon)

						if (!(has_border & NORTH))
							if (!(has_border & WEST))
								var/turf/T = get_step(src, NORTHWEST)
								var/is_corner = FALSE
								if (!T || !istype(T, /turf/floor))
									is_corner = (TF == flooring)
								else
									var/turf/floor/FT = T
									if (TF == flooring)
										is_corner = (!FT.flooring || FT.flooring.tier == 0)
									else
										is_corner = (FT.flooring && FT.flooring.name == TF.name)
								
								if (is_corner)
									var/render_dir = use_reverse ? reverse_dir[NORTHWEST] : ns_flip["[NORTHWEST]"]
									overlays |= get_flooring_overlay("[TF.icon_base]-corner-[render_dir]", "[TF.icon_base]_corners", render_dir, TF.icon)

						if (!(has_border & SOUTH))
							if (!(has_border & EAST))
								var/turf/T = get_step(src, SOUTHEAST)
								var/is_corner = FALSE
								if (!T || !istype(T, /turf/floor))
									is_corner = (TF == flooring)
								else
									var/turf/floor/FT = T
									if (TF == flooring)
										is_corner = (!FT.flooring || FT.flooring.tier == 0)
									else
										is_corner = (FT.flooring && FT.flooring.name == TF.name)
								
								if (is_corner)
									var/render_dir = use_reverse ? reverse_dir[SOUTHEAST] : ns_flip["[SOUTHEAST]"]
									overlays |= get_flooring_overlay("[TF.icon_base]-corner-[render_dir]", "[TF.icon_base]_corners", render_dir, TF.icon)

						if (!(has_border & SOUTH))
							if (!(has_border & WEST))
								var/turf/T = get_step(src, SOUTHWEST)
								var/is_corner = FALSE
								if (!T || !istype(T, /turf/floor))
									is_corner = (TF == flooring)
								else
									var/turf/floor/FT = T
									if (TF == flooring)
										is_corner = (!FT.flooring || FT.flooring.tier == 0)
									else
										is_corner = (FT.flooring && FT.flooring.name == TF.name)
								
								if (is_corner)
									var/render_dir = use_reverse ? reverse_dir[SOUTHWEST] : ns_flip["[SOUTHWEST]"]
									overlays |= get_flooring_overlay("[TF.icon_base]-corner-[render_dir]", "[TF.icon_base]_corners", render_dir, TF.icon)

		else // Non-SMOOTH_ONLY, non-natural edges (broken_floor only, legacy)
			if (isnull(set_update_icon) && (flooring.flags & TURF_HAS_EDGES))
				for (var/step_dir in cardinal)
					var/turf/T = get_step(src, step_dir)
					if (istype(T, /turf/floor/broken_floor))
						has_border |= step_dir
						overlays |= get_flooring_overlay("[flooring.icon_base]-edge-[step_dir]", "[flooring.icon_base]_edges", step_dir)

				if ((has_border & NORTH) && (has_border & EAST))
					overlays |= get_flooring_overlay("[flooring.icon_base]-edge-[NORTHEAST]", "[flooring.icon_base]_edges", NORTHEAST)
				if ((has_border & NORTH) && (has_border & WEST))
					overlays |= get_flooring_overlay("[flooring.icon_base]-edge-[NORTHWEST]", "[flooring.icon_base]_edges", NORTHWEST)
				if ((has_border & SOUTH) && (has_border & EAST))
					overlays |= get_flooring_overlay("[flooring.icon_base]-edge-[SOUTHEAST]", "[flooring.icon_base]_edges", SOUTHEAST)
				if ((has_border & SOUTH) && (has_border & WEST))
					overlays |= get_flooring_overlay("[flooring.icon_base]-edge-[SOUTHWEST]", "[flooring.icon_base]_edges", SOUTHWEST)

				if (flooring.flags & TURF_HAS_CORNERS)
					if (!(has_border & NORTH))
						if (!(has_border & EAST))
							var/turf/floor/T = get_step(src, NORTHEAST)
							if (istype(T, /turf/floor/broken_floor))
								overlays |= get_flooring_overlay("[flooring.icon_base]-corner-[NORTHEAST]", "[flooring.icon_base]_corners", NORTHEAST)
						if (!(has_border & WEST))
							var/turf/floor/T = get_step(src, NORTHWEST)
							if (istype(T, /turf/floor/broken_floor))
								overlays |= get_flooring_overlay("[flooring.icon_base]-corner-[NORTHWEST]", "[flooring.icon_base]_corners", NORTHWEST)
					if (!(has_border & SOUTH))
						if (!(has_border & EAST))
							var/turf/floor/T = get_step(src, SOUTHEAST)
							if (istype(T, /turf/floor/broken_floor))
								overlays |= get_flooring_overlay("[flooring.icon_base]-corner-[SOUTHEAST]", "[flooring.icon_base]_corners", SOUTHEAST)
						if (!(has_border & WEST))
							var/turf/floor/T = get_step(src, SOUTHWEST)
							if (istype(T, /turf/floor/broken_floor))
								overlays |= get_flooring_overlay("[flooring.icon_base]-corner-[SOUTHWEST]", "[flooring.icon_base]_corners", SOUTHWEST)

	if (decals && decals.len)
		overlays |= decals

	if (flooring && (flooring.flags & TURF_HAS_EDGES) && !(flooring.flags & SMOOTH_ONLY_WITH_ITSELF) && isnull(set_update_icon))
		water_diagonal_joins()

	if (flooring)
		if (!isnull(broken) && (flooring.flags & TURF_CAN_BREAK))
			overlays |= get_flooring_overlay("[flooring.icon_base]-broken-[broken]", "broken[broken]")
		if (!isnull(burnt) && (flooring.flags & TURF_CAN_BURN))
			overlays |= get_flooring_overlay("[flooring.icon_base]-burned-[burnt]", "burned[burnt]")

	if (update_neighbors)
		for (var/turf/floor/F in range(src, TRUE))
			if (F == src)
				continue
			F.update_icon()
	if (radiation > 15  && !findtext(name,"irradiated"))
		if (istype(src, /turf/floor/grass))
			var/turf/floor/grass/G = src
			if(radiation >= 15)
				if (G.icon_state != G.deadicon_state)
					name = "irradiated " + name
					if(G.deadicon_state != "none")
						G.icon = G.deadicon
						G.icon_state = G.deadicon_state
			else
				name = replacetext(name, "irradiated ", "")
		else if (istype(src, /turf/floor/winter/grass))
			var/turf/floor/winter/grass/G = src
			if(radiation >= 15)
				if (G.icon_state != G.deadicon_state)
					name = "irradiated " + name
					if(G.deadicon_state != "none")
						G.icon = G.deadicon
						G.icon_state = G.deadicon_state
			else
				name = replacetext(name, "irradiated ", "")
		else if (istype(src, /turf/floor/beach/water))
			if(radiation >= 20 && !findtext(name, "irradiated"))
				if (!overlays.len)
					overlays += icon(icon,"seashallow_swamp_overlay")
					name = "irradiated " + name
				else
					overlays.Cut()
					overlays += icon(icon,"seashallow_swamp_overlay")
			else
				name = replacetext(name, "irradiated ", "")
	snowfall_ground_icon()
	terrain_shade_icon()

/// Returns the cached flooring overlay image for cache_key, creating it if needed.
/turf/floor/proc/get_flooring_overlay(var/cache_key, var/icon_base, var/icon_dir = FALSE, var/edge_icon)
	var/cached_overlay = flooring_cache[cache_key]
	if (cached_overlay)
		return cached_overlay
	var/icon/use_icon = edge_icon ? edge_icon : flooring.icon
	var/image/I = image(icon = use_icon, icon_state = icon_base, dir = icon_dir)
	I.layer = layer
	flooring_cache[cache_key] = I
	return flooring_cache[cache_key]

/// TRUE when T is a floor of open water.
/proc/water_join_liquid(var/turf/T)
	if (!istype(T, /turf/floor))
		return FALSE
	var/turf/floor/F = T
	return F.flooring && F.flooring.liquid

/// TRUE when floor T is ground whose edge bleeds onto the water flooring W (same rule as the natural edges above).
/proc/water_join_bank(var/turf/T, var/decl/flooring/W)
	if (!istype(T, /turf/floor))
		return FALSE
	var/turf/floor/F = T
	if (!F.flooring || F.flooring.liquid || !(F.flooring.flags & TURF_HAS_EDGES))
		return FALSE
	if (W.tier == 2 && F.flooring.tier == 3) // water bleeds onto sand, not the other way
		return FALSE
	return F.flooring.tier > W.tier

/// Water meeting water only across a corner draws a channel through the pinch:
/// each water tile clears the ground edges in that corner ("join") and each bank
/// tile beside the pinch gets the matching water tip ("nub"), so the four masks
/// in icons/turf/water_diagonal_join.dmi form one continuous diagonal river.
/turf/floor/proc/water_diagonal_joins()
	var/static/list/corner_names = list("[NORTHEAST]" = "ne", "[NORTHWEST]" = "nw", "[SOUTHEAST]" = "se", "[SOUTHWEST]" = "sw")
	if (flooring.liquid)
		for (var/d in list(NORTHEAST, NORTHWEST, SOUTHEAST, SOUTHWEST))
			if (!water_join_liquid(get_step(src, d)))
				continue
			if (!water_join_bank(get_step(src, d & (NORTH|SOUTH)), flooring) || !water_join_bank(get_step(src, d & (EAST|WEST)), flooring))
				continue
			var/join = water_join_overlay(src, "join_[corner_names["[d]"]]")
			if (join)
				overlays += join
		return
	for (var/d in list(NORTHEAST, NORTHWEST, SOUTHEAST, SOUTHWEST))
		var/turf/floor/V = get_step(src, d & (NORTH|SOUTH))
		var/turf/floor/H = get_step(src, d & (EAST|WEST))
		if (!water_join_liquid(V) || !water_join_liquid(H) || water_join_liquid(get_step(src, d)))
			continue
		if (!water_join_bank(src, V.flooring) || !water_join_bank(src, H.flooring))
			continue
		// Two different waters: the shallower one (higher tier) paints the tip.
		var/turf/floor/W = H.flooring.tier > V.flooring.tier ? H : V
		var/nub = water_join_overlay(W, "nub_[corner_names["[d]"]]")
		if (nub)
			overlays += nub

/// The water tile's own (animated) state cut to one corner mask; cached per state and mask.
/turf/floor/proc/water_join_overlay(var/turf/floor/W, var/mask)
	var/water_icon = W.icon
	var/water_state = W.icon_state
	if (!water_icon || !(water_state in icon_states(water_icon)))
		water_icon = W.flooring.icon
		water_state = W.flooring.icon_base
	var/cache_key = "water-join-[water_icon]-[water_state]-[mask]"
	var/image/I = flooring_cache[cache_key]
	if (!I)
		var/icon/cut = icon(water_icon, water_state)
		cut.Blend(icon('icons/turf/water_diagonal_join.dmi', mask), ICON_MULTIPLY)
		I = image(icon = cut)
		I.layer = layer
		flooring_cache[cache_key] = I
	return I
