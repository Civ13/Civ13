// Electric room heating and air conditioning (Val 2026-12-14: "Electrical
// heating as well as air conditioning.")
//
// Older electric heat already in the game: the smart heater warms the people
// near it (smart_home_sensors.dm), the postwar air conditioner cools the air
// people feel near it (postwar_home.dm), the ground-source heat pump holds a
// ground-floor room at 21 C (ground_heat.dm) and the air handler heats or
// cools rooms through ducts (hvac_ducts.dm). The units here warm or cool the
// whole room they stand in, on any floor, from the cable grid:
// - electric heater (electricity): a bar fire with glowing elements. Heat only.
// - oil-filled radiator (assembly line): a bigger, steadier heater on castors.
// - storage heater (automation): fixed to a wall, it charges its bricks from
//   the grid between dusk and morning, then gives the heat out through the
//   day without drawing any power.
// - window air conditioner (automation): set in an outside wall or window, it
//   pumps the room's heat out of doors. Cooling only. It runs on AC; on a DC
//   grid it needs a plug-in adapter (power_current.dm).
// - split heat pump (power electronics): a wall unit indoors joined by its
//   refrigerant line to an outdoor unit within ROOM_CLIMATE_LINE tiles. It
//   heats or cools, and heats less as the outside air gets very cold. One
//   outdoor unit serves up to ROOM_CLIMATE_SPLIT_INDOOR wall units.
// - room thermostat (assembly line): a dial on the wall that sets the
//   temperature the units in its room heat or cool towards (default
//   ROOM_CLIMATE_TARGET). Without one, each room is held at 21 C.
// The heat units can be paired at a smart hub as heaters, so a smart
// thermostat routine switches them too.
//
// A unit in use is processed every 2 seconds: it draws its power then and
// marks its room for a new survey when it starts or stops. The room survey
// (building_room_survey calls building_room_climate_survey) adds up what the
// units on each storey can do, and get_temp applies it
// (room_climate_temperature) after the heat pump and the air ducts. One unit
// serves its listed number of tiles of a well-insulated room; a draughty or
// poorly built room needs more of them.
// Sprites by Fable (icons/obj/room_climate.dmi, tests/sprites/create_room_climate.py).

#define ROOM_CLIMATE_TARGET 21 // C, without a room thermostat
#define ROOM_CLIMATE_SET_MIN 10
#define ROOM_CLIMATE_SET_MAX 30
#define ROOM_CLIMATE_LINE 8 // tiles of refrigerant line from a wall unit to its outdoor unit
#define ROOM_CLIMATE_SPLIT_INDOOR 2 // wall units one outdoor unit serves
#define ROOM_CLIMATE_STORE_MAX 1200 // storage heater charge, in 2 second process ticks of heat
#define ROOM_CLIMATE_STORE_GAIN 2 // charge per tick while charging

/datum/building_room
	/// What the room's electric heaters and air conditioners do, "storey" = list(heating draw, cooling draw, target C); null when none.
	var/list/climate_draws = null

// ---------------------------------------------------------------- shared base

/obj/structure/room_climate
	name = "room climate unit"
	icon = 'icons/obj/room_climate.dmi'
	anchored = TRUE
	density = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	powerneeded = 2
	var/base_state = ""
	/// Switched on by hand. Saved.
	var/on = FALSE
	/// Tiles of a well-insulated room the unit heats or cools fully.
	var/heat_tiles = 0
	var/cool_tiles = 0
	var/tmp/running = FALSE

/obj/structure/room_climate/persistence_runtime_var(key)
	return key == "running" || ..()

/obj/structure/room_climate/New()
	..()
	update_icon()
	if (on)
		processing_objects |= src

/obj/structure/room_climate/after_load()
	. = ..()
	if (on)
		processing_objects |= src

/obj/structure/room_climate/Destroy()
	processing_objects -= src
	release_power()
	power_point_unlink_source()
	if (running)
		running = FALSE
		climate_room_changed()
	return ..()

/obj/structure/room_climate/update_icon()
	icon_state = running ? "[base_state]_on" : base_state

/// Releases the power the unit was drawing.
/obj/structure/room_climate/proc/release_power()
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)

/// Makes the room the unit stands in count its heating and cooling again.
/obj/structure/room_climate/proc/climate_room_changed()
	ground_heat_room_changed(get_turf(src))

/// TRUE when the unit works this tick. Draws its power.
/obj/structure/room_climate/proc/unit_works()
	if (!anchored || !isturf(loc))
		release_power()
		return FALSE
	return draw_cable_power()

/// Tiles of room the unit heats fully right now, 0 when it is not heating.
/obj/structure/room_climate/proc/heat_capacity()
	return running ? heat_tiles : 0

/// Tiles of room the unit cools fully right now, 0 when it is not cooling.
/obj/structure/room_climate/proc/cool_capacity()
	return running ? cool_tiles : 0

/obj/structure/room_climate/process()
	if (!on)
		release_power()
		set_running(FALSE)
		return PROCESS_KILL
	set_running(unit_works())

/// Sets whether the unit is working, and tells its room when that changes.
/obj/structure/room_climate/proc/set_running(now)
	now = !!now
	if (now == running)
		return
	running = now
	update_icon()
	climate_room_changed()

/obj/structure/room_climate/MouseDrop_T(atom/movable/O, mob/living/human/H)
	if (istype(O, /obj/structure/cable))
		civ_attach_cable(O, H)
		return
	return ..()

/obj/structure/room_climate/attack_hand(mob/living/human/user)
	if (!istype(user) || user.stat != CONSCIOUS || !within_reach(user, src))
		return ..()
	on = !on
	to_chat(user, "You switch \the [src] [on ? "on" : "off"].")
	if (on)
		processing_objects |= src
	process()

/obj/structure/room_climate/attackby(obj/item/W, mob/living/user)
	if (is_tool(W, TOOL_WRENCH) && user.a_intent != I_HARM)
		if (timed_toggle_anchor(user))
			if (!anchored)
				power_point_unlink_source()
			process()
			climate_room_changed()
		return TRUE
	return ..()

/obj/structure/room_climate/examine(mob/user)
	..()
	to_chat(user, climate_status())

/// One line on what the unit is doing, for examine.
/obj/structure/room_climate/proc/climate_status()
	if (!anchored)
		return "It needs fastening down with a wrench."
	if (!on)
		return "It is switched off."
	return running ? "It is running." : "It is switched on but has no power. Drag an adjacent laid cable onto it, or set it near a wall outlet."

// ---------------------------------------------------------------- electric heater

/obj/structure/room_climate/electric_heater
	name = "electric heater"
	desc = "A bar fire: two wire elements in front of a polished copper reflector. Switched on, the elements glow and warm the room it stands in, about twelve tiles of a well-built room. It runs on electricity: drag an adjacent laid cable onto it, or set it near a wall outlet."
	icon_state = "electric_heater"
	base_state = "electric_heater"
	powerneeded = 2
	heat_tiles = 12

/obj/structure/room_climate/electric_heater/smart_kind()
	return "heater"

/obj/structure/room_climate/electric_heater/climate_status()
	if (running)
		return "Its elements glow red."
	return ..()

// ---------------------------------------------------------------- oil-filled radiator

/obj/structure/room_climate/oil_radiator
	name = "oil-filled radiator"
	desc = "A ribbed steel radiator on castors, filled with oil that an electric element keeps hot. It warms the room it stands in more steadily than a bar fire, about sixteen tiles of a well-built room. It runs on electricity: drag an adjacent laid cable onto it, or set it near a wall outlet."
	icon_state = "oil_radiator"
	base_state = "oil_radiator"
	powerneeded = 2
	heat_tiles = 16

/obj/structure/room_climate/oil_radiator/smart_kind()
	return "heater"

/obj/structure/room_climate/oil_radiator/climate_status()
	if (running)
		return "It is hot to the touch."
	return ..()

// ---------------------------------------------------------------- storage heater

/obj/structure/room_climate/storage_heater
	name = "storage heater"
	desc = "A steel cabinet full of heavy bricks, fixed to a wall. Between dusk and morning it draws power to heat the bricks, and through the day it gives that heat out to the room without drawing any. Full, it keeps about twenty tiles of a well-built room warm until the afternoon. It runs on electricity: drag an adjacent laid cable onto it, or set it near a wall outlet."
	icon_state = "storage_heater"
	base_state = "storage_heater"
	powerneeded = 4
	heat_tiles = 20
	wall_mountable = TRUE
	wall_fixture = TRUE
	/// Stored heat, in process ticks of warmth. Saved.
	var/charge = 0
	var/tmp/charging = FALSE

/obj/structure/room_climate/storage_heater/persistence_runtime_var(key)
	return key == "charging" || ..()

/obj/structure/room_climate/storage_heater/verb/fix_to_wall()
	set name = "Fix to Wall"
	set category = null
	set src in view(1)
	wall_mount_toggle(usr)

/obj/structure/room_climate/storage_heater/smart_kind()
	return "heater"

/obj/structure/room_climate/storage_heater/update_icon()
	if (charging)
		icon_state = "[base_state]_charging"
	else
		icon_state = running ? "[base_state]_on" : base_state

/// TRUE between dusk and morning, when a storage heater charges.
/proc/room_climate_charging_hours()
	return time_of_day in list("Evening", "Night", "Dark Night", "Early Morning")

/obj/structure/room_climate/storage_heater/unit_works()
	var/was_charging = charging
	charging = FALSE
	if (anchored && isturf(loc) && room_climate_charging_hours() && charge < ROOM_CLIMATE_STORE_MAX)
		charging = draw_cable_power()
	else
		release_power()
	if (charging)
		charge = min(ROOM_CLIMATE_STORE_MAX, charge + ROOM_CLIMATE_STORE_GAIN)
	if (charging != was_charging)
		update_icon()
	if (!anchored || charge <= 0)
		return FALSE
	charge = max(0, charge - 1)
	return TRUE

/obj/structure/room_climate/storage_heater/process()
	if (!on && charging)
		charging = FALSE
		update_icon()
	return ..()

/obj/structure/room_climate/storage_heater/climate_status()
	var/full = round(100 * charge / ROOM_CLIMATE_STORE_MAX)
	if (!anchored)
		return "It needs fastening down with a wrench."
	if (!on)
		return "It is switched off. Its bricks are [full]% charged."
	if (charging)
		return "It is charging: its bricks are [full]% charged."
	if (running)
		return "It is giving out heat: its bricks are [full]% charged."
	return room_climate_charging_hours() ? "It has no power to charge from. Drag an adjacent laid cable onto it, or set it near a wall outlet." : "Its bricks are cold. It charges again from dusk."

// ---------------------------------------------------------------- window air conditioner

/obj/structure/room_climate/window_ac
	name = "window air conditioner"
	desc = "A boxed refrigerating unit that sits in an outside wall or window: it draws the room's warm air over its cold coil and blows the heat out of doors. It cools about twenty tiles of a well-built room. Fix it to an outside wall or window with a hammer. It runs on AC electricity: drag an adjacent laid cable onto it, or set it near a wall outlet."
	icon_state = "window_ac"
	base_state = "window_ac"
	powerneeded = 4
	cool_tiles = 20
	power_current_need = POWER_AC
	wall_mountable = TRUE
	wall_fixture = TRUE

/obj/structure/room_climate/window_ac/verb/fix_to_wall()
	set name = "Fix to Wall"
	set category = null
	set src in view(1)
	wall_mount_toggle(usr)

/// TRUE when the tile on side of T bounds the room (a wall or window) on storey and open air lies beyond it.
/proc/room_climate_vents_outside(turf/T, side, storey = 0)
	if (!T || !side)
		return FALSE
	var/turf/W = get_step(T, side)
	if (!W || !home_turf_bounds_room(W, storey))
		return FALSE
	var/turf/O = get_step(W, side)
	return O && !O.density && !home_turf_inside(O)

/obj/structure/room_climate/window_ac/wall_mount_find_side(preferred = 0)
	var/turf/here = get_turf(src)
	if (!here)
		return 0
	var/list/sides = list(NORTH, SOUTH, EAST, WEST)
	if (preferred in sides)
		sides -= preferred
		sides.Insert(1, preferred)
	for (var/side in sides)
		if (room_climate_vents_outside(here, side, storey_fitting))
			return side
	return 0

/obj/structure/room_climate/window_ac/wall_mount_refusal(side)
	if (!isturf(loc))
		return "\The [src] has to stand on the ground first."
	if (!side || !room_climate_vents_outside(loc, side, storey_fitting))
		return "\The [src] has to sit in an outside wall or window, with open air beyond it."
	for (var/obj/structure/S in storey_contents(loc, src))
		if (S != src && S.wall_mount_dir == side)
			return "\The [S] is already fixed to that wall."
	return null

/obj/structure/room_climate/window_ac/unit_works()
	if (!wall_mount_dir || !room_climate_vents_outside(get_turf(src), wall_mount_dir, storey_fitting))
		release_power()
		return FALSE
	return ..()

/obj/structure/room_climate/window_ac/climate_status()
	if (!wall_mount_dir)
		return "It has to sit in an outside wall or window: fix it to one with a hammer."
	if (!room_climate_vents_outside(get_turf(src), wall_mount_dir, storey_fitting))
		return "There is no open air behind it to blow the heat into."
	if (running)
		return "It hums, blowing cold air."
	return ..()

// ---------------------------------------------------------------- split heat pump

/obj/structure/room_climate/split_indoor
	name = "split heat pump wall unit"
	desc = "The indoor half of a split heat pump: a slim wall unit joined by a refrigerant line to an outdoor unit up to eight tiles away. It heats or cools about thirty tiles of a well-built room, and heats less when the outside air is far below freezing. Click it to switch it on or off, Alt-click to change its mode. It runs on electricity: drag an adjacent laid cable onto it, or set it near a wall outlet."
	icon_state = "split_indoor"
	base_state = "split_indoor"
	powerneeded = 3
	heat_tiles = 30
	cool_tiles = 30
	wall_mountable = TRUE
	wall_fixture = TRUE
	/// "auto", "heat" or "cool". Saved.
	var/mode = "auto"
	var/tmp/heat_factor = 1
	var/tmp/obj/structure/split_outdoor_unit/outdoor = null

/obj/structure/room_climate/split_indoor/persistence_runtime_var(key)
	return key == "heat_factor" || key == "outdoor" || ..()

/obj/structure/room_climate/split_indoor/verb/fix_to_wall()
	set name = "Fix to Wall"
	set category = null
	set src in view(1)
	wall_mount_toggle(usr)

/obj/structure/room_climate/split_indoor/Destroy()
	drop_outdoor()
	return ..()

/// Lets go of the outdoor unit it was using.
/obj/structure/room_climate/split_indoor/proc/drop_outdoor()
	if (outdoor)
		outdoor.release(src)
	outdoor = null

/obj/structure/room_climate/split_indoor/unit_works()
	var/obj/structure/split_outdoor_unit/O = find_outdoor()
	if (O != outdoor)
		drop_outdoor()
		outdoor = O
	if (!outdoor || !..())
		drop_outdoor()
		return FALSE
	heat_factor = outdoor.heating_factor()
	outdoor.set_working(src, TRUE)
	return TRUE

/obj/structure/room_climate/split_indoor/process()
	. = ..()
	if (!running)
		drop_outdoor()

/// The outdoor unit within reach of the line that will serve this wall unit, or null.
/obj/structure/room_climate/split_indoor/proc/find_outdoor()
	if (!anchored || !isturf(loc))
		return null
	if (outdoor && !QDELETED(outdoor) && outdoor.can_serve(src))
		return outdoor
	for (var/obj/structure/split_outdoor_unit/O in range(ROOM_CLIMATE_LINE, src))
		if (O.can_serve(src))
			return O
	return null

/obj/structure/room_climate/split_indoor/heat_capacity()
	return (running && (mode == "auto" || mode == "heat")) ? heat_tiles * heat_factor : 0

/obj/structure/room_climate/split_indoor/cool_capacity()
	return (running && (mode == "auto" || mode == "cool")) ? cool_tiles : 0

/obj/structure/room_climate/split_indoor/AltClick(mob/living/user)
	if (!within_reach(user, src) || !ishuman(user) || user.stat)
		return ..()
	var/list/modes = list("auto", "heat", "cool")
	var/i = modes.Find(mode)
	mode = modes[(i % modes.len) + 1]
	to_chat(user, SPAN_NOTICE("You set \the [src] to [mode == "auto" ? "heat or cool" : mode]."))
	climate_room_changed()

/obj/structure/room_climate/split_indoor/climate_status()
	var/mode_text = mode == "auto" ? "heat or cool" : mode
	if (!anchored)
		return "It needs fastening down with a wrench."
	if (!on)
		return "It is switched off, set to [mode_text]."
	if (!find_outdoor())
		return "It is set to [mode_text], but no working outdoor unit is within [ROOM_CLIMATE_LINE] tiles. Set one up outdoors."
	if (running)
		if (mode != "cool" && heat_factor < 1)
			return heat_factor > 0 ? "It is set to [mode_text]. The outside air is so cold that it heats only weakly." : "It is set to [mode_text]. The outside air is too cold for it to draw any heat from."
		return "It is running, set to [mode_text]."
	return ..()

/obj/structure/split_outdoor_unit
	name = "split heat pump outdoor unit"
	desc = "The outdoor half of a split heat pump: a fan and coil in a louvred steel case. It has to stand in the open air, within eight tiles of the wall units it serves, and serves up to two of them. They power it."
	icon = 'icons/obj/room_climate.dmi'
	icon_state = "split_outdoor"
	anchored = TRUE
	density = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/tmp/list/indoor = null

/obj/structure/split_outdoor_unit/persistence_runtime_var(key)
	return key == "indoor" || ..()

/obj/structure/split_outdoor_unit/Destroy()
	for (var/obj/structure/room_climate/split_indoor/I in indoor)
		if (I.outdoor == src)
			I.outdoor = null
			I.process()
	indoor = null
	return ..()

/// TRUE when the unit stands fastened in the open air.
/obj/structure/split_outdoor_unit/proc/outdoors()
	return anchored && isturf(loc) && !home_turf_inside(loc)

/// TRUE when the unit can serve wall unit I: outdoors, in reach of the line and not already serving its share.
/obj/structure/split_outdoor_unit/proc/can_serve(obj/structure/room_climate/split_indoor/I)
	if (!outdoors() || !I || I.z != z || get_dist(src, I) > ROOM_CLIMATE_LINE)
		return FALSE
	if (indoor)
		for (var/obj/structure/room_climate/split_indoor/old in indoor)
			if (QDELETED(old) || old.outdoor != src)
				indoor -= old
	return (I in indoor) || LAZYLEN(indoor) < ROOM_CLIMATE_SPLIT_INDOOR

/// Marks wall unit I as working through this unit, and spins the fan.
/obj/structure/split_outdoor_unit/proc/set_working(obj/structure/room_climate/split_indoor/I, working)
	if (working)
		LAZYINITLIST(indoor)
		indoor |= I
	else if (indoor)
		indoor -= I
	var/want = LAZYLEN(indoor) ? "split_outdoor_on" : "split_outdoor"
	if (icon_state != want)
		icon_state = want

/// Stops serving wall unit I.
/obj/structure/split_outdoor_unit/proc/release(obj/structure/room_climate/split_indoor/I)
	set_working(I, FALSE)

/// How much of its heating a wall unit gets from the outside air: 1 down to 0 C, 0.5 at -15 C, none at -25 C or colder.
/obj/structure/split_outdoor_unit/proc/heating_factor()
	var/area/A = get_area(src)
	if (!A)
		return 1
	var/outside = outdoor_air_temperature(src, A) - elevation_temperature_drop(src)
	if (outside >= 0)
		return 1
	if (outside >= -15)
		return 1 - (0.5 * -outside / 15)
	if (outside > -25)
		return 0.5 * (outside + 25) / 10
	return 0

/obj/structure/split_outdoor_unit/attackby(obj/item/W, mob/living/user)
	if (is_tool(W, TOOL_WRENCH) && user.a_intent != I_HARM)
		if (timed_toggle_anchor(user))
			for (var/obj/structure/room_climate/split_indoor/I in indoor)
				I.process()
		return TRUE
	return ..()

/obj/structure/split_outdoor_unit/examine(mob/user)
	..()
	if (!anchored)
		to_chat(user, "It needs fastening down with a wrench.")
	else if (!outdoors())
		to_chat(user, SPAN_WARNING("It has to stand outdoors, in the open air."))
	else
		to_chat(user, LAZYLEN(indoor) ? "Its fan turns, serving [LAZYLEN(indoor)] wall unit\s." : "It is idle. Wall units within [ROOM_CLIMATE_LINE] tiles switch it on.")

// ---------------------------------------------------------------- room thermostat

/obj/structure/room_thermostat
	name = "room thermostat"
	desc = "A round dial on the wall with a coiled bimetal strip behind it. The electric heaters, air conditioners and heat pump wall units in its room heat or cool towards the temperature set on it. Click it to set the temperature."
	icon = 'icons/obj/room_climate.dmi'
	icon_state = "room_thermostat"
	anchored = TRUE
	density = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	wall_mountable = TRUE
	wall_fixture = TRUE
	/// The temperature the room's units work towards, in C. Saved.
	var/setting = ROOM_CLIMATE_TARGET

/obj/structure/room_thermostat/verb/fix_to_wall()
	set name = "Fix to Wall"
	set category = null
	set src in view(1)
	wall_mount_toggle(usr)

/obj/structure/room_thermostat/attack_hand(mob/living/human/user)
	if (!istype(user) || user.stat != CONSCIOUS || !within_reach(user, src))
		return ..()
	var/wanted = player_input(user, "Set the room to how many degrees C? ([ROOM_CLIMATE_SET_MIN] to [ROOM_CLIMATE_SET_MAX])", "Room thermostat", setting, "num", null, TRUE)
	if (isnull(wanted) || QDELETED(src) || !within_reach(user, src))
		return
	setting = clamp(round(wanted), ROOM_CLIMATE_SET_MIN, ROOM_CLIMATE_SET_MAX)
	to_chat(user, "You turn \the [src] to [setting] C.")
	ground_heat_room_changed(get_turf(src))

/obj/structure/room_thermostat/attackby(obj/item/W, mob/living/user)
	if (is_tool(W, TOOL_WRENCH) && user.a_intent != I_HARM)
		if (timed_toggle_anchor(user))
			ground_heat_room_changed(get_turf(src))
		return TRUE
	return ..()

/obj/structure/room_thermostat/examine(mob/user)
	..()
	to_chat(user, "It is set to [setting] C. The room is at about [round(get_temp(src))] C.")

// ---------------------------------------------------------------- rooms

/// Adds up what the electric heaters and air conditioners in R can do, storey by storey, and the thermostat setting on each.
/proc/building_room_climate_survey(datum/building_room/R)
	if (!R)
		return
	R.climate_draws = null
	if (!length(R.turfs))
		return
	var/list/heat = list()
	var/list/cool = list()
	var/list/target = list()
	for (var/turf/T in R.turfs)
		for (var/obj/structure/S in T) // any storey: counted per storey below
			if (istype(S, /obj/structure/room_climate))
				var/obj/structure/room_climate/U = S
				if (!U.running)
					continue
				var/key = "[U.storey_fitting]"
				var/h = U.heat_capacity()
				var/c = U.cool_capacity()
				if (h)
					heat[key] = (heat[key] || 0) + h
				if (c)
					cool[key] = (cool[key] || 0) + c
			else if (istype(S, /obj/structure/room_thermostat) && S.anchored)
				var/obj/structure/room_thermostat/RT = S
				target["[RT.storey_fitting]"] = RT.setting
	if (!heat.len && !cool.len)
		return
	var/insulation = max(0.25, R.effective_insulation())
	R.climate_draws = list()
	for (var/key in (heat | cool))
		var/level = text2num(key)
		var/size = 0
		if (!level)
			size = R.turfs.len
		else
			for (var/turf/T in R.turfs)
				if (loft_at(T, level))
					size++
		size = max(1, size)
		var/h = heat[key] || 0
		var/c = cool[key] || 0
		R.climate_draws[key] = list(h ? min(1, h * insulation / size) : 0, c ? min(1, c * insulation / size) : 0, target[key] || ROOM_CLIMATE_TARGET)

/// Returns temp moved by the electric heaters and air conditioners in room R on storey.
/proc/room_climate_temperature(datum/building_room/R, temp, storey = 0)
	if (!R || !R.climate_draws)
		return temp
	var/list/draws = R.climate_draws["[storey]"]
	if (!draws)
		return temp
	var/want = draws[3]
	if (draws[1] && temp < want)
		temp += (want - temp) * draws[1]
	else if (draws[2] && temp > want)
		temp -= (temp - want) * draws[2]
	return round(temp, 1)

/// A few words on R's electric heaters and air conditioners, for Judge This Room, or "".
/proc/building_room_climate_text(datum/building_room/R)
	if (!R || !R.climate_draws)
		return ""
	var/list/draws = R.climate_draws["0"]
	if (!draws)
		return ""
	var/most = max(draws[1], draws[2])
	if (most >= 1)
		return " Its electric heating and cooling hold it at [draws[3]] C."
	return " Its electric heating and cooling are too small for it to hold it at [draws[3]] C."

#undef ROOM_CLIMATE_TARGET
#undef ROOM_CLIMATE_SET_MIN
#undef ROOM_CLIMATE_SET_MAX
#undef ROOM_CLIMATE_LINE
#undef ROOM_CLIMATE_SPLIT_INDOOR
#undef ROOM_CLIMATE_STORE_MAX
#undef ROOM_CLIMATE_STORE_GAIN
