// The mechanic's part of an Outbreak car: how good its engine still is, what
// is left of its exhaust, and the repair manuals that say how to work on each
// sort of car. A poor engine starts badly; a rusted exhaust is heard far off.
// Cars on other maps have neither (both vars stay null).

/// Seconds of driving that take one point off the engine and off the exhaust.
#define ENGINE_WEARS 90
#define EXHAUST_WEARS 60
/// Mechanics level at which nobody needs the manual.
#define NO_MANUAL_LEVEL 6
#define ENGINE_WORK_TIME (14 SECONDS)
#define EXHAUST_WORK_TIME (8 SECONDS)

/obj/structure/vehicleparts/axis
	/// How good the engine and the exhaust are, 0 to 100. The exhaust is -1 when there is none. Null where they do not count.
	var/engine_state = null
	var/exhaust_state = null

/// Returns "everyday", "heavy" or "sports": which repair manual covers this car.
/obj/structure/vehicleparts/axis/proc/car_sort()
	for (var/number in 1 to outbreak_car_kinds().len)
		if (type == outbreak_car_layout(number)[2])
			return outbreak_car_kinds()[number][5]
	return "everyday"

/// Returns the repair manual for a sort of car.
/proc/outbreak_car_manual(sort)
	return list("everyday" = "Repair Manual: Everyday Cars", "heavy" = "Repair Manual: Vans and Trucks", "sports" = "Repair Manual: Sports Cars")[sort]

/// Returns TRUE when this person knows how to work on the engine and exhaust of A.
/mob/living/human/proc/outbreak_knows_car(obj/structure/vehicleparts/axis/A)
	return survivor && (survivor.occupation == "Mechanic" || outbreak_level("mechanics") >= NO_MANUAL_LEVEL || survivor.books[outbreak_car_manual(A.car_sort())] >= 1)

// ---------------------------------------------------------------- what it does

/// Returns how many times as far as usual this vehicle is heard.
/obj/structure/vehicleparts/axis/proc/outbreak_loudness()
	if (isnull(exhaust_state))
		return 1
	if (exhaust_state < 0)
		return 2
	return 1.6 - 0.7 * exhaust_state / 100

/// Wears the engine and the exhaust by seconds of driving.
/obj/structure/vehicleparts/axis/proc/outbreak_car_wear(seconds)
	if (isnull(engine_state))
		return
	engine_state = max(0, engine_state - seconds / ENGINE_WEARS)
	if (exhaust_state > 0)
		exhaust_state = max(0, exhaust_state - seconds / EXHAUST_WEARS)

/// Returns the chance in a hundred that the engine catches when it is started.
/obj/structure/vehicleparts/axis/proc/outbreak_start_chance()
	return isnull(engine_state) ? 100 : min(100, 25 + engine_state * 1.5)

/// Tries the engine for user. Returns FALSE when it only turns over.
/obj/structure/vehicleparts/axis/proc/outbreak_engine_catches(mob/user)
	if (prob(outbreak_start_chance()))
		return TRUE
	playsound(loc, 'sound/machines/click.ogg', 50, FALSE, 5)
	outbreak_noise(src, 8)
	to_chat(user, SPAN_WARNING("The engine turns over and does not catch.[engine_state < 25 ? " It needs work." : " Try again."]"))
	return FALSE

// ---------------------------------------------------------------- working on it

/// An exhaust off a car, with what is left of it.
/obj/item/car_exhaust
	name = "car exhaust"
	desc = "A pipe and a silencer. It goes on the frame that holds the engine, with a wrench in your other hand."
	icon = 'icons/obj/alarm_devices.dmi'
	icon_state = "exhaust"
	w_class = ITEM_SIZE_LARGE
	force = 8
	flammable = FALSE
	var/state = 100

/obj/item/car_exhaust/on_runtime_spawn()
	..()
	if (state == 100)
		state = rand(35, 100)

/obj/item/car_exhaust/examine(mob/user)
	..()
	to_chat(user, "It is [outbreak_part_words(state)].")

/obj/item/car_exhaust/attackby(obj/item/W, mob/living/human/H)
	if (!is_tool(W, TOOL_WELDER) || !istype(H))
		return ..()
	if (state >= 90)
		to_chat(H, SPAN_NOTICE("There is nothing to mend on it."))
		return TRUE
	if (do_after(H, EXHAUST_WORK_TIME, src) && !QDELETED(src))
		state = min(90, state + 25 + 5 * H.outbreak_level("mechanics"))
		H.outbreak_practise("mechanics", 3)
		to_chat(H, SPAN_NOTICE("You close the holes in \the [src]. It is [outbreak_part_words(state)]."))
	return TRUE

/// Returns state, 0 to 100, in words.
/proc/outbreak_part_words(state)
	return state >= 75 ? "in good order" : (state >= 45 ? "worn" : (state >= 20 ? "in poor order" : "nearly gone"))

/// Adds what can be done to the engine and exhaust on this frame to jobs, as label = job.
/obj/structure/vehicleparts/frame/proc/outbreak_car_jobs(list/jobs)
	if (!axis || isnull(axis.engine_state) || !engine_frame())
		return
	if (axis.engine_state < 95)
		jobs["Work on the engine"] = "engine"
	if (axis.exhaust_state >= 0)
		jobs["Take off the exhaust"] = "exhaust"

/// H does job "engine" or "exhaust" on this frame. Returns TRUE when it was done.
/obj/structure/vehicleparts/frame/proc/outbreak_car_job(job, mob/living/human/H)
	var/obj/structure/vehicleparts/axis/A = axis
	if (job == "exhaust")
		H.visible_message(SPAN_NOTICE("[H] starts to unbolt the exhaust of \the [A]."))
		if (!do_after(H, trade_time(H, EXHAUST_WORK_TIME, "mechanic"), src) || A.exhaust_state < 0)
			return FALSE
		var/obj/item/car_exhaust/E = new(get_turf(H))
		E.state = A.exhaust_state
		A.exhaust_state = -1
		H.put_in_hands(E)
		H.outbreak_practise("mechanics", 2)
		return TRUE
	if (!H.outbreak_knows_car(A))
		to_chat(H, SPAN_WARNING("You do not know this engine. Read the [outbreak_car_manual(A.car_sort())], or get to mechanics [NO_MANUAL_LEVEL]."))
		return FALSE
	var/obj/item/machine_part/part = H.outbreak_carries(/obj/item/machine_part)
	if (!part)
		to_chat(H, SPAN_WARNING("You need a machine part to put in it, such as a spring or a gear."))
		return FALSE
	if (A.engine?.on)
		to_chat(H, SPAN_WARNING("Turn the engine off first."))
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] starts working on the engine of \the [A]."))
	if (!do_after(H, trade_time(H, ENGINE_WORK_TIME, "mechanic"), src) || QDELETED(part) || part != H.outbreak_carries(part.type) || A.engine?.on)
		return FALSE
	H.remove_from_mob(part)
	qdel(part)
	A.engine_state = min(100, A.engine_state + 12 + 4 * H.outbreak_level("mechanics"))
	H.outbreak_practise("mechanics", 5)
	to_chat(H, SPAN_NOTICE("The engine is [outbreak_part_words(A.engine_state)] now."))
	return TRUE

/// H fits exhaust E to this frame. Returns TRUE when it took the action.
/obj/structure/vehicleparts/frame/proc/fit_exhaust(obj/item/car_exhaust/E, mob/living/human/H)
	if (!axis || isnull(axis.exhaust_state) || !engine_frame())
		to_chat(H, SPAN_WARNING("The exhaust goes on the frame of a car that holds the engine."))
		return TRUE
	if (axis.exhaust_state >= 0)
		to_chat(H, SPAN_WARNING("\The [axis] still has its exhaust. Take it off with a wrench first."))
		return TRUE
	var/obj/item/W = H.get_inactive_hand()
	if (!W || !is_tool(W, TOOL_WRENCH))
		to_chat(H, SPAN_WARNING("Hold a wrench in your other hand to fit \the [E]."))
		return TRUE
	H.visible_message(SPAN_NOTICE("[H] starts bolting \the [E] to \the [axis]."))
	if (do_after(H, trade_time(H, EXHAUST_WORK_TIME, "mechanic"), src) && !QDELETED(E) && E.loc == H && axis?.exhaust_state < 0)
		axis.exhaust_state = E.state
		H.remove_from_mob(E)
		qdel(E)
		H.outbreak_practise("mechanics", 2)
		to_chat(H, SPAN_NOTICE("You bolt the exhaust on. \The [axis] will be easier to miss."))
	return TRUE

/// Tells user what the engine and the exhaust look like.
/obj/structure/vehicleparts/frame/proc/outbreak_car_examine(mob/user)
	if (!axis || isnull(axis.engine_state) || !engine_frame())
		return
	to_chat(user, "The engine is [outbreak_part_words(axis.engine_state)].")
	if (axis.exhaust_state < 0)
		to_chat(user, SPAN_WARNING("It has no exhaust, and will be heard from far away."))
	else
		to_chat(user, "The exhaust is [outbreak_part_words(axis.exhaust_state)].")

#undef ENGINE_WEARS
#undef EXHAUST_WEARS
#undef NO_MANUAL_LEVEL
#undef ENGINE_WORK_TIME
#undef EXHAUST_WORK_TIME
