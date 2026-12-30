var/list/flooring_cache = list()
// Lazy cache mapping flooring icon_base -> !findtext(icon_base, "grass") (global init limit).
var/global/list/flooring_non_grass_cache

/turf/floor/New()
	if (ground_placing && !persistence_saved_atom_construction && (args.len < 2 || !args[2]) && initial_flooring)
		if (light_power && light_range)
			update_light()
		if (opacity && !has_opaque_atom)
			has_opaque_atom = TRUE
		if (contents.len)
			levelupdate()
		return // Streamed ground leaves default floor vars unmodified until drawn or changed (streamed_ground.dm).
	..()
	if (ground_placing)
		return // Streamed ground leaves default floor vars unmodified until drawn or changed (streamed_ground.dm).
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

	if (type == /turf/floor/dirt || type == /turf/floor/dirt/cut_grass || type == /turf/floor/grass)
		snowfall_ground_register()

/// Sets the name, description and icon this floor's flooring gives it.
/turf/floor/proc/draw_floor_base()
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

/turf/floor/update_icon(var/update_neighbors)
	if (!flooring && initial_flooring && !flooring_stripped)
		update_lazy_floor_icon(get_flooring_data(initial_flooring))
	if (flooring)
		// Clear all overlays and rebuild from scratch
		if (overlays.len)
			overlays.Cut()

		draw_floor_base()

		// Apply edges, corners, and inner corners.
		var/has_border = FALSE
		if (flooring.flags & SMOOTH_ONLY_WITH_ITSELF) // for carpets and stuff like that
			if (isnull(set_update_icon) && (flooring.flags & TURF_HAS_EDGES))
				for (var/step_dir in cardinal)
					var/turf/floor/T = get_step(src, step_dir)
					var/decl/flooring/TF_same = istype(T) ? T.effective_flooring() : null
					if (!TF_same || TF_same.name != flooring.name)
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
							var/decl/flooring/TC = istype(T) ? T.effective_flooring() : null
							if (!TC || TC.name != flooring.name)
								overlays |= get_flooring_overlay("[flooring.icon_base]-corner-[NORTHEAST]", "[flooring.icon_base]_corners", NORTHEAST)
						if (!(has_border & WEST))
							var/turf/floor/T = get_step(src, NORTHWEST)
							var/decl/flooring/TC = istype(T) ? T.effective_flooring() : null
							if (!TC || TC.name != flooring.name)
								overlays |= get_flooring_overlay("[flooring.icon_base]-corner-[NORTHWEST]", "[flooring.icon_base]_corners", NORTHWEST)
					if (!(has_border & SOUTH))
						if (!(has_border & EAST))
							var/turf/floor/T = get_step(src, SOUTHEAST)
							var/decl/flooring/TC = istype(T) ? T.effective_flooring() : null
							if (!TC || TC.name != flooring.name)
								overlays |= get_flooring_overlay("[flooring.icon_base]-corner-[SOUTHEAST]", "[flooring.icon_base]_corners", SOUTHEAST)
						if (!(has_border & WEST))
							var/turf/floor/T = get_step(src, SOUTHWEST)
							var/decl/flooring/TC = istype(T) ? T.effective_flooring() : null
							if (!TC || TC.name != flooring.name)
								overlays |= get_flooring_overlay("[flooring.icon_base]-corner-[SOUTHWEST]", "[flooring.icon_base]_corners", SOUTHWEST)

		else if (flooring.flags & TURF_HAS_EDGES) // Natural floor edges: higher tier bleeds onto lower
			if (isnull(set_update_icon))
				var/list/unique_TFs
				var/decl/flooring/cardinal_tf_n
				var/decl/flooring/cardinal_tf_s
				var/decl/flooring/cardinal_tf_e
				var/decl/flooring/cardinal_tf_w

				for (var/step_dir in cardinal)
					var/turf/T = get_step(src, step_dir)
					var/decl/flooring/TF = null

					if (!T)
						TF = flooring
					else if (!istype(T, /turf/floor))
						TF = flooring
					else
						var/turf/floor/FT = T
						var/decl/flooring/FTF = FT.effective_flooring()
						if (!FTF)
							TF = flooring
						else if (FTF.tier == 0)
							TF = flooring
						// Special water (tier 2) vs sand (tier 3) rules
						else if (flooring.tier == 2 && FTF.tier == 3)
							TF = flooring
						else if (flooring.tier == 3 && FTF.tier == 2)
							TF = FTF
						// General tier-based bleeding (excluding water/sand special case)
						else if (FTF.tier > flooring.tier)
							TF = FTF

					if (TF)
						switch (step_dir)
							if (NORTH)
								cardinal_tf_n = TF
							if (SOUTH)
								cardinal_tf_s = TF
							if (EAST)
								cardinal_tf_e = TF
							if (WEST)
								cardinal_tf_w = TF
						if (!unique_TFs)
							unique_TFs = list(TF)
						else
							unique_TFs |= TF

				if (unique_TFs)
					for (var/decl/flooring/TF in unique_TFs)
						has_border = FALSE
						var/use_reverse = FALSE
						if (TF != flooring)
							var/base = TF.icon_base
							if (base)
								var/non_grass = flooring_non_grass_cache?[base]
								if (isnull(non_grass))
									if (!flooring_non_grass_cache)
										flooring_non_grass_cache = list()
									non_grass = !findtext(base, "grass")
									flooring_non_grass_cache[base] = non_grass
								use_reverse = non_grass
							else
								use_reverse = TRUE

						if (cardinal_tf_n == TF)
							has_border |= NORTH
							var/render_dir = SOUTH
							overlays |= get_flooring_overlay("[TF.icon_base]-edge-[render_dir]", "[TF.icon_base]_edges", render_dir, TF.icon)
						if (cardinal_tf_s == TF)
							has_border |= SOUTH
							var/render_dir = NORTH
							overlays |= get_flooring_overlay("[TF.icon_base]-edge-[render_dir]", "[TF.icon_base]_edges", render_dir, TF.icon)
						if (cardinal_tf_e == TF)
							has_border |= EAST
							var/render_dir = use_reverse ? WEST : EAST
							overlays |= get_flooring_overlay("[TF.icon_base]-edge-[render_dir]", "[TF.icon_base]_edges", render_dir, TF.icon)
						if (cardinal_tf_w == TF)
							has_border |= WEST
							var/render_dir = use_reverse ? EAST : WEST
							overlays |= get_flooring_overlay("[TF.icon_base]-edge-[render_dir]", "[TF.icon_base]_edges", render_dir, TF.icon)

						// Outer corners
						if ((has_border & NORTH) && (has_border & EAST))
							var/render_dir = use_reverse ? SOUTHWEST : SOUTHEAST
							overlays |= get_flooring_overlay("[TF.icon_base]-edge-[render_dir]", "[TF.icon_base]_edges", render_dir, TF.icon)

						if ((has_border & NORTH) && (has_border & WEST))
							var/render_dir = use_reverse ? SOUTHEAST : SOUTHWEST
							overlays |= get_flooring_overlay("[TF.icon_base]-edge-[render_dir]", "[TF.icon_base]_edges", render_dir, TF.icon)

						if ((has_border & SOUTH) && (has_border & EAST))
							var/render_dir = use_reverse ? NORTHWEST : NORTHEAST
							overlays |= get_flooring_overlay("[TF.icon_base]-edge-[render_dir]", "[TF.icon_base]_edges", render_dir, TF.icon)

						if ((has_border & SOUTH) && (has_border & WEST))
							var/render_dir = use_reverse ? NORTHEAST : NORTHWEST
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
										var/decl/flooring/FTF = FT.effective_flooring()
										if (TF == flooring)
											is_corner = (!FTF || FTF.tier == 0)
										else
											is_corner = (FTF && FTF.name == TF.name)

									if (is_corner)
										var/render_dir = use_reverse ? SOUTHWEST : SOUTHEAST
										overlays |= get_flooring_overlay("[TF.icon_base]-corner-[render_dir]", "[TF.icon_base]_corners", render_dir, TF.icon)

							if (!(has_border & NORTH))
								if (!(has_border & WEST))
									var/turf/T = get_step(src, NORTHWEST)
									var/is_corner = FALSE
									if (!T || !istype(T, /turf/floor))
										is_corner = (TF == flooring)
									else
										var/turf/floor/FT = T
										var/decl/flooring/FTF = FT.effective_flooring()
										if (TF == flooring)
											is_corner = (!FTF || FTF.tier == 0)
										else
											is_corner = (FTF && FTF.name == TF.name)

									if (is_corner)
										var/render_dir = use_reverse ? SOUTHEAST : SOUTHWEST
										overlays |= get_flooring_overlay("[TF.icon_base]-corner-[render_dir]", "[TF.icon_base]_corners", render_dir, TF.icon)

							if (!(has_border & SOUTH))
								if (!(has_border & EAST))
									var/turf/T = get_step(src, SOUTHEAST)
									var/is_corner = FALSE
									if (!T || !istype(T, /turf/floor))
										is_corner = (TF == flooring)
									else
										var/turf/floor/FT = T
										var/decl/flooring/FTF = FT.effective_flooring()
										if (TF == flooring)
											is_corner = (!FTF || FTF.tier == 0)
										else
											is_corner = (FTF && FTF.name == TF.name)

									if (is_corner)
										var/render_dir = use_reverse ? NORTHWEST : NORTHEAST
										overlays |= get_flooring_overlay("[TF.icon_base]-corner-[render_dir]", "[TF.icon_base]_corners", render_dir, TF.icon)

							if (!(has_border & SOUTH))
								if (!(has_border & WEST))
									var/turf/T = get_step(src, SOUTHWEST)
									var/is_corner = FALSE
									if (!T || !istype(T, /turf/floor))
										is_corner = (TF == flooring)
									else
										var/turf/floor/FT = T
										var/decl/flooring/FTF = FT.effective_flooring()
										if (TF == flooring)
											is_corner = (!FTF || FTF.tier == 0)
										else
											is_corner = (FTF && FTF.name == TF.name)

									if (is_corner)
										var/render_dir = use_reverse ? NORTHEAST : NORTHWEST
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
	if (weather_snow > 0 || weather_snow_overlay || snowfall_snowy_index)
		snowfall_ground_icon()
	if (terrain_shade_overlay || terrain_terrace_overlay)
		terrain_shade_icon()

/// Updates a clean streamed floor's icon without allocating a per-turf flooring/name/desc/icon var table.
/turf/floor/proc/update_lazy_floor_icon(var/decl/flooring/FL)
	if (FL)
		if (overlays.len)
			overlays.Cut()

		if (name != FL.name)
			name = FL.name
		if (desc != FL.desc)
			desc = FL.desc
		if (icon != FL.icon)
			icon = FL.icon
		var/want_state
		if (!isnull(set_update_icon) && istext(set_update_icon))
			want_state = set_update_icon
		else if (flooring_override)
			want_state = flooring_override
		else if (overrided_icon_state)
			want_state = overrided_icon_state
		else
			want_state = FL.icon_base
			if (FL.has_base_range)
				want_state = "[want_state][rand(0, FL.has_base_range)]"
				if (want_state != icon_state)
					flooring_override = want_state
		if (icon_state != want_state)
			icon_state = want_state

		var/has_border = FALSE
		if (FL.flags & SMOOTH_ONLY_WITH_ITSELF)
			if (isnull(set_update_icon) && (FL.flags & TURF_HAS_EDGES))
				for (var/step_dir in cardinal)
					var/turf/floor/T = get_step(src, step_dir)
					var/decl/flooring/TF_same = istype(T) ? T.effective_flooring() : null
					if (!TF_same || TF_same.name != FL.name)
						has_border |= step_dir
						overlays |= get_flooring_overlay("[FL.icon_base]-edge-[step_dir]", "[FL.icon_base]_edges", step_dir, FL.icon)

				if ((has_border & NORTH) && (has_border & EAST))
					overlays |= get_flooring_overlay("[FL.icon_base]-edge-[NORTHEAST]", "[FL.icon_base]_edges", NORTHEAST, FL.icon)
				if ((has_border & NORTH) && (has_border & WEST))
					overlays |= get_flooring_overlay("[FL.icon_base]-edge-[NORTHWEST]", "[FL.icon_base]_edges", NORTHWEST, FL.icon)
				if ((has_border & SOUTH) && (has_border & EAST))
					overlays |= get_flooring_overlay("[FL.icon_base]-edge-[SOUTHEAST]", "[FL.icon_base]_edges", SOUTHEAST, FL.icon)
				if ((has_border & SOUTH) && (has_border & WEST))
					overlays |= get_flooring_overlay("[FL.icon_base]-edge-[SOUTHWEST]", "[FL.icon_base]_edges", SOUTHWEST, FL.icon)

				if (FL.flags & TURF_HAS_CORNERS)
					if (!(has_border & NORTH))
						if (!(has_border & EAST))
							var/turf/floor/T = get_step(src, NORTHEAST)
							var/decl/flooring/TC = istype(T) ? T.effective_flooring() : null
							if (!TC || TC.name != FL.name)
								overlays |= get_flooring_overlay("[FL.icon_base]-corner-[NORTHEAST]", "[FL.icon_base]_corners", NORTHEAST, FL.icon)
						if (!(has_border & WEST))
							var/turf/floor/T = get_step(src, NORTHWEST)
							var/decl/flooring/TC = istype(T) ? T.effective_flooring() : null
							if (!TC || TC.name != FL.name)
								overlays |= get_flooring_overlay("[FL.icon_base]-corner-[NORTHWEST]", "[FL.icon_base]_corners", NORTHWEST, FL.icon)
					if (!(has_border & SOUTH))
						if (!(has_border & EAST))
							var/turf/floor/T = get_step(src, SOUTHEAST)
							var/decl/flooring/TC = istype(T) ? T.effective_flooring() : null
							if (!TC || TC.name != FL.name)
								overlays |= get_flooring_overlay("[FL.icon_base]-corner-[SOUTHEAST]", "[FL.icon_base]_corners", SOUTHEAST, FL.icon)
						if (!(has_border & WEST))
							var/turf/floor/T = get_step(src, SOUTHWEST)
							var/decl/flooring/TC = istype(T) ? T.effective_flooring() : null
							if (!TC || TC.name != FL.name)
								overlays |= get_flooring_overlay("[FL.icon_base]-corner-[SOUTHWEST]", "[FL.icon_base]_corners", SOUTHWEST, FL.icon)

		else if (FL.flags & TURF_HAS_EDGES)
			if (isnull(set_update_icon))
				var/list/lazy_TFs
				var/decl/flooring/cardinal_tf_n
				var/decl/flooring/cardinal_tf_s
				var/decl/flooring/cardinal_tf_e
				var/decl/flooring/cardinal_tf_w

				for (var/step_dir in cardinal)
					var/turf/T = get_step(src, step_dir)
					var/decl/flooring/TF = null

					if (!T)
						TF = FL
					else if (!istype(T, /turf/floor))
						TF = FL
					else
						var/turf/floor/FT = T
						var/decl/flooring/FTF = FT.effective_flooring()
						if (!FTF)
							TF = FL
						else if (FTF.tier == 0)
							TF = FL
						else if (FL.tier == 2 && FTF.tier == 3)
							TF = FL
						else if (FL.tier == 3 && FTF.tier == 2)
							TF = FTF
						else if (FTF.tier > FL.tier)
							TF = FTF

					if (TF)
						switch (step_dir)
							if (NORTH)
								cardinal_tf_n = TF
							if (SOUTH)
								cardinal_tf_s = TF
							if (EAST)
								cardinal_tf_e = TF
							if (WEST)
								cardinal_tf_w = TF
						if (!lazy_TFs)
							lazy_TFs = list(TF)
						else
							lazy_TFs |= TF

				if (lazy_TFs)
					for (var/decl/flooring/TF in lazy_TFs)
						has_border = FALSE
						var/use_reverse = FALSE
						if (TF != FL)
							var/base = TF.icon_base
							if (base)
								var/non_grass = flooring_non_grass_cache?[base]
								if (isnull(non_grass))
									if (!flooring_non_grass_cache)
										flooring_non_grass_cache = list()
									non_grass = !findtext(base, "grass")
									flooring_non_grass_cache[base] = non_grass
								use_reverse = non_grass
							else
								use_reverse = TRUE

						if (cardinal_tf_n == TF)
							has_border |= NORTH
							overlays |= get_flooring_overlay("[TF.icon_base]-edge-[SOUTH]", "[TF.icon_base]_edges", SOUTH, TF.icon, TF.liquid)
						if (cardinal_tf_s == TF)
							has_border |= SOUTH
							overlays |= get_flooring_overlay("[TF.icon_base]-edge-[NORTH]", "[TF.icon_base]_edges", NORTH, TF.icon, TF.liquid)
						if (cardinal_tf_e == TF)
							has_border |= EAST
							var/rdir = use_reverse ? WEST : EAST
							overlays |= get_flooring_overlay("[TF.icon_base]-edge-[rdir]", "[TF.icon_base]_edges", rdir, TF.icon, TF.liquid)
						if (cardinal_tf_w == TF)
							has_border |= WEST
							var/rdir = use_reverse ? EAST : WEST
							overlays |= get_flooring_overlay("[TF.icon_base]-edge-[rdir]", "[TF.icon_base]_edges", rdir, TF.icon, TF.liquid)

						if ((has_border & NORTH) && (has_border & EAST))
							var/rdir = use_reverse ? SOUTHWEST : SOUTHEAST
							overlays |= get_flooring_overlay("[TF.icon_base]-edge-[rdir]", "[TF.icon_base]_edges", rdir, TF.icon, TF.liquid)
						if ((has_border & NORTH) && (has_border & WEST))
							var/rdir = use_reverse ? SOUTHEAST : SOUTHWEST
							overlays |= get_flooring_overlay("[TF.icon_base]-edge-[rdir]", "[TF.icon_base]_edges", rdir, TF.icon, TF.liquid)
						if ((has_border & SOUTH) && (has_border & EAST))
							var/rdir = use_reverse ? NORTHWEST : NORTHEAST
							overlays |= get_flooring_overlay("[TF.icon_base]-edge-[rdir]", "[TF.icon_base]_edges", rdir, TF.icon, TF.liquid)
						if ((has_border & SOUTH) && (has_border & WEST))
							var/rdir = use_reverse ? NORTHEAST : NORTHWEST
							overlays |= get_flooring_overlay("[TF.icon_base]-edge-[rdir]", "[TF.icon_base]_edges", rdir, TF.icon, TF.liquid)

						if (TF.flags & TURF_HAS_CORNERS)
							if (!(has_border & NORTH))
								if (!(has_border & EAST))
									var/turf/T = get_step(src, NORTHEAST)
									var/is_corner = FALSE
									if (!T || !istype(T, /turf/floor))
										is_corner = (TF == FL)
									else
										var/turf/floor/FT = T
										var/decl/flooring/FTF = FT.effective_flooring()
										is_corner = (TF == FL) ? (!FTF || FTF.tier == 0) : (FTF && FTF.name == TF.name)
									if (is_corner)
										var/rdir = use_reverse ? SOUTHWEST : SOUTHEAST
										overlays |= get_flooring_overlay("[TF.icon_base]-corner-[rdir]", "[TF.icon_base]_corners", rdir, TF.icon, TF.liquid)
								if (!(has_border & WEST))
									var/turf/T = get_step(src, NORTHWEST)
									var/is_corner = FALSE
									if (!T || !istype(T, /turf/floor))
										is_corner = (TF == FL)
									else
										var/turf/floor/FT = T
										var/decl/flooring/FTF = FT.effective_flooring()
										is_corner = (TF == FL) ? (!FTF || FTF.tier == 0) : (FTF && FTF.name == TF.name)
									if (is_corner)
										var/rdir = use_reverse ? SOUTHEAST : SOUTHWEST
										overlays |= get_flooring_overlay("[TF.icon_base]-corner-[rdir]", "[TF.icon_base]_corners", rdir, TF.icon, TF.liquid)
							if (!(has_border & SOUTH))
								if (!(has_border & EAST))
									var/turf/T = get_step(src, SOUTHEAST)
									var/is_corner = FALSE
									if (!T || !istype(T, /turf/floor))
										is_corner = (TF == FL)
									else
										var/turf/floor/FT = T
										var/decl/flooring/FTF = FT.effective_flooring()
										is_corner = (TF == FL) ? (!FTF || FTF.tier == 0) : (FTF && FTF.name == TF.name)
									if (is_corner)
										var/rdir = use_reverse ? NORTHWEST : NORTHEAST
										overlays |= get_flooring_overlay("[TF.icon_base]-corner-[rdir]", "[TF.icon_base]_corners", rdir, TF.icon, TF.liquid)
								if (!(has_border & WEST))
									var/turf/T = get_step(src, SOUTHWEST)
									var/is_corner = FALSE
									if (!T || !istype(T, /turf/floor))
										is_corner = (TF == FL)
									else
										var/turf/floor/FT = T
										var/decl/flooring/FTF = FT.effective_flooring()
										is_corner = (TF == FL) ? (!FTF || FTF.tier == 0) : (FTF && FTF.name == TF.name)
									if (is_corner)
										var/rdir = use_reverse ? NORTHEAST : NORTHWEST
										overlays |= get_flooring_overlay("[TF.icon_base]-corner-[rdir]", "[TF.icon_base]_corners", rdir, TF.icon, TF.liquid)

	if (FL && (FL.flags & TURF_HAS_EDGES) && !(FL.flags & SMOOTH_ONLY_WITH_ITSELF) && isnull(set_update_icon))
		water_diagonal_joins()

	if (FL)
		if (!isnull(broken) && (FL.flags & TURF_CAN_BREAK))
			overlays |= get_flooring_overlay("[FL.icon_base]-broken-[broken]", "broken[broken]", FALSE, FL.icon)
		if (!isnull(burnt) && (FL.flags & TURF_CAN_BURN))
			overlays |= get_flooring_overlay("[FL.icon_base]-burned-[burnt]", "burned[burnt]", FALSE, FL.icon)

/// Returns the cached flooring overlay image for cache_key, creating it if needed. On open water a bank covers what the water mirrors, and the edge of other water (wet) lies under that.
/turf/floor/proc/get_flooring_overlay(var/cache_key, var/icon_base, var/icon_dir = FALSE, var/edge_icon, wet = FALSE)
	var/mirrors = wet && layer < TURF_LAYER
	if (mirrors)
		cache_key = "[cache_key]-water"
	var/cached_overlay = flooring_cache[cache_key]
	if (cached_overlay)
		return cached_overlay
	var/icon/use_icon = edge_icon ? edge_icon : flooring.icon
	var/image/I = image(icon = use_icon, icon_state = icon_base, dir = icon_dir)
	I.layer = mirrors ? layer : max(layer, TURF_LAYER)
	flooring_cache[cache_key] = I
	return flooring_cache[cache_key]

/// TRUE when T is a floor of open water.
/proc/water_join_liquid(var/turf/T)
	if (!istype(T, /turf/floor))
		return FALSE
	var/turf/floor/F = T
	var/decl/flooring/FL = F.effective_flooring()
	return FL && FL.liquid

/// TRUE when floor T is ground whose edge bleeds onto the water flooring W (same rule as the natural edges above).
/proc/water_join_bank(var/turf/T, var/decl/flooring/W)
	if (!istype(T, /turf/floor))
		return FALSE
	var/turf/floor/F = T
	var/decl/flooring/FL = F.effective_flooring()
	if (!FL || FL.liquid || !(FL.flags & TURF_HAS_EDGES))
		return FALSE
	if (W.tier == 2 && FL.tier == 3) // water bleeds onto sand, not the other way
		return FALSE
	return FL.tier > W.tier

/// Water meeting water only across a corner draws a channel through the pinch:
/// each water tile clears the ground edges in that corner ("join") and each bank
/// tile beside the pinch gets the matching water tip ("nub"), so the four masks
/// in icons/turf/water_diagonal_join.dmi form one continuous diagonal river.
/turf/floor/proc/water_diagonal_joins()
	var/decl/flooring/FL = effective_flooring()
	if (!FL)
		return
	var/static/list/corner_dirs = list(NORTHEAST, NORTHWEST, SOUTHEAST, SOUTHWEST)
	if (FL.liquid)
		for (var/d in corner_dirs)
			if (!water_join_liquid(get_step(src, d)))
				continue
			if (!water_join_bank(get_step(src, d & (NORTH|SOUTH)), FL) || !water_join_bank(get_step(src, d & (EAST|WEST)), FL))
				continue
			var/mask
			switch (d)
				if (NORTHEAST)
					mask = "join_ne"
				if (NORTHWEST)
					mask = "join_nw"
				if (SOUTHEAST)
					mask = "join_se"
				if (SOUTHWEST)
					mask = "join_sw"
			var/join = water_join_overlay(src, mask)
			if (join)
				overlays += join
		return
	// Every pinch has water straight north or south of the bank.
	if (!water_join_liquid(get_step(src, NORTH)) && !water_join_liquid(get_step(src, SOUTH)))
		return
	for (var/d in corner_dirs)
		var/turf/floor/V = get_step(src, d & (NORTH|SOUTH))
		var/turf/floor/H = get_step(src, d & (EAST|WEST))
		if (!water_join_liquid(V) || !water_join_liquid(H) || water_join_liquid(get_step(src, d)))
			continue
		var/decl/flooring/VF = V.effective_flooring()
		var/decl/flooring/HF = H.effective_flooring()
		if (!water_join_bank(src, VF) || !water_join_bank(src, HF))
			continue
		// Two different waters: the shallower one (higher tier) paints the tip.
		var/turf/floor/W = HF.tier > VF.tier ? H : V
		var/mask
		switch (d)
			if (NORTHEAST)
				mask = "nub_ne"
			if (NORTHWEST)
				mask = "nub_nw"
			if (SOUTHEAST)
				mask = "nub_se"
			if (SOUTHWEST)
				mask = "nub_sw"
		var/nub = water_join_overlay(W, mask)
		if (nub)
			overlays += nub

/// How many joins were drawn since the start: refresh_deferred_floor_icons() tells by it that a floor has one.
var/global/water_joins_drawn = 0

/// The water tile's own (animated) state cut to one corner mask; cached per state and mask.
/turf/floor/proc/water_join_overlay(var/turf/floor/W, var/mask)
	water_joins_drawn++
	var/water_icon = W.icon
	var/water_state = W.icon_state
	var/cache_key
	var/image/I
	if (water_icon)
		cache_key = "water-join-[water_icon]-[water_state]-[mask]"
		I = flooring_cache[cache_key]
		if (I)
			return I
	if (!water_icon || !(water_state in icon_states(water_icon)))
		var/decl/flooring/WF = W.effective_flooring()
		water_icon = WF.icon
		water_state = WF.icon_base
		cache_key = "water-join-[water_icon]-[water_state]-[mask]"
		I = flooring_cache[cache_key]
		if (I)
			return I
	var/icon/cut = icon(water_icon, water_state)
	cut.Blend(icon('icons/turf/water_diagonal_join.dmi', mask), ICON_MULTIPLY)
	I = image(icon = cut)
	I.layer = max(layer, TURF_LAYER)
	flooring_cache[cache_key] = I
	return I
