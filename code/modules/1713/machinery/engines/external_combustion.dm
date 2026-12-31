///////////////////////EXTERNAL/////////////////////////////////////////////

//steam, sterling

/obj/structure/engine/external
	enginetype = "external"
	name = "external combustion engine"
	desc = "A basic engine."
	weight = 30
	var/defaultmaxpower = 0
	starting_snd = 'sound/machines/steam_starting.ogg'
	running_snd = 'sound/machines/steam_loop.ogg'
	ending_snd = 'sound/machines/steam_ending.ogg'
// A cold engine's figures are the ones it reaches with its fire lit.
/obj/structure/engine/external/engine_rated_power()
	return max(maxpower, defaultmaxpower)

/obj/structure/engine/external/engine_fuel_available()
	return max(maxpower, external_heat_power(FALSE))

/obj/structure/engine/external/turn_on(var/mob/user = null)
	if (!ship_engine_start_allowed(user))
		return
	var/pwd=0
	var/hts=0
	for(var/obj/structure/heatsource/HS in range(1,src))
		hts=1
		if (HS.on)
			pwd=1
	// A boiler beside it or down its steam line also starts it (steam_power.dm).
	if (!pwd && external_heat_power(FALSE) > 0)
		pwd=1
		hts=1
	if (pwd && hts)
		if(!on)
			visible_message("[user] turns \the [src] on.","You turn \the [src] on.")
			playsound(loc, starting_snd, 35, FALSE, 3)
			on = TRUE
			run_generation++
			var/generation = run_generation
			update_icon()
			running()
			spawn(40)
				running_sound(generation)
			return
	else if (pwd && !hts)
		to_chat(user, "<span class = 'notice'>You need to light the heat source first.</span>")
		on = FALSE
		return
	else
		to_chat(user, "<span class = 'notice'>This engine needs an external heat source to work!</span>")
		on = FALSE
		return

/obj/structure/engine/external/running()
	if (!on)
		return
	if (waterlogged)
		ship_waterlog()
		return
	var/heat_power = external_heat_power()
	if (heat_power <= 0)
		visible_message("The engine stalls.")
		playsound(loc, ending_snd, 100, FALSE, 3)
		on = FALSE
		power_off_connections()
		currentspeed = 0
		currentpower = 0
		update_icon()
		return
	else
		maxpower = min(heat_power, defaultmaxpower)
		currentpower = process_power_output()
		var/generation = run_generation
		spawn(10)
			if (on && generation == run_generation)
				running()
		for (var/obj/structure/cable/CB in connections)
			CB.power_on(maxpower)
		return

/obj/structure/engine/external/New()
	..()
	defaultmaxpower = maxpower
	maxpower = 0

///////////////////////ENGINES//////////////////////////////////////////////
/obj/structure/engine/external/steam
	name = "steam engine"
	desc = "A big steam-powered engine. Low Power-To-Weight ratio, but good for static operations."
	icon = 'icons/obj/engines32.dmi'
	icon_state = "steam_static"
	engineclass = "steam"

	maxpower = 45
	rated_rpm = 150
	peak_torque_rpm = 0
	torque_rise = 2

/obj/structure/engine/external/aeolipile
	name = "aeolipile"
	desc = "A small steam-powered device. Low Power-To-Weight ratio, but iffy for static operations."
	icon = 'icons/obj/engines32.dmi'
	icon_state = "aeolipile_static"
	engineclass = "steam"

	maxpower = 25
	rated_rpm = 1500
	peak_torque_rpm = 0
	torque_rise = 1.2

/obj/structure/engine/external/stirling
	name = "Stirling engine"
	desc = "A large Stirling cycle engine. Very low Power-To-Weight ratio, but good for static operations, and can run on any source of heat or temperature difference, not just combustion."
	icon = 'icons/obj/engines.dmi'
	icon_state = "stirling_static"
	engineclass = "stirling"

	maxpower = 30
	rated_rpm = 300
	peak_torque_rpm = 0
	torque_rise = 1.6
