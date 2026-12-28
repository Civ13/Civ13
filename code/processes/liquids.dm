// Moves loose water and lava (code/modules/1713/liquids). Only what is stirred
// takes a turn; everything is looked at again once a round.

// Turns between two looks at what stands in it, two rounds of soaking and cooling, and two minutes.
#define LIQUID_TOUCH_TURNS 4
#define LIQUID_ROUND_TURNS 20
#define LIQUID_MINUTE_TURNS 120

/process/liquids
	var/turns = 0

/process/liquids/setup()
	name = "liquids"
	schedule_interval = 5
	start_delay = 5 SECONDS
	priority = PROCESS_PRIORITY_LOW
	fires_at_gamestates = list(GAME_STATE_PLAYING)

/process/liquids/reset_current_list()
	turns++
	if (length(liquids_active))
		PROCESS_USE_FASTEST_LIST(liquids_active)
	else
		current_list = list()

/process/liquids/fire()
	for (current in current_list)
		var/obj/structure/S = current
		if (QDELETED(S))
			liquid_rest(S)
		else
			S.liquid_turn(turns)
		PROCESS_LIST_CHECK
		PROCESS_TICK_CHECK
	if (!(turns % LIQUID_TOUCH_TURNS))
		for (var/obj/structure/loose_liquid/L in loose_liquids)
			if (!QDELETED(L))
				L.touch_things()
	if (!(turns % LIQUID_ROUND_TURNS))
		for (var/obj/structure/loose_liquid/L in loose_liquids)
			if (!QDELETED(L))
				L.liquid_round()
		for (var/obj/structure/liquid_feed/F in liquid_feeds)
			liquid_wake(F)
	if (!(turns % LIQUID_MINUTE_TURNS))
		liquid_pumps_minute()
		crater_minute()

/process/liquids/statProcess(client/C)
	..(C)
	C.add_stat("[length(loose_liquids)] tiles of loose water and lava, [length(liquids_active)] moving")

#undef LIQUID_TOUCH_TURNS
#undef LIQUID_ROUND_TURNS
#undef LIQUID_MINUTE_TURNS
