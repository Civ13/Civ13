// The water line slides over a step.
//
// A person who walked out of the water used to get their legs back all at
// once, and to lose them all at once on the way in: the mask that hides the
// submerged body (apply_water_mask, update_icons.dm) was put on or taken off in
// one frame, and only on the next Life tick. Now a step looks at the new tile
// at once, and the line moves over the length of the step's glide:
//  - stepping in, it rises from under the feet to the water's depth;
//  - stepping out, it drops from that depth past the feet, and then the mask
//    comes off;
//  - between two depths, it moves from one line to the other.
//
// How it is drawn. The usual mask is one alpha filter per image, and an image
// already in `overlays` is a snapshot, so animating those filters does nothing.
// For the length of a slide the body is drawn as one group instead
// (KEEP_TOGETHER on the mob, so clothes, held items and footwear are cut by the
// same line), with a single filter on the mob whose `y` is animated. The
// deeper of the two masks is always the one drawn, moved down by the distance
// its own line is above the line wanted. When the slide ends the usual
// per-image mask comes back, at the same line.
//
// Nothing here decides who is swimming or drowning: handle_drowning() still
// does that once a second. Lying, drowning and diving bodies, and crew in a
// gun hatch, get no slide.

// Pixels under the feet where the line starts on the way in and ends on the
// way out, so the mask's edge is clear of the sprite at both ends.
#define WATER_LINE_UNDER_FEET 3
// The shortest and longest slide, in deciseconds.
#define WATER_LINE_SLIDE_MIN 2
#define WATER_LINE_SLIDE_MAX 8

/mob/living/human
	// When this person last took a step, and how long that step's glide runs.
	var/tmp/water_step_time = null
	var/tmp/water_step_glide = 0
	// The mask state apply_water_mask() last drew for.
	var/tmp/water_line_last = null
	// The slide in progress: the mask drawn (null when there is none), the
	// filter offsets it moves between, when it began and how long it runs.
	var/tmp/water_slide_state = null
	var/tmp/water_slide_from = 0
	var/tmp/water_slide_to = 0
	var/tmp/water_slide_start = 0
	var/tmp/water_slide_time = 0
	// Counts slides started and stopped, so a finished slide's timer knows
	// when it has been replaced.
	var/tmp/water_slide_gen = 0
	// TRUE when the mob was already drawn as one group before the slide.
	var/tmp/water_slide_grouped = FALSE

/// Returns the top row (1 = bottom) the water mask state hides, or 0 for no water mask.
/proc/water_line_height(state)
	switch (state)
		if ("seashallow_over1")
			return 8
		if ("seashallow_over2")
			return 14
		if ("seashallow_over3")
			return 21
	return 0

/// Returns TRUE when a person standing on T wades, FALSE on dry footing, or null where handle_drowning() decides.
/proc/wading_line_at(turf/T)
	if (!isturf(T) || flood_airless(T))
		return null
	var/covered = T.iscovered()
	if (istype(T, /turf/floor/beach/water/deep))
		if (covered)
			return FALSE
		// A low-water ford (flood_fords.dm) is waded; other deep water is swum.
		return river_ford_at(T) ? TRUE : null
	var/band = covered ? FLOOD_BAND_NONE : flood_band_at(T)
	if (band >= FLOOD_BAND_DEEP)
		return null
	if ((is_open_water(T) && !covered) || band >= FLOOD_BAND_KNEE)
		return TRUE
	if (istype(T, /turf/floor/sub_deck))
		var/turf/floor/sub_deck/deck = T
		return deck.water_depth > 0
	return FALSE

/// Returns how long this person's current step glides, in deciseconds, kept between the shortest and longest slide.
/mob/living/human/proc/water_line_glide()
	var/glide = glide_size > 0 ? world.icon_size * world.tick_lag / glide_size : movement_delay()
	return clamp(glide, WATER_LINE_SLIDE_MIN, WATER_LINE_SLIDE_MAX)

// Called from Move() after a real step. Life sets water_overlay once a second;
// this sets it on the step for the plain cases, so the line starts to move as
// the foot goes in.
/// Notes the step for the water line slide and updates the wading mask for the tile stepped onto.
/mob/living/human/proc/water_line_step()
	water_step_time = world.time
	water_step_glide = water_line_glide()
	if (drowning || free_diving || lying || !isturf(loc))
		return
	var/wading = wading_line_at(loc)
	if (isnull(wading))
		return
	// Nothing to do unless the tile is wetter or drier, or its water is a different depth.
	if (wading == water_overlay && (!wading || water_mask_state() == water_line_last))
		return
	// Boats, the seabed, sunken decks and hatches stay with handle_drowning().
	if (istype(buckled, /obj/structure/vehicle/boat) || sea_storey_under(src) || gun_hatch_mask_state() || submerged_built_hull_deck(loc))
		return
	water_overlay = wading
	life_water_refresh()

/// Returns the filter offset of the slide in progress at this moment.
/mob/living/human/proc/water_line_slide_offset()
	if (water_slide_time <= 0)
		return water_slide_to
	var/done = clamp((world.time - water_slide_start) / water_slide_time, 0, 1)
	return water_slide_from + (water_slide_to - water_slide_from) * done

/// Returns TRUE when a change of mask from old_state to new_state should slide: it follows a step, on a standing body, between water lines.
/mob/living/human/proc/water_line_can_slide(old_state, new_state)
	if (lying || drowning || free_diving || !isturf(loc))
		return FALSE
	if (isnull(water_step_time) || world.time - water_step_time > water_step_glide)
		return FALSE
	// A clientless walker's step is drawn by animating pixel_w/pixel_z
	// (human_tile_step_slide), and Dream Seeker draws a KEEP_TOGETHER body at
	// its real spot, ignoring that animation, until the flag comes off: walkers
	// popped onto the new tile for the whole water line slide on every stream
	// they waded in or out of (all modes video trace, master 57c6fe3a). Their
	// mask changes at once instead.
	if (!client && human_tile_slide_owned)
		return FALSE
	// Hatch masks are not water lines.
	if ((old_state && !water_line_height(old_state)) || (new_state && !water_line_height(new_state)))
		return FALSE
	return TRUE

/// Starts the slide from old_state's line, or from where a slide in progress has got to, to new_state's line.
/mob/living/human/proc/water_line_slide_begin(old_state, new_state)
	var/drawn = old_state
	var/line = old_state ? water_line_height(old_state) : -WATER_LINE_UNDER_FEET
	if (water_slide_state)
		drawn = water_slide_state
		line = water_line_height(drawn) + water_line_slide_offset()
	else
		water_slide_grouped = (appearance_flags & KEEP_TOGETHER) ? TRUE : FALSE
	var/target = new_state ? water_line_height(new_state) : -WATER_LINE_UNDER_FEET
	var/mask = water_line_height(new_state) > water_line_height(drawn) ? new_state : drawn
	water_slide_state = mask
	water_slide_from = line - water_line_height(mask)
	water_slide_to = target - water_line_height(mask)
	water_slide_start = world.time
	water_slide_time = water_step_glide
	addtimer(CALLBACK(src, PROC_REF(water_line_slide_end), ++water_slide_gen), water_slide_time)

/// Forgets the slide in progress and stops drawing the body as one group for it.
/mob/living/human/proc/water_line_slide_stop()
	if (!water_slide_state)
		return
	water_slide_state = null
	water_slide_gen++
	if (water_slide_grouped)
		return
	if (creature_depth_hidden)
		creature_depth_loose = TRUE // drawn as one group until depth images show it no more
	else
		appearance_flags &= ~KEEP_TOGETHER

/// Puts the usual mask back when slide number gen has run its time.
/mob/living/human/proc/water_line_slide_end(gen)
	if (QDELETED(src) || gen != water_slide_gen || !water_slide_state)
		return
	apply_water_mask()
	// The images in overlays are snapshots without the per-image mask.
	if (icon_update)
		update_icons()
	human_tile_slide_redraw()

// apply_water_mask() calls this first. A slide in progress is drawn again from
// where it has got to, so images replaced part way (something picked up, a
// redraw) do not send the line back to its start.
/// Draws the water line slide when one is due or in progress. Returns TRUE when it drew the mask.
/mob/living/human/proc/water_line_slide_apply()
	var/state = water_mask_state()
	if (state != water_line_last)
		var/old_state = water_line_last
		water_line_last = state
		if (water_line_can_slide(old_state, state))
			water_line_slide_begin(old_state, state)
		else
			water_line_slide_stop()
	else if (water_slide_state && (world.time >= water_slide_start + water_slide_time || lying || drowning || free_diving))
		water_line_slide_stop()
	if (!water_slide_state)
		return FALSE
	filters = null
	appearance_flags |= KEEP_TOGETHER
	clear_overlay_filters()
	apply_footwear_water_mask(null)
	filters += filter(type="alpha", icon=icon('icons/turf/beach.dmi', water_slide_state), y=water_line_slide_offset(), flags=MASK_INVERSE)
	var/left = water_slide_start + water_slide_time - world.time
	// Parallel: an animate on the mob's filter is an animation of the mob, and
	// without the flag it cut the body's own step slide (pixel_w/pixel_z,
	// human_tile_step_slide): walkers wading in or out were drawn up to two
	// tiles ahead until their next step drew them back (all modes video).
	if (left > 0)
		animate(filters[filters.len], y = water_slide_to, time = left, flags = ANIMATION_PARALLEL)
	// The tile stays clickable while any of the body is masked.
	set_water_click_area(TRUE)
	return TRUE

#undef WATER_LINE_UNDER_FEET
#undef WATER_LINE_SLIDE_MIN
#undef WATER_LINE_SLIDE_MAX
