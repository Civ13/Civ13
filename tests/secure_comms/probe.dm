// Native probe for secure communications (code/modules/1713/secure_comms.dm).
// Full production sources with ordinary startup disabled; run with
// python3 tests/ecology_spawning/run_linux.py . tests/secure_comms/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 15
	maxz = 1
	turf = /turf/floor/grass
	area = /area/caribbean/void/caves
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/secure_failures = 0
var/secure_runtime_error = FALSE
var/secure_probe_power = TRUE
/obj/structure/radio_jammer/jammer_powered()
	return secure_probe_power
/proc/secure_check(condition, label)
	if (!condition)
		secure_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	secure_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		secure_probe_run()
	catch(var/exception/e)
		secure_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = secure_failures, "runtime_error" = secure_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/secure_human(turf/T)
	if (!config)
		config = new
		config.webhook_can_fire = FALSE
	if (!all_species.len)
		makeDatumRefLists()
	if (!GLOB.stat_set_event)
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
	var/mob/living/human/H = new(T)
	H.canmove = TRUE
	H.stat = CONSCIOUS
	return H

/proc/secure_probe_run()
	// Jamming.
	var/obj/item/weapon/radio/near = new(locate(5, 5, 1))
	var/obj/item/weapon/radio/far = new(locate(35, 5, 1))
	secure_check(!radio_jammed(near) && !radio_jammed(far), "with no jammer running nothing is jammed")
	var/obj/structure/radio_jammer/J = new(locate(10, 5, 1))
	secure_probe_power = FALSE
	secure_check(!J.switch_on(null) && !J.on, "an unpowered jammer will not switch on")
	secure_probe_power = TRUE
	secure_check(J.switch_on(null) && J.on && J.icon_state == "radio_jammer_on", "a powered jammer runs")
	secure_check(radio_jammed(near) && !radio_jammed(far), "it jams a radio 5 tiles off but not one 25 off")
	secure_probe_power = FALSE
	J.process()
	secure_check(!J.on && !radio_jammed(near), "when its power fails it stops jamming")
	secure_probe_power = TRUE

	// Scrambling.
	var/obj/item/weapon/radio/other = new(locate(6, 5, 1))
	secure_check(radio_scrambled_text(near, other, "hello there") == "hello there", "an unscrambled set is heard clearly")
	var/obj/item/voice_scrambler/S1 = new(near)
	S1.key = 42
	var/heard = radio_scrambled_text(near, other, "attack at dawn")
	secure_check(heard != "attack at dawn" && findtext(heard, "*") == 1, "a scrambled set is warble to a set without a scrambler")
	var/obj/item/voice_scrambler/S2 = new(other)
	S2.key = 7
	secure_check(radio_scrambled_text(near, other, "attack at dawn") != "attack at dawn", "a scrambler on another key still hears warble")
	S2.key = 42
	secure_check(radio_scrambled_text(near, other, "attack at dawn") == "attack at dawn", "a scrambler on the same key hears clearly")
	secure_check(radio_scrambled_text(near, null, "attack at dawn") != "attack at dawn", "another land's relay hears warble")

	// The cipher machine.
	secure_check(cipher_shift("Attack, at dawn!", "key") == "Kxrkgi, kx bkal!", "the key word shifts letters and keeps the rest")
	secure_check(cipher_shift(cipher_shift("Attack, at dawn!", "key"), "key", TRUE) == "Attack, at dawn!", "the same key word reverses it")
	var/obj/structure/cipher_machine/C = new(locate(20, 10, 1))
	var/obj/item/weapon/paper/P = new(locate(20, 9, 1))
	P.info = "Meet at the old mill"
	secure_check(C.run_paper(P, "rotor") == "enciphered" && !findtext(P.info, "Meet at the old mill"), "the machine enciphers a written paper")
	secure_check(C.run_paper(P, "rotor") == "deciphered" && P.info == "Meet at the old mill", "the same key word deciphers it")
	secure_check(!C.run_paper(P, null), "it needs a key word")

	// Listening bugs.
	var/mob/living/human/talker = secure_human(locate(15, 12, 1))
	var/mob/living/human/spy = secure_human(locate(35, 12, 1))
	var/obj/item/listening_bug/B = new(locate(16, 12, 1))
	B.channel = 9
	var/obj/item/bug_receiver/R = new(spy)
	R.channel = 9
	secure_check(B in listening_bugs, "a bug is listed when made")
	secure_check(spy in bug_receivers_on(9), "a carried receiver listens on its channel")
	secure_check(listening_bugs_hear(talker, "the gold is in the cellar", "says", null, hear(7, get_turf(talker))) == 1, "a bug passes on what is said beside it")
	R.channel = 3
	secure_check(listening_bugs_hear(talker, "the gold is in the cellar", "says", null, hear(7, get_turf(talker))) == 0, "a receiver on another channel hears nothing")
	R.channel = 9
	J.loc = locate(18, 12, 1)
	J.switch_on(null)
	secure_check(listening_bugs_hear(talker, "the gold is in the cellar", "says", null, hear(7, get_turf(talker))) == 0, "a running jammer silences the bug")
	J.switch_off(null)
	qdel(B)
	secure_check(!(B in listening_bugs), "a destroyed bug leaves the list")
