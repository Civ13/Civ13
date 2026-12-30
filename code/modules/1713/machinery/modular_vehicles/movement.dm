//////////////////////// REFACTORED MOVEMENT SYSTEM ////////////////////////
/// Consolidated wheel and track implementation using wheel_config datums.
/// This replaces 50+ type definitions with a single parameterizable type.

/obj/structure/vehicleparts/movement
	name = "wheel"
	layer = 2.99
	crushable = FALSE
	var/broken = FALSE
	var/reversed = FALSE
	LAZY_VAR(/obj/structure/vehicleparts/axis, axis)
	LAZY_VAR(/obj/structure/vehicleparts/frame, connected)
	var/ntype = "wheel"
	var/base_icon = ""
	var/movement_icon = ""
	var/type_name = "wheel"  // For compatibility with old code

	/// Initialize movement with a wheel configuration
	New()
		..()
		if (!istype(src, /obj/structure/vehicleparts/movement/sail))
			if (!wconfig)
				// Default to standard wheel if none provided
				wconfig = get_wheel_config("standard_wheel")

			if (wconfig)
				src.name = wconfig.name
				src.icon = wconfig.icon
				src.icon_state = wconfig.icon_state
				src.type_name = wconfig.type_name  // Set for compatibility
				src.ntype = wconfig.type_name      // Set ntype for rendering logic
				src.reversed = wconfig.is_reversed || initial(reversed) // the legacy reversed types share a forward config
				broken = FALSE

	/// Get movement component type (wheel or track)
	proc/get_type()
		if (wconfig)
			return wconfig.type_name
		return "wheel"

	/// Get base icon state for this movement
	proc/get_base_icon()
		if (wconfig)
			return wconfig.base_icon_state
		return "wheel_default"

	/// Get movement animation icon state
	proc/get_movement_icon()
		if (wconfig)
			return wconfig.movement_icon_state
		return "wheel_default_m"

	/// Check if this movement is reversed
	proc/is_reversed()
		return src.reversed

	/// Returns surface glaze/damp delay multiplier at turf T, keeping dry/muddy baseline untouched for tracks.
	proc/glaze_delay_mult(turf/T = get_turf(src))
		if (!T)
			return 1
		var/traction = vehicle_glaze_traction(T, is_track())
		if (traction == "glaze")
			return vehicle_glaze_delay_mult(T, is_track())
		if (traction == "damp" && !is_track())
			var/turf/floor/FL = T
			if (!istype(FL) || !FL.muddy)
				return vehicle_glaze_delay_mult(T, FALSE)
		return 1

	/// Returns TRUE when this running gear part may traverse water turf T via amphibious hull propulsion.
	proc/water_traction_ok(turf/T = get_turf(src))
		return axis && axis.amphibious && !axis.amphibious_flooded && axis.can_enter_water(T)

	proc/load_config(var/datum/wheel_config/new_config = null)
		if (new_config)
			wconfig = new_config
		if (wconfig)
			src.name = wconfig.name
			src.icon = wconfig.icon
			src.icon_state = wconfig.icon_state
			src.type_name = wconfig.type_name  // Set for compatibility
			src.ntype = wconfig.type_name      // Set ntype for rendering logic
			src.reversed = wconfig.is_reversed || initial(reversed) // the legacy reversed types share a forward config
			broken = FALSE

	update_icon()
		if (!wconfig)
			return

		if (broken)
			icon_state = "[wconfig.base_icon_state]_broken"
		else
			if (axis)
				if (axis.moving && axis.currentspeed > 0)
					icon_state = "[wconfig.movement_icon_state]"
				else
					icon_state = "[wconfig.base_icon_state]"
			else
				icon_state = "[wconfig.base_icon_state]"

		if (connected)
			invisibility = 101
			connected.update_icon()
			return

	MouseDrop(var/obj/structure/vehicleparts/frame/VP)
		if (istype(VP, /obj/structure/vehicleparts/frame) && VP.axis)
			//Front-Right, Front-Left, Back-Right, Back-Left; FR, FL, BR, BL
			if (!isemptylist(VP.axis.corners))
				var/corner_idx = 0
				if (VP == VP.axis.corners[1])
					corner_idx = 1
				else if (VP == VP.axis.corners[2])
					corner_idx = 2
				else if (VP == VP.axis.corners[3])
					corner_idx = 3
				else if (VP == VP.axis.corners[4])
					corner_idx = 4
				else
					return

				// Determine reversed state based on corner position
				var/movement_type = src.type_name
				if (wconfig)
					movement_type = wconfig.type_name
				if (movement_type == "wheel")
					reversed = (corner_idx > 2)  // Back wheels are reversed
				else if (movement_type == "track")
					reversed = (corner_idx > 2)  // Tracks may reverse differently
				dir = VP.axis.dir

				VP.axis.wheels += src
				SET_LAZY(axis, VP.axis)
				SET_LAZY(connected, VP)
				SET_LAZY_ON(VP, mwheel, src)
				forceMove(VP)
				playsound(loc, 'sound/effects/lever.ogg', 80, TRUE)
				return
		// Anything else (e.g. the car workshop's MouseDrop_T taking a wheel).
		return ..()

	attackby(var/obj/item/I, var/mob/living/human/H)
		// Broken or worn: a welding tool mends it (vehicle_wear.dm).
		if (weld_mend(I, H))
			return
		else
			..()

	ex_act(severity)
		switch(severity)
			if (1.0)
				Destroy()
				return
			if (2.0)
				if (prob(30))
					Destroy()
					return
			if (3.0)
				if (!broken)
					// give_out() lets a run-flat insert take the blast once (vehicle_wheel_upgrades.dm).
					give_out()
					if (broken)
						visible_message(SPAN_DANGER("\The [name] breaks down!"))

	Destroy()
		if (axis)
			while (src in axis.wheels)
				axis.wheels -= src
			while (src in axis.masts)
				axis.masts -= src
		if (connected && connected.mwheel == src)
			SET_LAZY_ON(connected, mwheel, null)
		SET_LAZY(axis, null)
		SET_LAZY(connected, null)
		..()


/// Compatibility layer: These types now map to configs
/// Old code can still use /obj/structure/vehicleparts/movement/tracks/mtlb/left_front, etc.
/// and it will create the proper config-based movement

// Standard wheels (backwards compatibility)
/obj/structure/vehicleparts/movement/reversed/New()
	..()
	wconfig = get_wheel_config("standard_wheel_reversed")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/armored/New()
	..()
	wconfig = get_wheel_config("armored_wheel")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/armored/reversed/New()
	..()
	wconfig = get_wheel_config("armored_wheel_reversed")
	load_config(wconfig)

// BTR-80 wheels
/obj/structure/vehicleparts/movement/armored/btr/left/New()
	..()
	wconfig = get_wheel_config("btr80_wheel_front_left")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/armored/btr/right/New()
	..()
	wconfig = get_wheel_config("btr80_wheel_front_right")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/armored/btr/left/reversed/New()
	..()
	wconfig = get_wheel_config("btr80_wheel_back_left")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/armored/btr/right/reversed/New()
	..()
	wconfig = get_wheel_config("btr80_wheel_back_right")
	load_config(wconfig)

// Generic tracks
/obj/structure/vehicleparts/movement/tracks/New()
	..()
	wconfig = get_wheel_config("track_standard")
	load_config(wconfig)

// Generic tracks
/obj/structure/vehicleparts/movement/tracks/reversed/New()
	..()
	wconfig = get_wheel_config("track_standard_reversed")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/left/New()
	..()
	wconfig = get_wheel_config("track_standard_left")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/right/New()
	..()
	wconfig = get_wheel_config("track_standard_right")
	load_config(wconfig)

// MT-LB tracks
/obj/structure/vehicleparts/movement/tracks/mtlb/left_front/New()
	..()
	wconfig = get_wheel_config("mtlb_track_left_front")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/mtlb/right_front/New()
	..()
	wconfig = get_wheel_config("mtlb_track_right_front")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/mtlb/left_back/New()
	..()
	wconfig = get_wheel_config("mtlb_track_left_back")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/mtlb/right_back/New()
	..()
	wconfig = get_wheel_config("mtlb_track_right_back")
	load_config(wconfig)

// BMD-2 tracks (new 96x96 variant)
/obj/structure/vehicleparts/movement/tracks/bmd2new/left_front/New()
	..()
	wconfig = get_wheel_config("bmd2_track_left_front")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/bmd2new/right_front/New()
	..()
	wconfig = get_wheel_config("bmd2_track_right_front")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/bmd2new/left_back/New()
	..()
	wconfig = get_wheel_config("bmd2_track_left_back")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/bmd2new/right_back/New()
	..()
	wconfig = get_wheel_config("bmd2_track_right_back")
	load_config(wconfig)

// Bradley tracks
/obj/structure/vehicleparts/movement/tracks/bradley/left_front/New()
	..()
	wconfig = get_wheel_config("bradley_track_left_front")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/bradley/right_front/New()
	..()
	wconfig = get_wheel_config("bradley_track_right_front")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/bradley/left_back/New()
	..()
	wconfig = get_wheel_config("bradley_track_left_back")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/bradley/right_back/New()
	..()
	wconfig = get_wheel_config("bradley_track_right_back")
	load_config(wconfig)

// IS-3 tracks (96x96 variant)
/obj/structure/vehicleparts/movement/tracks/is3/left_front/New()
	..()
	wconfig = get_wheel_config("is3_track_left_front")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/is3/right_front/New()
	..()
	wconfig = get_wheel_config("is3_track_right_front")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/is3/left_back/New()
	..()
	wconfig = get_wheel_config("is3_track_left_back")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/is3/right_back/New()
	..()
	wconfig = get_wheel_config("is3_track_right_back")
	load_config(wconfig)

// Additional type stubs for IS-2, T-34, Char-B1, M41, etc. follow same pattern
/obj/structure/vehicleparts/movement/tracks/is2/left_front/New()
	..()
	wconfig = get_wheel_config("is2_track_left_front")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/is2/right_front/New()
	..()
	wconfig = get_wheel_config("is2_track_right_front")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/is2/left_back/New()
	..()
	wconfig = get_wheel_config("is2_track_left_back")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/is2/right_back/New()
	..()
	wconfig = get_wheel_config("is2_track_right_back")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/t34/left_front/New()
	..()
	wconfig = get_wheel_config("t34_track_left_front")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/t34/right_front/New()
	..()
	wconfig = get_wheel_config("t34_track_right_front")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/t34/left_back/New()
	..()
	wconfig = get_wheel_config("t34_track_left_back")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/t34/right_back/New()
	..()
	wconfig = get_wheel_config("t34_track_right_back")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/char1/left_front/New()
	..()
	wconfig = get_wheel_config("char1_track_left_front")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/char1/right_front/New()
	..()
	wconfig = get_wheel_config("char1_track_right_front")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/char1/left_back/New()
	..()
	wconfig = get_wheel_config("char1_track_left_back")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/char1/right_back/New()
	..()
	wconfig = get_wheel_config("char1_track_right_back")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/m41/left_front/New()
	..()
	wconfig = get_wheel_config("m41_track_left_front")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/m41/right_front/New()
	..()
	wconfig = get_wheel_config("m41_track_right_front")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/m41/left_back/New()
	..()
	wconfig = get_wheel_config("m41_track_left_back")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/m41/right_back/New()
	..()
	wconfig = get_wheel_config("m41_track_right_back")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/hago/left/New()
	..()
	wconfig = get_wheel_config("hago_track_left_front")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/hago/left/reversed/New()
	..()
	wconfig = get_wheel_config("hago_track_left_back")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/hago/right/New()
	..()
	wconfig = get_wheel_config("hago_track_right_front")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/hago/right/reversed/New()
	..()
	wconfig = get_wheel_config("hago_track_right_back")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/m113/left/New()
	..()
	wconfig = get_wheel_config("m113_track_left_front")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/m113/left/reversed/New()
	..()
	wconfig = get_wheel_config("m113_track_left_back")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/m113/right/New()
	..()
	wconfig = get_wheel_config("m113_track_right_front")
	load_config(wconfig)

/obj/structure/vehicleparts/movement/tracks/m113/right/reversed/New()
	..()
	wconfig = get_wheel_config("m113_track_right_back")
	load_config(wconfig)
