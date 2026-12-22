/// At most 128 registered sources per second, independent of world dimensions.
/process/civ_generation/setup()
	name = "civilian electrical generation"
	schedule_interval = 1 SECOND
	start_delay = 1 SECOND
	priority = PROCESS_PRIORITY_LOW
	fires_at_gamestates = list(GAME_STATE_PLAYING)
	processes.civ_generation = src

/process/civ_generation/fire()
	var/list/shore_inlets
	var/list/converters
	for (var/obj/structure/civ_generator/G in civ_generators.Copy())
		if (istype(G, /obj/structure/civ_generator/shore_port/inlet))
			LAZYADD(shore_inlets, G)
		else if (istype(G, /obj/structure/civ_generator/power_converter))
			LAZYADD(converters, G)
		else
			G.settle_generation()
	// A converter passes on what other sources made, so those settle first.
	for (var/obj/structure/civ_generator/power_converter/C in converters)
		C.settle_generation()
	// The source grid's generators settle before any vehicle takes its share.
	for (var/obj/structure/civ_generator/shore_port/inlet/I in shore_inlets)
		I.settle_generation()
	// Meters copy the totals that settling just published (power_meter.dm).
	for (var/obj/structure/power_meter/M in power_meters)
		M.sample()
