// ============================================================
// Surface rovers (space settlement phase 5)
// ------------------------------------------------------------
// Rovers are ordinary modular vehicles built at a rover assembly bay (a
// car workshop with its own models). Combustion engines need air to burn,
// so on barren ground only the rover's electric drive starts; it runs on
// the charge in its battery pack, topped up at a cabled rover charger.
//
// The sealed rover's cabin is one habitat ledger (habitat_ledger.dm) kept
// as plain numbers on its axis. Everyone on the rover's frame tiles shares
// it; an open door is a breach. While the battery has charge the cabin
// panel tops oxygen up from its reserve (refilled from suit air tanks),
// scrubs CO2 and heats. The open rover carries a cargo bed and no air.
// Trailers (cargo_trailer) hitch to a rover or car and follow behind it.
// Reuses existing vehicle parts and sprites; no new art.
// ============================================================

#define ROVER_CABIN_C 20
#define ROVER_OXYGEN_KPA 21
#define ROVER_INERT_KPA 79
#define ROVER_CO2_TARGET_KPA 0.4
// Buffer gas (kPa-tiles/s) a sealed powered rover filters back in after closing its doors.
#define ROVER_INERT_REPRESS_RATE 8
// Battery charge the cabin panel uses per second while it works.
#define ROVER_CABIN_CHARGE_PER_SECOND 0.01
#define ROVER_BATTERY_UNITS 450
#define ROVER_CHARGE_PER_USE 150
#define ROVER_CHARGER_RANGE 2
#define ROVER_DRIVE_CHARGE_PER_TILE 0.15
#define ROVER_SUIT_KEEP 50
// Battery seconds of Kettle-equivalent power per unit of rover charge (matches KETTLE_SOCKET_SECONDS).
#define ROVER_CHARGE_POWER_SECONDS 20

// ---------------------------------------------------------------- charge

/datum/reagent/rover_charge
	name = "Stored charge"
	id = "rover_charge"
	description = "Energy held in a rover's battery cells. It is not something you can drink."
	taste_description = "a tingle"
	reagent_state = LIQUID
	color = "#7fd3ff"

/obj/item/weapon/reagent_containers/glass/barrel/fueltank/rover_battery
	name = "rover battery pack"
	desc = "Sealed battery cells for a rover's electric drive. Charge it at a cabled rover charger."
	icon_state = "fueltank_large_tank"
	volume = ROVER_BATTERY_UNITS

// Sealed lithium cells keep the same mass whether full or flat, balancing the electric drive across the front axle.
/obj/item/weapon/reagent_containers/glass/barrel/fueltank/rover_battery/vehicle_carried_weight()
	return 40

/obj/item/weapon/reagent_containers/glass/barrel/fueltank/rover_battery/charged/New()
	..()
	reagents.add_reagent("rover_charge", ROVER_BATTERY_UNITS)

// Whether this engine can run on the ground under it.
/// Returns TRUE when the outside air here is breathable for the engine.
/obj/structure/engine/internal/proc/engine_has_air()
	var/turf/T = get_turf(src)
	return !T || T.outside_air_breathable()

/obj/structure/engine/internal/electric_drive
	name = "electric drive"
	desc = "Battery-fed hub motors for a rover. Needs no air to run."
	icon = 'icons/obj/engines32.dmi'
	icon_state = "diesel_static"
	engineclass = "electric"
	maxpower = 80
	rated_rpm = 3000
	peak_torque_rpm = 0
	torque_rise = 1.8
	fuelefficiency = 0.2
	fuels = list("rover_charge")
	enginesize = 8000

/obj/structure/engine/internal/electric_drive/New()
	..()
	name = initial(name)

/obj/structure/engine/internal/electric_drive/engine_has_air()
	return TRUE

/obj/structure/engine/internal/electric_drive/start_fuel_needed()
	return 2

// Hub motors are distributed across all four corners; the front controller balances the battery pack.
/obj/structure/engine/internal/electric_drive/vehicle_carried_weight()
	return 40

// Electric hub motors emit no exhaust pollution and avoid combustion wear.
/obj/structure/engine/internal/electric_drive/running()
	if (on && air_departure_hold?.active())
		schedule_running_tick()
		return
	if (waterlogged && on)
		ship_waterlog()
		return
	if (!on)
		return
	var/done = FALSE
	var/fuelconsumption = engine_fuel_per_second(fuelefficiency, min(currentpower, maxpower) / maxpower)
	for (var/F in fuels)
		if (fueltank && fueltank.reagents && fueltank.reagents.has_reagent(F, fuelconsumption))
			fueltank.reagents.remove_reagent(F, fuelconsumption)
			done = TRUE
			break
	if (broken || !done)
		if (!done)
			visible_message("The electric drive cuts out.")
			playsound(loc, ending_snd, 100, FALSE, 3)
		on = FALSE
		power_off_connections()
		currentspeed = 0
		currentpower = 0
		update_icon()
		return
	currentpower = process_power_output()
	schedule_running_tick()

/obj/structure/rover_charger
	name = "rover charger"
	desc = "A cabled charging post. Park a rover beside it and use the post to charge the rover's battery."
	icon = 'icons/obj/modern_structures.dmi'
	icon_state = "smes2"
	anchored = TRUE
	density = TRUE
	not_movable = FALSE
	powerneeded = 20

/// Returns TRUE when the charger can draw cable power.
/obj/structure/rover_charger/proc/has_power()
	return draw_cable_power()

// The battery of a rover with an electric drive parked beside the post.
/// Returns the fuel tank of a nearby electric rover, or null if none is in reach.
/obj/structure/rover_charger/proc/rover_battery()
	for (var/obj/structure/vehicleparts/axis/A in range(ROVER_CHARGER_RANGE + 4, src))
		if (!QDELETED(A) && istype(A.engine, /obj/structure/engine/internal/electric_drive) && A.engine.fueltank && rover_near(A))
			return A.engine.fueltank
	return null

/// Returns TRUE when a frame of rover A is within the charger's range.
/obj/structure/rover_charger/proc/rover_near(obj/structure/vehicleparts/axis/A)
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		if (get_dist(src, F) <= ROVER_CHARGER_RANGE)
			return TRUE
	return FALSE

// Adds up to one charge's worth; returns the units added.
/// Adds rover charge to fuel tank B. Returns the amount added, or 0 without power or room.
/obj/structure/rover_charger/proc/charge(obj/item/weapon/reagent_containers/glass/barrel/fueltank/B)
	if (!B || !B.reagents || !has_power())
		return 0
	var/room = B.reagents.maximum_volume - B.reagents.total_volume
	var/amount = min(room, ROVER_CHARGE_PER_USE)
	if (amount <= 0)
		return 0
	// The cabin works out the time so far on the charge it had.
	for (var/obj/structure/vehicleparts/axis/car/rover_sealed/R in range(ROVER_CHARGER_RANGE + 4, src))
		if (R.engine?.fueltank == B)
			R.cabin()
	B.reagents.add_reagent("rover_charge", amount)
	return amount

/obj/structure/rover_charger/attack_hand(mob/user as mob)
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/B = rover_battery()
	if (!B)
		to_chat(user, SPAN_WARNING("Park a rover with an electric drive beside \the [src] first."))
		return
	if (!has_power())
		to_chat(user, SPAN_WARNING("\The [src] has no power."))
		return
	to_chat(user, SPAN_NOTICE("You plug the rover in..."))
	if (!do_after(user, 50, src) || QDELETED(src) || QDELETED(user) || !Adjacent(user) || QDELETED(B) || rover_battery() != B)
		return
	var/added = charge(B)
	if (added <= 0)
		to_chat(user, SPAN_NOTICE("The rover's battery is already full."))
		return
	to_chat(user, SPAN_NOTICE("The rover's battery is now at [round(100 * B.reagents.get_reagent_amount("rover_charge") / B.reagents.maximum_volume)]%."))

/obj/structure/rover_charger/attackby(obj/item/W as obj, mob/user as mob)
	if (istype(W, /obj/item/stack/cable_coil))
		if (powersource)
			to_chat(user, SPAN_WARNING("It is already cabled."))
			return
		connect_cable(user, W)
		return
	return ..()

// ---------------------------------------------------------------- sealed cabin

#define ROVER_DUST_STORM_DRAG 1.2

/obj/structure/vehicleparts/axis/car/rover_sealed
	name = "sealed rover"
	desc = "The drive axis of a pressurised rover."
	speeds = 3
	maxpower = 1100
	speedlist = alist(1=7,2=5.5,3=4.5)
	turntimer = 9
	body_make = "rover"
	// Cabin air as plain numbers, and the oxygen reserve. No time stamps.
	var/cabin_oxygen = 0
	var/cabin_co2 = 0
	var/cabin_inert = 0
	var/cabin_temperature = ROVER_CABIN_C
	var/oxygen_reserve = 0
	/// Whether cabin life support draws battery power.
	var/cabin_power = TRUE
	var/tmp/datum/habitat_ledger/cabin_air = null

/obj/structure/vehicleparts/axis/car/rover_sealed/Destroy()
	cabin_air = null
	return ..()

/obj/structure/vehicleparts/axis/car/rover_sealed/drive_fuel_per_tile()
	if (istype(engine, /obj/structure/engine/internal/electric_drive))
		return ROVER_DRIVE_CHARGE_PER_TILE * (barren_cold_active() ? 1.3 : 1)
	return ..()

/obj/structure/vehicleparts/axis/car/rover_sealed/terrain_speed_factor()
	. = ..()
	if (barren_world() && barren_dust_seconds > 0)
		. *= ROVER_DUST_STORM_DRAG

/obj/structure/vehicleparts/axis/car/rover_sealed/right_needed()
	return barren_world() ? 1 : ..()

/// Returns the list of intact frames that make up the rover's cabin.
/obj/structure/vehicleparts/axis/car/rover_sealed/proc/cabin_frames()
	var/list/found = list()
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (!QDELETED(F) && cabin_frame(F))
			found += F
	return found

/// Returns the cabin volume, at least 1, counted in frames.
/obj/structure/vehicleparts/axis/car/rover_sealed/proc/cabin_volume()
	return max(1, length(cabin_frames()))

/// Refills the cabin with breathable air and resets its oxygen reserve.
/obj/structure/vehicleparts/axis/car/rover_sealed/proc/fill_cabin()
	var/volume = cabin_volume()
	cabin_oxygen = ROVER_OXYGEN_KPA * volume
	cabin_co2 = 0
	cabin_inert = ROVER_INERT_KPA * volume
	cabin_temperature = ROVER_CABIN_C
	oxygen_reserve = reserve_cap()
	cabin_air = new /datum/habitat_ledger(volume)
	cabin_air.from_list(list("volume" = volume, "oxygen" = cabin_oxygen, "co2" = cabin_co2, "inert" = cabin_inert, "temperature" = cabin_temperature))
	cabin_air.settled_at = world.time

/// Returns the oxygen reserve a new cabin starts with, and the most a hose fills it to.
/obj/structure/vehicleparts/axis/car/rover_sealed/proc/reserve_cap()
	return 4 * HABITAT_BREATH_PER_SECOND * 3600

/// Returns TRUE when frame F is part of the sealed cabin (excluding front engine bonnet and open rear bumper).
/obj/structure/vehicleparts/axis/car/rover_sealed/proc/cabin_frame(obj/structure/vehicleparts/frame/F)
	return !F.body_bed() && !istype(F, /obj/structure/vehicleparts/frame/car/wyoming/lf) && !istype(F, /obj/structure/vehicleparts/frame/car/wyoming/rf) && !istype(F, /obj/structure/vehicleparts/frame/car/wyoming/lb) && !istype(F, /obj/structure/vehicleparts/frame/car/wyoming/rb)

/// Returns total oxygen available to service a suit from this rover's cabin reserve (subtypes may add bed tanks).
/obj/structure/vehicleparts/axis/car/rover_sealed/proc/service_o2_available()
	return oxygen_reserve

/// Spends amount of oxygen for suit servicing from cabin reserve (subtypes may draw from bed tanks).
/obj/structure/vehicleparts/axis/car/rover_sealed/proc/service_o2_spend(amount)
	var/from_core = min(oxygen_reserve, amount)
	oxygen_reserve -= from_core
	return from_core

/// Returns the cabin air ledger, creating it from the stored gas values if needed.
/obj/structure/vehicleparts/axis/car/rover_sealed/proc/cabin()
	if (!cabin_air)
		cabin_air = new /datum/habitat_ledger(cabin_volume())
		if (!cabin_air.from_list(list("volume" = cabin_volume(), "oxygen" = cabin_oxygen, "co2" = cabin_co2, "inert" = cabin_inert, "temperature" = cabin_temperature)))
			cabin_air.temperature = BARREN_AMBIENT_C
	settle_cabin()
	return cabin_air

// Nothing ticks: reading the cabin air settles it for the time since it was last read.
/// Brings the cabin air up to date for the time owed since it was last settled.
/obj/structure/vehicleparts/axis/car/rover_sealed/proc/settle_cabin()
	var/seconds = cabin_air.owed_seconds()
	if (!seconds)
		return
	cabin_air.settling = TRUE
	var/occupants = cabin_occupants()
	var/steps = cabin_air.owed_steps(seconds)
	for (var/i in 1 to steps)
		cabin_step(seconds / steps, occupants)
	cabin_air.settling = FALSE

/// Copies the cabin air ledger values back into the stored cabin gas variables.
/obj/structure/vehicleparts/axis/car/rover_sealed/proc/store_cabin()
	if (!cabin_air)
		return
	cabin_oxygen = cabin_air.oxygen
	cabin_co2 = cabin_air.co2
	cabin_inert = cabin_air.inert
	cabin_temperature = cabin_air.temperature

// Open doors, smashed windows, breached walls and wrecked frames.
/// Returns the number of breaches in the cabin, from broken frames, open doors and smashed walls.
/obj/structure/vehicleparts/axis/car/rover_sealed/proc/cabin_breaches()
	. = 0
	for (var/obj/structure/vehicleparts/frame/F in cabin_frames())
		if (F.broken)
			.++
			continue
		for (var/list/wall in list(F.w_front, F.w_back, F.w_left, F.w_right))
			if (length(wall) >= 7 && wall[7])
				.++

/// Returns the number of living humans inside the cabin.
/obj/structure/vehicleparts/axis/car/rover_sealed/proc/cabin_occupants()
	. = 0
	for (var/obj/structure/vehicleparts/frame/F in cabin_frames())
		for (var/mob/living/human/H in F.loc) // any storey: vehicle_ground_leaves() leaves out who is on another storey
			if (H.stat != DEAD && !vehicle_ground_leaves(H, F.loc, src))
				.++

/// Returns the rover charge held in the engine's fuel tank.
/obj/structure/vehicleparts/axis/car/rover_sealed/proc/battery_charge()
	if (!engine || !engine.fueltank || !engine.fueltank.reagents)
		return 0
	return engine.fueltank.reagents.get_reagent_amount("rover_charge")

/// Returns the minimum battery charge needed for a dt-second cabin life-support step.
/obj/structure/vehicleparts/axis/car/rover_sealed/proc/cabin_min_charge(dt)
	return ROVER_CABIN_CHARGE_PER_SECOND * dt * 0.2

// One bounded step: breathing, leaks and cooling, then, while cabin power is on
// and the battery has charge, the panel tops up oxygen, repressurises inert gas
// when sealed, scrubs CO2 and heats.
/// Advances the cabin air by seconds with occupants, spending battery charge on life support. Returns FALSE if the ledger did not advance.
/obj/structure/vehicleparts/axis/car/rover_sealed/proc/cabin_step(seconds, occupants)
	var/datum/habitat_ledger/L = cabin()
	var/holes = cabin_breaches()
	if (!L.advance(seconds, occupants, holes, barren_ambient_c()))
		return FALSE
	var/dt = habitat_clamp(seconds, 0, HABITAT_MAX_STEP_SECONDS)
	var/idle_factor = (!occupants && !holes && L.breathable() && L.temperature >= ROVER_CABIN_C - 2) ? 0.2 : 1
	var/cold_factor = barren_cold_active() ? 1.5 : 1
	var/use = ROVER_CABIN_CHARGE_PER_SECOND * dt * idle_factor * cold_factor
	if (cabin_power && battery_charge() >= use)
		engine.fueltank.reagents.remove_reagent("rover_charge", use)
		var/give = min(max(0, ROVER_OXYGEN_KPA * L.volume - L.oxygen), oxygen_reserve)
		if (give > 0)
			oxygen_reserve -= give
			L.add_gas(give)
		if (!holes)
			var/inert_need = max(0, ROVER_INERT_KPA * L.volume - L.inert)
			if (inert_need > 0)
				L.add_gas(0, 0, min(inert_need, ROVER_INERT_REPRESS_RATE * dt))
		var/excess = max(0, L.co2 - ROVER_CO2_TARGET_KPA * L.volume)
		if (excess > 0)
			L.scrub_co2(excess)
		L.temperature = ROVER_CABIN_C
	store_cabin()
	L.mark_settled()
	return TRUE

// The panel on a sealed rover's cabin: shows the air, services suits and takes suit tanks.
/obj/structure/rover_cabin_panel
	name = "rover cabin panel"
	desc = "Controls the rover cabin life support and services pressure suits. Use it to toggle life support or service your suit, or use a suit air tank on it."
	icon = 'icons/obj/computers.dmi'
	icon_state = "solar_screen"
	anchored = TRUE
	density = FALSE
	layer = 3.1

/// Returns the sealed rover this panel sits on, or null.
/obj/structure/rover_cabin_panel/proc/rover()
	for (var/obj/structure/vehicleparts/frame/F in loc)
		if (istype(F.axis, /obj/structure/vehicleparts/axis/car/rover_sealed))
			return F.axis
	return null

/obj/structure/rover_cabin_panel/examine(mob/user)
	..()
	var/obj/structure/vehicleparts/axis/car/rover_sealed/R = rover()
	if (!R)
		return
	var/datum/habitat_ledger/L = R.cabin()
	to_chat(user, SPAN_NOTICE("Cabin ([R.cabin_power ? "on" : "off"]): [round(L.pressure_kpa())] kPa, [round(L.oxygen_kpa(), 0.1)] kPa oxygen, [round(L.temperature)] C. Oxygen reserve [round(R.oxygen_reserve, 0.1)]. Battery [round(R.battery_charge())]."))
	var/holes = R.cabin_breaches()
	if (holes)
		to_chat(user, SPAN_WARNING("[holes] open door\s or breach\s: the cabin is venting."))

/// Services H's worn or held suit tank and heater battery from rover R. Returns the service result list.
/obj/structure/rover_cabin_panel/proc/service_suit(mob/living/human/H, obj/structure/vehicleparts/axis/car/rover_sealed/R)
	if (!R || !istype(H))
		return list("o2" = 0, "power" = 0, "o2_added" = 0, "heat_added" = 0, "msg" = "")
	R.cabin()
	var/avail_o2 = R.service_o2_available()
	var/avail_charge = max(0, R.battery_charge() - ROVER_SUIT_KEEP)
	var/avail_power = avail_charge * ROVER_CHARGE_POWER_SECONDS
	var/list/res = pressure_suit_service(H, src, avail_o2, avail_power)
	if (res["o2"] > 0)
		R.service_o2_spend(res["o2"])
	if (res["power"] > 0 && R.engine?.fueltank?.reagents)
		R.engine.fueltank.reagents.remove_reagent("rover_charge", res["power"] / ROVER_CHARGE_POWER_SECONDS)
	return res

/obj/structure/rover_cabin_panel/attack_hand(mob/user as mob)
	var/mob/living/human/H = user
	var/obj/structure/vehicleparts/axis/car/rover_sealed/R = rover()
	if (!istype(H) || H.incapacitated() || !R || !within_reach(H, src))
		return ..()
	var/toggle_label = R.cabin_power ? "Switch life support off" : "Switch life support on"
	var/choice = WWinput(H, "Cabin life support is [R.cabin_power ? "on" : "off"]. Battery [round(R.battery_charge())], oxygen reserve [round(R.service_o2_available(), 0.1)].", "Rover cabin panel", "Cancel", list("Service worn suit", toggle_label, "Cancel"))
	if (QDELETED(src) || QDELETED(R) || QDELETED(H) || H.incapacitated() || !within_reach(H, src))
		return
	if (choice == "Service worn suit")
		var/list/res = service_suit(H, R)
		to_chat(H, (res["o2_added"] > 0 || res["heat_added"] > 0) ? SPAN_NOTICE(res["msg"]) : SPAN_WARNING(res["msg"]))
	else if (choice == toggle_label)
		R.cabin()
		R.cabin_power = !R.cabin_power
		to_chat(H, SPAN_NOTICE("You switch the rover cabin life support [R.cabin_power ? "on" : "off"]."))

/obj/structure/rover_cabin_panel/attackby(obj/item/W as obj, mob/user as mob)
	var/obj/structure/vehicleparts/axis/car/rover_sealed/R = rover()
	if (R && istype(W, /obj/item/pressure_tank))
		var/obj/item/pressure_tank/A = W
		if (A.air_seconds <= 0)
			R.cabin()
			var/avail = R.service_o2_available()
			var/used = A.refill(avail)
			if (used <= 0)
				to_chat(user, SPAN_WARNING("\The [R] has no oxygen left to refill \the [A]."))
				return
			R.service_o2_spend(used)
			to_chat(user, SPAN_NOTICE("You refill \the [A] from the rover's oxygen reserve."))
			return
		R.cabin() // the time so far ran on the old reserve
		R.oxygen_reserve += A.air_seconds * HABITAT_BREATH_PER_SECOND
		A.air_seconds = 0
		to_chat(user, SPAN_NOTICE("You empty \the [A] into the cabin's oxygen reserve."))
		return
	return ..()

/// Returns the sealed rover axis whose cabin this human is standing inside, or null.
/mob/living/human/proc/rover_axis()
	if (!isturf(loc))
		return null
	for (var/obj/structure/vehicleparts/frame/F in loc)
		var/obj/structure/vehicleparts/axis/car/rover_sealed/R = F.axis
		// Someone on a building's storey over it is not inside.
		if (istype(R) && !QDELETED(R) && R.cabin_frame(F) && !vehicle_ground_leaves(src, loc, R))
			return R
	return null

// The sealed rover cabin a person is in, or null.
/// Returns the sealed rover or vehicle cabin this human is sheltering in, or null.
/mob/living/human/proc/rover_cabin()
	if (!isturf(loc))
		return sheltering_cabin() // inside a sealed vehicle (naval/personal_submersible.dm)
	var/obj/structure/vehicleparts/axis/car/rover_sealed/R = rover_axis()
	return R ? R.cabin() : null

// ---------------------------------------------------------------- templates

/obj/structure/vehicleparts/frame/car/wyoming/lfc/rover
	w_left = list("none",TRUE,TRUE,0,4,TRUE,FALSE)
/obj/structure/vehicleparts/frame/car/wyoming/rbc/rover
	noroof = FALSE
/obj/structure/vehicleparts/frame/car/wyoming/lbc/rover
	noroof = FALSE

// The open rover's drive is a truck's; only its body is not.
/obj/structure/vehicleparts/axis/car/wyoming/rover
	body_make = "rover"

/obj/structure/vehicleparts/axis/car/wyoming/rover/drive_fuel_per_tile()
	if (istype(engine, /obj/structure/engine/internal/electric_drive))
		return ROVER_DRIVE_CHARGE_PER_TILE * (barren_cold_active() ? 1.3 : 1)
	return ..()

/obj/structure/vehicleparts/axis/car/wyoming/rover/terrain_speed_factor()
	. = ..()
	if (barren_world() && barren_dust_seconds > 0)
		. *= ROVER_DUST_STORM_DRAG

/obj/structure/vehicleparts/axis/car/wyoming/rover/right_needed()
	return barren_world() ? 1 : ..()

/obj/effects/premadevehicles/rover
	icon_state = "4x4"
	custom_color = "#c9c3b5"

/obj/effects/premadevehicles/rover/open
	name = "open rover"
	axis = /obj/structure/vehicleparts/axis/car/wyoming/rover
	tocreate = list(
	"1,1" = list(/obj/item/weapon/reagent_containers/glass/barrel/fueltank/rover_battery/charged, /obj/structure/vehicleparts/movement, /obj/structure/vehicleparts/frame/car/wyoming/rf),
	"2,1" = list(/obj/structure/vehicleparts/frame/car/wyoming/lf, /obj/structure/engine/internal/electric_drive, /obj/structure/vehicleparts/movement),
	"1,2" = list(/obj/structure/vehicleparts/frame/car/wyoming/rfc, /obj/structure/bed/chair/carseat/right),
	"2,2" = list(/obj/structure/vehicleparts/frame/car/wyoming/lfc, /obj/structure/bed/chair/drivers/car),
	"1,3" = list(/obj/structure/vehicleparts/frame/car/wyoming/rbc, /obj/structure/table/carboot),
	"2,3" = list(/obj/structure/vehicleparts/frame/car/wyoming/lbc, /obj/structure/table/carboot),
	"1,4" = list(/obj/structure/vehicleparts/frame/car/wyoming/rb, /obj/structure/vehicleparts/movement/reversed),
	"2,4" = list(/obj/structure/vehicleparts/frame/car/wyoming/lb, /obj/structure/vehicleparts/movement/reversed),
	)

/obj/effects/premadevehicles/rover/sealed
	name = "sealed rover"
	axis = /obj/structure/vehicleparts/axis/car/rover_sealed
	tocreate = list(
	"1,1" = list(/obj/item/weapon/reagent_containers/glass/barrel/fueltank/rover_battery/charged, /obj/structure/vehicleparts/movement, /obj/structure/vehicleparts/frame/car/wyoming/rf),
	"2,1" = list(/obj/structure/vehicleparts/frame/car/wyoming/lf, /obj/structure/engine/internal/electric_drive, /obj/structure/vehicleparts/movement),
	"1,2" = list(/obj/structure/vehicleparts/frame/car/wyoming/rfc, /obj/structure/bed/chair/carseat/right),
	"2,2" = list(/obj/structure/vehicleparts/frame/car/wyoming/lfc/rover, /obj/structure/bed/chair/drivers/car),
	"1,3" = list(/obj/structure/vehicleparts/frame/car/wyoming/rbc/rover, /obj/structure/rover_cabin_panel),
	"2,3" = list(/obj/structure/vehicleparts/frame/car/wyoming/lbc/rover, /obj/structure/bed/chair/carseat/left),
	"1,4" = list(/obj/structure/vehicleparts/frame/car/wyoming/rb, /obj/structure/vehicleparts/movement/reversed),
	"2,4" = list(/obj/structure/vehicleparts/frame/car/wyoming/lb, /obj/structure/vehicleparts/movement/reversed),
	)

// ---------------------------------------------------------------- assembly bay

/obj/structure/car_workshop/rover_bay
	name = "rover assembly bay"
	icon_state = "rover_bay"
	desc = "A rover assembly press. Feed steel, glass, cloth, cable and four unattached wheels. It builds a rover in the clear square northeast of the press, with a charged battery."

/obj/structure/car_workshop/rover_bay/models()
	return list("Open rover" = /obj/effects/premadevehicles/rover/open, "Sealed rover" = /obj/effects/premadevehicles/rover/sealed, "Lodge rover" = /obj/effects/premadevehicles/rover/lodge)

/obj/structure/car_workshop/rover_bay/required_nodes()
	return list("surface_vehicles")

// Martian water ice is rock-hard solid ground, not open water.
/obj/structure/car_workshop/rover_bay/bay_floor(turf/T)
	if (barren_world() && istype(T, /turf/floor/beach/water/ice) && !T.density)
		return TRUE
	return ..()

/obj/structure/car_workshop/rover_bay/model_size(model)
	if (model == "Lodge rover")
		return 5
	return (model in models()) ? 4 : 0

/obj/structure/car_workshop/rover_bay/costs(model)
	if (!(model in models()))
		return null
	if (model == "Lodge rover")
		return list("steel" = 110, "glass" = 14, "cloth" = 8, "cable" = 25, "wheels" = 4)
	if (model == "Sealed rover")
		return list("steel" = 70, "glass" = 10, "cloth" = 6, "cable" = 20, "wheels" = 4)
	return list("steel" = 50, "glass" = 4, "cloth" = 4, "cable" = 20, "wheels" = 4)

/obj/structure/car_workshop/rover_bay/menu_text()
	return "Stored: [stock["steel"]] steel, [stock["glass"]] glass, [stock["cloth"]] cloth, [stock["cable"]] cable, [stock["wheels"]] wheels. The open rover costs 50/4/4/20/4; the sealed rover costs 70/10/6/20/4; the Lodge costs 110/14/8/25/4. Keep the northeast 4x4 bay empty, or 5x5 for the Lodge."

/obj/structure/car_workshop/rover_bay/assembled_message(model)
	return "Your [model] is assembled with a charged battery."

// A rover the builder's faction ordered counts for the order (groups/faction_rovers.dm).
/obj/structure/car_workshop/rover_bay/assemble_for(mob/living/human/H, choice)
	. = ..()
	if (.)
		faction_rover_built(src, choice, ., H)

// Workshop layouts replace map fuel with an empty tank; a rover gets its
// charged battery back, and a sealed rover a full cabin.
/obj/structure/car_workshop/rover_bay/complete_assembly(model)
	var/obj/structure/vehicleparts/axis/A = ..()
	if (!A || !A.engine)
		return A
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/old = A.engine.fueltank
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/rover_battery/charged/B = new(old ? old.loc : get_turf(A.engine))
	B.anchored = TRUE
	B.icon_state = "fueltank_incar"
	SET_LAZY_ON(A.engine, fueltank, B)
	if (old)
		qdel(old)
	// Factory-fit front headlights so rovers can drive through Martian nights.
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		if (F.front_frame() && !F.headlight)
			F.headlight = 1
			F.update_icon()
	A.refresh_headlights()
	// On Sol Zero, skip personal ignition keys so any crewmate can drive the expedition rover.
	if (istype(map, /obj/map_metadata/nomads/barren/landing_party))
		A.keyed_vehicle_id = null
		SET_LAZY_ON(A.engine, key_axis, null)
		for (var/obj/structure/vehicleparts/frame/F in A.components)
			F.door_unlocked = TRUE
	var/obj/structure/vehicleparts/axis/car/rover_sealed/R = A
	if (istype(R))
		R.fill_cabin()
	return A

// ---------------------------------------------------------------- trailers

// A cargo trailer is a crate on wheels. Hitched to a car or rover, it follows
// the vehicle a tile behind after every move; it comes loose when it is left
// more than a few tiles behind or blocked. The hitch is a plain saved
// reference, so a parked rig stays hitched across a restart.
#define ROVER_TRAILER_SLACK 3

var/global/list/rover_trailers = list()

/obj/structure/closet/crate/rover_trailer
	name = "cargo trailer"
	desc = "A wheeled cargo bed with a hitch. Load it like a crate, then hitch it to a rover or car beside it to tow it."
	color = "#c8b08a"
	storage_capacity = 40
	LAZY_VAR(/obj/structure/vehicleparts/axis, hitch)

/obj/structure/closet/crate/rover_trailer/New()
	..()
	rover_trailers |= src

/obj/structure/closet/crate/rover_trailer/Destroy()
	rover_trailers -= src
	SET_LAZY(hitch, null)
	return ..()

/obj/structure/closet/crate/rover_trailer/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE(hitch ? "It is hitched to a vehicle." : "It is not hitched. Use Hitch trailer beside a rover or car."))

// The vehicle frame nearest the trailer, and how far it is.
/// Returns the frame of vehicle A nearest this trailer, or null.
/obj/structure/closet/crate/rover_trailer/proc/nearest_frame(obj/structure/vehicleparts/axis/A)
	var/obj/structure/vehicleparts/frame/best = null
	var/best_dist = 1000
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		if (QDELETED(F) || F.axis != A || F.z != z)
			continue
		var/d = get_dist(src, F)
		if (d < best_dist)
			best = F
			best_dist = d
	return best

// A car axis with a frame next to the trailer, or null.
/// Returns the car beside the trailer, or null if none is adjacent.
/obj/structure/closet/crate/rover_trailer/proc/vehicle_beside()
	for (var/obj/structure/vehicleparts/frame/F in range(1, src))
		if (F.axis && istype(F.axis, /obj/structure/vehicleparts/axis/car) && !QDELETED(F.axis))
			return F.axis
	return null

/// Hitches the trailer to vehicle A. Returns TRUE on success.
/obj/structure/closet/crate/rover_trailer/proc/hitch_to(obj/structure/vehicleparts/axis/A)
	if (!A || !isturf(loc))
		return FALSE
	SET_LAZY(hitch, A)
	anchored = FALSE
	return TRUE

/// Unhitches the trailer, announcing reason if given. Returns TRUE if it was hitched.
/obj/structure/closet/crate/rover_trailer/proc/unhitch(reason = null)
	if (!hitch)
		return FALSE
	SET_LAZY(hitch, null)
	if (reason)
		visible_message(SPAN_WARNING(reason))
	return TRUE

// Called after the hitched vehicle moves: close up to a tile behind it.
/// Moves the trailer to follow its hitched vehicle. Returns TRUE while it keeps up.
/obj/structure/closet/crate/rover_trailer/proc/follow()
	if (!hitch || QDELETED(hitch) || !isturf(loc))
		SET_LAZY(hitch, null)
		return FALSE
	var/obj/structure/vehicleparts/frame/F = nearest_frame(hitch)
	if (!F)
		unhitch("\The [src]'s hitch comes loose.")
		return FALSE
	if (get_dist(src, F) <= 1)
		return TRUE
	step_to(src, F, 1)
	if (get_dist(src, F) > ROVER_TRAILER_SLACK)
		unhitch("\The [src]'s hitch snaps loose and it rolls to a stop.")
		return FALSE
	return TRUE

/obj/structure/closet/crate/rover_trailer/verb/hitch_trailer()
	set name = "Hitch trailer"
	set category = null
	set src in view(1)
	var/mob/living/human/H = usr
	if (!istype(H) || H.incapacitated() || !in_range(src, H))
		return
	if (hitch)
		unhitch()
		to_chat(H, SPAN_NOTICE("You unhitch \the [src]."))
		return
	var/obj/structure/vehicleparts/axis/A = vehicle_beside()
	if (!A)
		to_chat(H, SPAN_WARNING("Move \the [src] beside a rover or car first."))
		return
	hitch_to(A)
	to_chat(H, SPAN_NOTICE("You hitch \the [src] to the vehicle."))

// Every trailer hitched to A follows it (called from axis/do_move() and axis/do_matrix()).
/// Makes every rover trailer hitched to axis A follow it.
/proc/rover_trailers_follow(obj/structure/vehicleparts/axis/A)
	for (var/obj/structure/closet/crate/rover_trailer/T in rover_trailers)
		if (T.hitch == A)
			T.follow()

#undef ROVER_INERT_REPRESS_RATE
#undef ROVER_DRIVE_CHARGE_PER_TILE
#undef ROVER_DUST_STORM_DRAG
#undef ROVER_SUIT_KEEP
#undef ROVER_CHARGE_POWER_SECONDS
