// Native probe: slice 6 storey reach fixes (leash range, MIDI instrument, crafting tool scan).
/world
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf/floor/plating

var/srs6_failures = 0
var/srs6_log = ""

/proc/srs6_check(ok, label)
	srs6_log += "[ok ? "ok" : "FAIL"] [label]\n"
	if (!ok)
		srs6_failures++

/obj/structure/srs6_anchor
	anchored = TRUE

/obj/item/srs6_tool
	name = "srs6tool"

/proc/srs6_run()
	config = new
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	var/obj/structure/loft/L = new(locate(6, 5, 1))
	var/mob/living/human/H = new(locate(5, 5, 1))
	H.stat = CONSCIOUS
	// Up on the loft over the next tile: piano, anchor, tool all up there.
	var/obj/structure/piano/P = new(locate(6, 5, 1))
	P.anchored = TRUE
	P.storey_fitting = 1
	srs6_check(!midi_instrument_for(H), "loft_piano_not_played_from_below")
	P.storey_fitting = 0
	srs6_check(midi_instrument_for(H) == P, "ground_piano_still_played")
	qdel(P)
	// Leash: animal on the ground, anchor fitted on the loft.
	var/mob/living/simple_animal/A = new(locate(5, 6, 1))
	var/obj/structure/srs6_anchor/AN = new(locate(6, 5, 1))
	AN.storey_fitting = 1
	var/obj/item/weapon/leash/LE = new(H)
	LE.S1 = A
	LE.onedefined = TRUE
	srs6_check(!LE.tie_to_anchor(AN, H), "leash_not_tied_to_loft_anchor")
	// Crafting: a tool lying on the loft next to a ground crafter.
	var/obj/item/srs6_tool/T = new(locate(6, 5, 1))
	T.loft_item = TRUE
	T.invisibility = storey_hide_level(1)
	srs6_check(storey_of(T) == 1 && L, "tool_on_loft")
	srs6_check(H.crafting_tool_match("/obj/item/srs6_tool")[1] == 0, "loft_tool_not_a_crafting_tool_below")
	T.loft_item = FALSE
	T.invisibility = 0
	srs6_check(H.crafting_tool_match("/obj/item/srs6_tool")[1] == 1, "ground_tool_still_counts")

/world/New()
	try
		srs6_run()
	catch (var/exception/e)
		srs6_check(FALSE, "exception [e] [e.file]:[e.line]")
	world.log << srs6_log
	text2file(json_encode(list("failures" = srs6_failures, "runtime_error" = null)), "result.json")
	del(world)
