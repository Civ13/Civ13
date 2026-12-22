// ============================================================
// Ctrl+click from the helm: steer for that spot
// ------------------------------------------------------------
// Someone at the tiller of a built sea hull on a free course
// (hull_course.dm), or at the wheel of a frame ship, Ctrl+clicks open water
// or a spot off her deck and she is steered round to keep it ahead. Her
// speed stays where the helm left it. A rudder order or a compass heading
// takes the steering back, and she stops steering for the spot once she
// comes up on it. Pointing at a spot needs no compass: the helmsman steers
// by eye.
// ============================================================

#define HULL_SPOT_ARRIVED 2 // Tiles from the helm to the spot that count as there.

/datum/craft
	var/tmp/turf/steer_spot = null // The spot the helm steers for, or null.

/// Returns the bearing in whole degrees from turf from to turf T.
/proc/steer_spot_bearing(turf/from, turf/T)
	return orbit_heading_normal(round(90 - arctan(T.x - from.x, T.y - from.y), 1))

/// Points steer_to at the spot from her helm, or ends steering for it once there or lost. Returns TRUE while she still steers for it.
/datum/craft/proc/steer_spot_update()
	// Following a plotted passage, the helm steers for its next turning point (sea_passage.dm).
	if (passage && !passage.update())
		return FALSE
	var/turf/T = steer_spot
	// Her helm stands where her body is placed from.
	var/datum/craft_body/built/B = body
	var/turf/from = (istype(B) && B.placed()) ? locate(B.px, B.py, B.z) : null
	if (!T || !from || T.z != from.z || !course_free() || anchored)
		steer_spot = null
		return FALSE
	// Along a passage, the passage says when she has come up on a turning point.
	if (!passage && get_dist(from, T) <= HULL_SPOT_ARRIVED)
		steer_spot = null
		steer_to = null
		rudder = 0
		crew_message(SPAN_NOTICE("She comes up on the spot the helm steered for."))
		return FALSE
	// Along a passage she is held on the line between its turning points.
	var/bearing = passage ? passage.course_to_make(from.x, from.y) : steer_spot_bearing(from, T)
	if (isnull(bearing) || orbit_heading_normal(course_angle()) == bearing)
		steer_to = null
	else
		steer_to = bearing
	return TRUE

/// Ctrl+click on T by H at this tiller: steer her for that spot. Returns TRUE when the helm took it.
/obj/structure/hull_tiller/proc/steer_for_spot(mob/living/human/H, turf/T)
	if (!craft || !istype(T) || T.z != z || !within_reach(H, src) || H.incapacitated())
		return FALSE
	if (craft_at(T) == craft || !craft.course_free() || !craft.body?.placed())
		return FALSE
	var/why = steer_spot_refusal(H)
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return TRUE
	reclaim_agent_approach(H)
	craft.rudder = 0
	craft.course_last = world.time
	// The helm plots a passage there her hull fits through, tacking under sail alone (sea_passage.dm).
	var/datum/sea_passage/P = sea_passage_start(craft, null, H, T)
	if (!P)
		if (craft.passage)
			craft.passage.finish(null)
		craft.steer_spot = T
	if (!craft.steer_spot_update())
		return TRUE
	craft.ledger?.note_storm_pilot(H)
	if (P)
		craft.crew_message(SPAN_NOTICE("[H] at the tiller: a passage to that spot, [dir2text(get_dir(src, T))] of us, [P.points.len] leg\s.[craft.course_still_note() ? " [craft.course_still_note()]" : ""]"))
	else
		craft.crew_message(SPAN_NOTICE("[H] at the tiller: steer for that spot, [dir2text(get_dir(src, T))] of us. No clear passage is seen, so she steers straight for it.[craft.course_still_note() ? " [craft.course_still_note()]" : ""]"))
	return TRUE

/// Returns why H cannot have the helm steer for a spot or along a line now, or null.
/obj/structure/hull_tiller/proc/steer_spot_refusal(mob/living/human/H)
	if (!craft || !craft.course_free() || !craft.body?.placed())
		return "She is not afloat."
	if (voyage || crossing_hold_current())
		return "She is out on the world chart; nobody steers her from here until she is back."
	var/why = craft.gangplank_refusal() || (craft.grapple ? craft.grapple_refusal() : null)
	if (why)
		return why
	if (craft.anchored)
		return "Weigh anchor before steering for a spot."
	if (craft.helm_access(H) != CRAFT_HELM_FREE)
		return "The [craft.name] is registered to another crew. Take the tiller by hand first."
	return null

/// H at this tiller has the helm follow the line laid on her chart. Returns a refusal, or null.
/obj/structure/hull_tiller/proc/follow_chart(mob/living/human/H)
	var/datum/sea_passage/plan = craft ? craft.chart_plan : null
	if (!plan)
		return "No line is laid on the chart."
	var/why = steer_spot_refusal(H)
	if (why)
		return why
	reclaim_agent_approach(H)
	craft.rudder = 0
	craft.course_last = world.time
	var/anchor = plan.anchor_at_end
	var/datum/sea_passage/P = sea_passage_start(craft, null, H, plan.goals)
	if (!P)
		return "No clear way along that line is seen from here."
	P.anchor_at_end = anchor
	craft.chart_clear()
	craft.ledger?.note_storm_pilot(H)
	craft.crew_message(SPAN_NOTICE("[H] at the tiller: along the line on the chart, [P.points.len] leg\s.[craft.course_still_note() ? " [craft.course_still_note()]" : ""]"))
	craft.steer_spot_update()
	return null

/// H at this tiller has the helm come in by the channel called name (harbour_approach.dm). Returns a refusal, or null.
/obj/structure/hull_tiller/proc/follow_channel(mob/living/human/H, name)
	var/why = steer_spot_refusal(H)
	if (why)
		return why
	reclaim_agent_approach(H)
	craft.rudder = 0
	craft.course_last = world.time
	why = channel_approach(craft, null, H, name)
	if (why)
		return why
	craft.chart_clear()
	craft.ledger?.note_storm_pilot(H)
	craft.crew_message(SPAN_NOTICE("[H] at the tiller: make for the channel [craft.passage.channel].[craft.course_still_note() ? " [craft.course_still_note()]" : ""]"))
	craft.steer_spot_update()
	return null

/// Returns the commissioned tiller within H's reach, or null.
/proc/steer_spot_tiller_near(mob/living/human/H)
	for (var/obj/structure/hull_tiller/tiller in range(1, H))
		if (tiller.craft && within_reach(H, tiller))
			return tiller
	return null

// ---- Frame ships: the wheel ------------------------------------------

/// Returns the frame ship whose wheel is within H's reach, or null.
/proc/steer_spot_wheel_near(mob/living/human/H)
	for (var/obj/structure/vehicleparts/shipwheel/W in range(1, H))
		if (W.anchored && istype(W.ship, /obj/structure/vehicleparts/axis/ship) && within_reach(H, W))
			return W.ship
	return null

/// Ctrl+click on T from the helm H stands at, if any: a built hull's tiller or a frame ship's wheel. Returns TRUE when a helm took it.
/proc/steer_spot_from_helm(mob/living/human/H, turf/T)
	if (!istype(H) || !istype(T))
		return FALSE
	var/obj/structure/hull_tiller/tiller = steer_spot_tiller_near(H)
	if (tiller && tiller.steer_for_spot(H, T))
		return TRUE
	var/obj/structure/vehicleparts/axis/ship/S = steer_spot_wheel_near(H)
	if (S && S.steer_to_spot(H, T))
		return TRUE
	return FALSE

#undef HULL_SPOT_ARRIVED
