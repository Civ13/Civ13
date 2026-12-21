// Field stripping: any assembled vehicle, hand-built or not, comes apart with
// a cutting tool that suits its hull - a hatchet or saw through timber, a lit
// cutting torch through steel, and a cold chisel through either
// when nothing better is to hand. Frames and parts stay where they stand,
// loose, with the wear they had (take_apart in vehicle_assembly.dm).
//
// Without its key a locked vehicle still comes apart, as one would in life:
// the work takes three times as long, it is loud enough to be heard down the
// street, and the lock is cut away, so the loose parts carry no key binding.
// A padlock through a wheel has to be opened or cut off first.

#define FIELD_STRIP_FRAME_TIME 40 // per frame with a hatchet, saw or torch
#define FIELD_STRIP_CHISEL_TIME 100 // per frame with a hammer and chisel
#define FIELD_STRIP_FORCED 3 // times longer without the key

/obj/structure/vehicleparts/axis
	// Frames already cut loose by a strip that was interrupted.
	var/tmp/strip_done = 0

/// Returns TRUE when this vehicle's hull is timber rather than metal.
/obj/structure/vehicleparts/axis/proc/field_strip_wooden()
	if (istype(src, /obj/structure/vehicleparts/axis/carriage) || istype(src, /obj/structure/vehicleparts/axis/boat))
		return TRUE
	var/frames = 0
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (!istype(F, /obj/structure/vehicleparts/frame/ship) || istype(F, /obj/structure/vehicleparts/frame/ship/steel))
			return FALSE
		frames++
	return frames > 0

/// Returns how long one frame takes with tool I on this hull, or 0 when I cannot cut it.
/obj/structure/vehicleparts/axis/proc/field_strip_tool_time(obj/item/I)
	if (!I)
		return 0
	if (is_tool(I, TOOL_CHISEL))
		return FIELD_STRIP_CHISEL_TIME
	if (field_strip_wooden())
		if (is_tool(I, TOOL_HATCHET) || istype(I, /obj/item/weapon/saw))
			return FIELD_STRIP_FRAME_TIME
		return 0
	if (is_tool(I, TOOL_WELDER))
		return FIELD_STRIP_FRAME_TIME
	return 0

/// Returns the cutting tool H holds that suits this hull, active hand first, or null.
/obj/structure/vehicleparts/axis/proc/field_strip_tool(mob/living/human/H)
	for (var/obj/item/I in list(H.get_active_hand(), H.get_inactive_hand()))
		if (field_strip_tool_time(I))
			return I
	return null

/// Returns what H could cut this hull with, in words.
/obj/structure/vehicleparts/axis/proc/field_strip_tool_words()
	if (field_strip_wooden())
		return "a hatchet, a saw or a chisel"
	return "a cutting torch or a chisel"

/// Returns TRUE when H holds whatever opens this vehicle: its key, or the key to its doors.
/obj/structure/vehicleparts/axis/proc/field_strip_key_held(mob/living/human/H)
	if (keyed_vehicle_id && !key_access(H))
		return FALSE
	var/list/codes = list()
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (F.doorcode)
			codes |= F.doorcode
	if (!codes.len)
		return TRUE
	var/list/held = list()
	for (var/obj/item/weapon/key/K in H.contents)
		held |= K.code
	for (var/obj/item/weapon/storage/belt/keychain/C in H.contents)
		for (var/obj/item/weapon/key/K in C.contents)
			held |= K.code
	for (var/code in codes)
		if (!(code in held))
			return FALSE
	return TRUE

/// Returns why H cannot strip this vehicle down now, or null.
/obj/structure/vehicleparts/axis/proc/field_strip_refusal(mob/living/human/H)
	if (!components.len)
		return "it is not assembled"
	if (moving || currentspeed || (engine && engine.on))
		return "stop it and switch the engine off first"
	var/obj/structure/vehicleparts/frame/C = chained_frame()
	if (C)
		return "a padlock holds a wheel; open it or cut it off first"
	for (var/obj/structure/vehicleparts/frame/F in components)
		for (var/mob/living/L in get_turf(F)) // any storey: vehicle_ground_leaves() checks the storey
			if (L.buckled && !vehicle_ground_leaves(L, get_turf(F), src))
				return "[L] is still seated in it"
	if (H && !field_strip_tool(H))
		return "you need [field_strip_tool_words()] in hand"
	return null

/// H strips this vehicle down frame by frame. Returns TRUE when it came apart.
/obj/structure/vehicleparts/axis/proc/field_strip(mob/living/human/H)
	var/why = field_strip_refusal(H)
	if (why)
		to_chat(H, SPAN_WARNING("You cannot strip it down: [why]."))
		return FALSE
	var/forced = !field_strip_key_held(H)
	var/frames = 0
	for (var/obj/structure/vehicleparts/frame/F in components)
		frames++
	var/question = "Strip [name] down? Its frames and parts come loose where they stand."
	if (forced)
		question += " You have no key for it: cutting through its locks takes three times as long and everyone nearby will hear it."
	if (WWinput(H, question, "Strip it down", "No", list("No", "Yes")) != "Yes")
		return FALSE
	if (QDELETED(src) || !within_reach(H, src) || field_strip_refusal(H))
		return FALSE
	var/obj/item/tool = field_strip_tool(H)
	H.visible_message(SPAN_WARNING("[H] starts stripping \the [src] down with \the [tool]."), SPAN_NOTICE("You start stripping \the [src] down."))
	if (forced)
		log_game("[key_name(H)] started stripping the locked vehicle [name] at [x],[y],[z] without its key.")
	while (strip_done < frames)
		tool = field_strip_tool(H)
		if (!tool)
			break
		var/delay = field_strip_tool_time(tool) * (forced ? FIELD_STRIP_FORCED : 1)
		delay = tool_work_time(tool, trade_time(H, delay, "mechanic"))
		field_strip_noise(tool, forced)
		if (!do_after(H, delay, src) || QDELETED(src) || field_strip_refusal(H))
			to_chat(H, SPAN_NOTICE("You stop. [strip_done] of [frames] frame\s are cut loose; carry on to finish."))
			return FALSE
		strip_done++
	if (strip_done < frames)
		return FALSE
	strip_done = 0
	log_game("[key_name(H)] stripped the vehicle [name] down at [x],[y],[z][forced ? " without its key" : ""].")
	H.visible_message(SPAN_WARNING("[H] strips \the [src] down to its frames and parts."))
	var/list/frames_left = list()
	for (var/obj/structure/vehicleparts/frame/F in components)
		frames_left += F
	take_apart()
	name = initial(name)
	if (forced)
		// The locks are cut away with the work.
		keyed_vehicle_id = null
		key_generation = initial(key_generation)
		for (var/obj/structure/vehicleparts/frame/F in frames_left)
			F.doorcode = 0
	return TRUE

/// Plays the sound of tool cutting this hull, carrying far when the work is forced.
/obj/structure/vehicleparts/axis/proc/field_strip_noise(obj/item/tool, forced)
	var/sound = 'sound/effects/clang.ogg'
	if (is_tool(tool, TOOL_WELDER))
		sound = pick('sound/effects/sparks1.ogg', 'sound/effects/sparks2.ogg', 'sound/effects/sparks3.ogg')
	else if (istype(tool, /obj/item/weapon/saw))
		sound = 'sound/items/woodsaw.ogg'
	else if (is_tool(tool, TOOL_HATCHET))
		sound = 'sound/effects/chop.ogg'
	playsound(get_turf(src), sound, forced ? 100 : 50, TRUE, forced ? 10 : 0)
	if (forced)
		visible_message(SPAN_WARNING("[field_strip_wooden() ? "Timber splinters" : "Metal shrieks"] as someone cuts through the locks of \the [src]."))

/obj/structure/vehicleparts/frame/verb/strip_vehicle_down()
	set category = null
	set name = "Strip vehicle down"
	set desc = "Cut this vehicle apart into loose frames and parts."
	set src in view(1)
	var/mob/living/human/H = usr
	if (!istype(H) || H.stat != CONSCIOUS || H.restrained() || !axis || !within_reach(H, src))
		return
	axis.field_strip(H)

#undef FIELD_STRIP_FRAME_TIME
#undef FIELD_STRIP_CHISEL_TIME
#undef FIELD_STRIP_FORCED
