/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 40
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
var/whisper_failures = 0
var/whisper_checks = 0
var/whisper_runtime_error = FALSE
/obj/map_metadata/whisper_probe/New()
	return
/proc/whisper_check(condition, label)
	whisper_checks++
	if (!condition)
		whisper_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	whisper_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.global_listen_count = list()
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/whisper_probe
		if (!all_species.len)
			makeDatumRefLists()
		var/mob/living/human/H = new(locate(12, 12, 1))
		var/mob/living/human/whisper_listener/L = new(locate(13, 12, 1))
		var/datum/agent_character/C = new
		C.body = H
		C.owner_agent = "probe"
		agent_characters[H] = C
		var/datum/language/spoken = new
		spoken.whisper_verb = "whispers"
		H.whisper_say("first message", spoken)
		whisper_check(L.received_verb == "whispers" && L.received_text == "First message", "a healthy whisper reaches the adjacent listener with its language verb")
		H.stuttering = 2
		H.Life()
		H.whisper_say("middle message", spoken)
		whisper_check(findtext(L.received_verb, "stammers") || findtext(L.received_verb, "stutters"), "temporary stuttering changes the whispered verb")
		H.Life()
		whisper_check(!H.stuttering, "the temporary stutter expires on the normal human Life path")
		H.whisper_say("last message", spoken)
		whisper_check(L.received_text == "Last message" && L.received_verb == "whispers", "the first recovered whisper uses the language verb (received '[L.received_verb]')")
		whisper_check(!H.speech_problem_flag, "the recovered whisper clears the expired speech flag")
		spoken.whisper_verb = "murmurs"
		H.whisper_say("next message", spoken)
		whisper_check(L.received_text == "Next message" && L.received_verb == "murmurs", "later whispers also use the language verb (received '[L.received_verb]')")
	catch(var/exception/e)
		whisper_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = whisper_checks, "failures" = whisper_failures, "runtime_error" = whisper_runtime_error)), "result.json")
	del(world)

/mob/living/human/whisper_listener
	var/received_text
	var/received_verb

/mob/living/human/whisper_listener/hear_say(message, verb, datum/language/speaking, alt_name, italics, mob/speaker, sound/speech_sound, sound_vol, alt_message, animal, original_message)
	received_text = message
	received_verb = verb
