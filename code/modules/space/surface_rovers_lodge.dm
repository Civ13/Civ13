// ============================================================
// The Lodge: a long-range sealed rover
// ------------------------------------------------------------
// A sealed rover (surface_rovers.dm) five frames long: a drive bay, two rows
// of cabin with a door on each side, and an open bed behind it with an oxygen
// tank, a water tank and a haul tank for whatever the crew wants moved. The
// bed is outside the cabin. The oxygen tank tops the cabin's reserve up, so
// it stays out for days where the sealed rover has hours.
//
// It is built at a rover assembly bay, or unfolded from a packed kit that
// flies in a lander's hold.
// ============================================================

#define LODGE_MODEL "Lodge rover"
#define LODGE_SIZE 5
#define LODGE_KIT_TIME 150

/obj/structure/vehicleparts/axis/car/rover_sealed/lodge
	name = "Lodge rover"
	desc = "The drive axis of a Lodge, a long-range rover with a living cabin."
	speedlist = alist(1=8,2=6,3=5)
	turntimer = 11
	body_make = "lodge"

// The bed and the front drive bonnet are outside the cabin; the two passenger rows are cabin.
/obj/structure/vehicleparts/axis/car/rover_sealed/lodge/cabin_frame(obj/structure/vehicleparts/frame/F)
	return ..()

/// Returns the oxygen tanks strapped to its bed.
/obj/structure/vehicleparts/axis/car/rover_sealed/lodge/proc/oxygen_tanks()
	. = list()
	for (var/obj/structure/vehicleparts/frame/F in components)
		for (var/obj/structure/bulk_tank/T in storey_contents(get_turf(F), src))
			if (T.holds == "oxygen" && !QDELETED(T))
				. += T

/obj/structure/vehicleparts/axis/car/rover_sealed/lodge/service_o2_available()
	. = ..()
	for (var/obj/structure/bulk_tank/T in oxygen_tanks())
		. += T.level()

/obj/structure/vehicleparts/axis/car/rover_sealed/lodge/service_o2_spend(amount)
	. = ..()
	var/left = amount - .
	if (left > 0)
		for (var/obj/structure/bulk_tank/T in oxygen_tanks())
			var/got = T.draw(left)
			. += got
			left -= got
			if (left <= 0)
				break

/obj/structure/vehicleparts/axis/car/rover_sealed/lodge/cabin_step(seconds, occupants)
	var/need = reserve_cap() - oxygen_reserve
	var/dt = habitat_clamp(seconds, 0, HABITAT_MAX_STEP_SECONDS)
	if (cabin_power && need > 0 && battery_charge() >= cabin_min_charge(dt))
		for (var/obj/structure/bulk_tank/T in oxygen_tanks())
			var/got = T.draw(need)
			oxygen_reserve += got
			need -= got
			if (need <= 0)
				break
	return ..()

// ---------------------------------------------------------------- template

/obj/structure/vehicleparts/frame/car/wyoming/rbc/rover/lodge
	w_right = list("c_window",FALSE,TRUE,5,4,FALSE,FALSE)
	w_front = list("",FALSE,FALSE,0,0,FALSE,FALSE)
/obj/structure/vehicleparts/frame/car/wyoming/lbc/rover/lodge
	w_left = list("c_window",FALSE,TRUE,5,4,FALSE,FALSE)
	w_front = list("",FALSE,FALSE,0,0,FALSE,FALSE)

/obj/effects/premadevehicles/rover/lodge
	name = "Lodge rover"
	icon_state = "5x5"
	custom_color = "#d8d0bc"
	axis = /obj/structure/vehicleparts/axis/car/rover_sealed/lodge
	tocreate = list(
	"1,1" = list(/obj/item/weapon/reagent_containers/glass/barrel/fueltank/rover_battery/charged, /obj/structure/vehicleparts/movement, /obj/structure/vehicleparts/frame/car/wyoming/rf),
	"2,1" = list(/obj/structure/vehicleparts/frame/car/wyoming/lf, /obj/structure/engine/internal/electric_drive, /obj/structure/vehicleparts/movement),
	"1,2" = list(/obj/structure/vehicleparts/frame/car/wyoming/rfc, /obj/structure/bed/chair/carseat/right),
	"2,2" = list(/obj/structure/vehicleparts/frame/car/wyoming/lfc/rover, /obj/structure/bed/chair/drivers/car),
	"1,3" = list(/obj/structure/vehicleparts/frame/car/wyoming/rbc/rover/lodge, /obj/structure/rover_cabin_panel),
	"2,3" = list(/obj/structure/vehicleparts/frame/car/wyoming/lbc/rover/lodge, /obj/structure/bed/chair/carseat/left),
	"1,4" = list(/obj/structure/vehicleparts/frame/car/wyoming/rbc, /obj/structure/bulk_tank/rover/oxygen),
	"2,4" = list(/obj/structure/vehicleparts/frame/car/wyoming/lbc, /obj/structure/bulk_tank/rover/water),
	"1,5" = list(/obj/structure/vehicleparts/frame/car/wyoming/rb, /obj/structure/bulk_tank/rover, /obj/structure/vehicleparts/movement/reversed),
	"2,5" = list(/obj/structure/vehicleparts/frame/car/wyoming/lb, /obj/structure/vehicleparts/movement/reversed),
	)

// ---------------------------------------------------------------- the packed kit

/obj/item/rover_kit
	name = "packed Lodge rover"
	desc = "A Lodge rover folded into its shipping frame, with a charged battery. Use it to unfold the rover on five by five tiles of clear ground to the northeast of you."
	icon = 'icons/obj/lander_gear.dmi' // tests/sprites/create_lander_gear.py
	icon_state = "rover_kit"
	pixel_x = -16
	w_class = ITEM_SIZE_HUGE

/obj/item/rover_kit/attack_self(mob/living/human/user)
	if (!istype(user) || !isturf(user.loc))
		return
	var/turf/T = user.loc
	var/obj/structure/car_workshop/rover_bay/bay = car_workshop_prototype(/obj/structure/car_workshop/rover_bay)
	if (!unfold_clear(T, bay))
		to_chat(user, SPAN_WARNING("The rover needs five by five tiles of clear, flat ground to the northeast of you."))
		return
	user.visible_message(SPAN_NOTICE("[user] starts unfolding \the [src]."), SPAN_NOTICE("You start unfolding the rover..."))
	if (!do_after(user, LODGE_KIT_TIME, src) || QDELETED(src) || user.loc != T)
		return
	if (unfold(T))
		var/keyless = istype(map, /obj/map_metadata/nomads/barren/landing_party)
		to_chat(user, SPAN_NOTICE(keyless ? "The rover's wheels drop and lock." : "The rover's wheels drop and lock. Its keys are at your feet."))
		qdel(src)
	else
		to_chat(user, SPAN_WARNING("Something is in the way of the rover."))

/// Returns TRUE when the ground northeast of T is clear and passable for the rover.
/obj/item/rover_kit/proc/unfold_clear(turf/T, obj/structure/car_workshop/rover_bay/bay)
	for (var/dx in 1 to LODGE_SIZE)
		for (var/dy in 1 to LODGE_SIZE)
			var/turf/G = locate(T.x + dx, T.y + dy, T.z)
			if (!G || !bay.bay_floor(G))
				return FALSE
			if (dx < LODGE_SIZE)
				var/turf/east = locate(G.x + 1, G.y, G.z)
				if (east && abs(terrain_step_levels(G, east)) >= 3)
					return FALSE
			if (dy < LODGE_SIZE)
				var/turf/north = locate(G.x, G.y + 1, G.z)
				if (north && abs(terrain_step_levels(G, north)) >= 3)
					return FALSE
			for (var/atom/movable/M in storey_contents(G, src))
				if (M.simulated && (M.density || M.anchored || isliving(M)))
					return FALSE
	return TRUE

/// Puts the rover together on the ground northeast of T. Returns its axis, or null when it does not fit.
/obj/item/rover_kit/proc/unfold(turf/T)
	// The bay that knows how to put a rover together stands here for a moment, stocked for this one.
	var/obj/structure/car_workshop/rover_bay/bay = new(T)
	if (!unfold_clear(T, bay))
		qdel(bay)
		return null
	bay.stock += bay.costs(LODGE_MODEL)
	. = bay.complete_assembly(LODGE_MODEL)
	qdel(bay)

#undef LODGE_MODEL
#undef LODGE_SIZE
#undef LODGE_KIT_TIME
