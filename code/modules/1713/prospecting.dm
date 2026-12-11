// Prospecting for land oil (Val, 2026-12-06; plan PR 2). Finds the hidden
// fields of land_oil_fields.dm two ways, both in the field with no bench:
//
// - Seeps: examining natural ground over a good or rich field sometimes shows
//   oily stains. Which tiles show them is fixed per field, so a seep marks real
//   oil and repeats for everyone.
// - The prospector's kit (Steam Power): about 20 seconds of augering reports the
//   field under the user's tile and the way to the best field within three
//   cells (24 tiles).
//
// Off the continents springs never run dry, so there is nothing to find.
// Nothing here sleeps except the do_after.

#define PROSPECT_TIME 200
#define PROSPECT_RANGE 3

// TRUE when turf T shows an oil seep: about one tile in four over a rich field
// and one in ten over a good one, on natural ground.
/// Returns TRUE when turf T shows an oil seep.
/proc/land_oil_seep_at(turf/T)
	if (!T || !land_oil_enabled() || land_oil_ground_class(T) <= 0)
		return FALSE
	var/richness = land_oil_richness_at(T)
	if (richness < 2)
		return FALSE
	var/h = offshore_field_hash(land_oil_seed(), T.x, T.y, 99) // offshore_rig.dm
	return !(h % (richness == 3 ? 4 : 10))

/// Returns whether the observer stands on the natural surface within reach of T.
/proc/land_oil_surface_reachable(turf/T, mob/user, distance = 1)
	var/turf/here = get_turf(user)
	return T && here && here.z == T.z && T.z == underground_surface_z() && !storey_of(user) && within_reach(T, user, distance)

// Called from the floor examine (ecology/pollution.dm).
/// Tells user about an oil seep on turf T.
/proc/land_oil_seep_examine(turf/T, mob/user)
	if (land_oil_surface_reachable(T, user, 2) && land_oil_seep_at(T))
		to_chat(user, SPAN_NOTICE("Dark, oily stains seep up through the ground here. There is oil below."))
		if (ishuman(user))
			var/mob/living/human/finder = user
			finder.note_field_find("Oily stains seep up through the ground: there is oil below.", T) // context_travel.dm

/obj/item/weapon/prospector_kit
	name = "prospector's kit"
	desc = "A hand auger, sample jars and a field notebook. Use it on open ground to sample the oil beneath you and find which way better oil lies."
	icon = 'icons/obj/prospector_kit.dmi'
	icon_state = "prospector_kit"
	w_class = ITEM_SIZE_SMALL
	var/tmp/prospecting = FALSE

/obj/item/weapon/prospector_kit/attack_self(mob/H)
	prospect(get_turf(H), H)

/obj/item/weapon/prospector_kit/resolve_attack_turf(atom/A, mob/H, icon_x, icon_y)
	var/turf/T = A
	if (!istype(T) || !H.Adjacent(T))
		return ..()
	prospect(T, H)
	return TRUE

/// Samples the ground at T for user H and reports the field and the way to better oil. Returns TRUE on success.
/obj/item/weapon/prospector_kit/proc/prospect(turf/T, mob/H)
	if (!T || !H || loc != H || prospecting)
		return FALSE
	if (!land_oil_enabled())
		to_chat(H, SPAN_NOTICE("The springs of this land never run dry. There is nothing to prospect for."))
		return FALSE
	if (!land_oil_surface_reachable(T, H) || land_oil_ground_class(T) <= 0 || T.density)
		to_chat(H, SPAN_WARNING("You need open natural ground to drive the auger into."))
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] starts driving an auger into the ground and bottling samples."), SPAN_NOTICE("You start augering and taking samples."))
	prospecting = TRUE
	var/done = do_after(H, PROSPECT_TIME, T)
	prospecting = FALSE
	if (!done || loc != H || !land_oil_surface_reachable(T, H) || land_oil_ground_class(T) <= 0 || T.density)
		return FALSE
	var/report = prospect_report(T)
	to_chat(H, SPAN_NOTICE(report))
	if (ishuman(H))
		var/mob/living/human/finder = H
		finder.note_field_find(report, T) // context_travel.dm
	return TRUE

/// Returns the survey report for the ground at T.
/proc/prospect_report(turf/T)
	var/cx = land_oil_cell(T.x)
	var/cy = land_oil_cell(T.y)
	var/richness = land_oil_cell_richness(cx, cy)
	var/text = "[T.x], [T.y]: "
	if (richness)
		text += "the samples show a [land_oil_richness_word(richness)] oil field, about [round(land_oil_remaining_at(T))] units."
	else
		text += "the samples show no oil worth drilling."
	var/best = richness
	var/bx = cx
	var/by = cy
	var/best_dist = 0
	for (var/dx = -PROSPECT_RANGE, dx <= PROSPECT_RANGE, dx++)
		for (var/dy = -PROSPECT_RANGE, dy <= PROSPECT_RANGE, dy++)
			if (!dx && !dy)
				continue
			var/r = land_oil_cell_richness(cx + dx, cy + dy)
			var/dist = max(abs(dx), abs(dy))
			if (r > best || (r == best && r > richness && dist < best_dist))
				best = r
				bx = cx + dx
				by = cy + dy
				best_dist = dist
	if (best > richness)
		var/direction = (bx > cx ? EAST : (bx < cx ? WEST : 0)) | (by > cy ? NORTH : (by < cy ? SOUTH : 0))
		text += " The rock layers suggest [land_oil_richness_word(best) == "rich" ? "rich" : "better"] oil [best_dist <= 1 ? "close by" : "some way off"] to the [direction ? dir2text(direction) : "north"]."
	else
		text += " Nothing better lies within about [PROSPECT_RANGE * 8] tiles."
	// The auger also finds the water table (groundwater_basins.dm).
	text += " Water lies about [round(well_water_table(T), 0.5)] spit\s down. [groundwater_text(T)]"
	// Salt crusts in the samples: brine or rock salt may lie below (salt_ground.dm).
	if (salt_ground_at(T))
		text += " Salt crusts show in the samples: the ground here lies over a salt bed."
	// The bottom of the auger brings up the first bed of rock (storey_rock_strata.dm).
	var/list/bed = rock_strata_kind(T, ROCK_STOREY_TOP)
	if (bed)
		text += " The deepest samples are [bed[1]]: the rock under the cellars begins with it."
	return text

// Seismic survey set (Electricity; plan PR 5): geophones and a recorder map
// every field within three cells of the user in one go, with where each lies.
/obj/item/weapon/seismic_survey_set
	name = "seismic survey set"
	desc = "Geophones, cable and a recording drum. Set it up on open ground to map the oil fields for about 24 tiles around."
	icon = 'icons/obj/seismic_survey_set.dmi'
	icon_state = "seismic_survey_set"
	w_class = ITEM_SIZE_NORMAL
	var/tmp/surveying = FALSE

/obj/item/weapon/seismic_survey_set/attack_self(mob/H)
	var/turf/T = get_turf(H)
	if (!T || !H || loc != H || surveying)
		return
	if (!land_oil_enabled())
		to_chat(H, SPAN_NOTICE("The springs of this land never run dry. There is nothing to survey for."))
		return
	if (!land_oil_surface_reachable(T, H, 0) || land_oil_ground_class(T) <= 0 || T.density)
		to_chat(H, SPAN_WARNING("You need open natural ground to plant the geophones."))
		return
	H.visible_message(SPAN_NOTICE("[H] plants geophones and starts a seismic survey."), SPAN_NOTICE("You plant the geophones and start recording."))
	surveying = TRUE
	var/done = do_after(H, PROSPECT_TIME * 1.5, T)
	surveying = FALSE
	if (!done || loc != H || !land_oil_surface_reachable(T, H, 0) || land_oil_ground_class(T) <= 0 || T.density)
		return
	var/report = seismic_survey_report(T)
	to_chat(H, SPAN_NOTICE(report))
	if (ishuman(H))
		var/mob/living/human/finder = H
		finder.note_field_find(report, T) // context_travel.dm

/// Returns the seismic survey report of every field within range of T, richest and nearest first.
/proc/seismic_survey_report(turf/T)
	var/cx = land_oil_cell(T.x)
	var/cy = land_oil_cell(T.y)
	var/list/found = list()
	for (var/dx = -PROSPECT_RANGE, dx <= PROSPECT_RANGE, dx++)
		for (var/dy = -PROSPECT_RANGE, dy <= PROSPECT_RANGE, dy++)
			var/r = land_oil_cell_richness(cx + dx, cy + dy)
			if (r)
				found += list(list(r, max(abs(dx), abs(dy)), cx + dx, cy + dy))
	if (!found.len)
		return "Survey at [T.x], [T.y]: no oil fields within about [PROSPECT_RANGE * 8] tiles. [seismic_strata_text(T)]"
	var/list/lines = list()
	while (found.len && lines.len < 8)
		var/list/best = null
		for (var/list/F in found)
			if (!best || F[1] > best[1] || (F[1] == best[1] && F[2] < best[2]))
				best = F
		found -= list(best)
		var/fx = 1 + best[3] * 8 + 3
		var/fy = 1 + best[4] * 8 + 3
		var/dir = (best[3] > cx ? EAST : (best[3] < cx ? WEST : 0)) | (best[4] > cy ? NORTH : (best[4] < cy ? SOUTH : 0))
		// Reservoirs lie at depth (land_oil_fields.dm): the survey reads it.
		var/depth = land_oil_cell_depth(best[3], best[4])
		lines += "a [land_oil_richness_word(best[1])] field [dir ? "about [best[2] * 8] tiles [dir2text(dir)], " : "under you, "]near [fx], [fy], about [depth] storeys down"
	return "Survey at [T.x], [T.y]: [english_list(lines, and_text = "; ", comma_text = "; ")]. [seismic_strata_text(T)]"

/// The beds under T as the recorder's echoes show them (storey_rock_strata.dm).
/proc/seismic_strata_text(turf/T)
	return "The echoes show the rock under you: [rock_strata_log(T)]."

#undef PROSPECT_TIME
#undef PROSPECT_RANGE
