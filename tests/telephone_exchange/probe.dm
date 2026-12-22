/world
	hub = ""
	hub_password = ""
	maxx = 60
	maxy = 12
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/mob/living/human/exchange_probe/New()
	return

/mob/living/human/exchange_probe/update_icons()
	return

var/exchange_probe_failures = 0
var/exchange_probe_runtime = FALSE

/proc/exchange_probe_check(condition, label)
	if (!condition)
		exchange_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	exchange_probe_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		exchange_probe_run()
	catch (var/exception/e)
		exchange_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = exchange_probe_failures, "runtime_error" = exchange_probe_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

// Two pole lines that do not touch (x 5-11 and x 15-21 on row 5), a board
// at x 13 within two tiles of the end pole of each, a caller on the first
// line, a phone on the second and one on a third line the board does not serve.
/proc/exchange_probe_run()
	for (var/x = 5 to 11 step 3)
		new /obj/structure/phoneline(locate(x, 5, 1))
	for (var/x = 15 to 21 step 3)
		new /obj/structure/phoneline(locate(x, 5, 1))
	for (var/x = 40 to 46 step 3)
		new /obj/structure/phoneline(locate(x, 5, 1))
	var/mob/living/human/exchange_probe/op = new(locate(13, 6, 1))
	var/mob/living/human/exchange_probe/far = new(locate(21, 6, 1))
	var/obj/item/weapon/telephone/switchboard/B = new(locate(13, 5, 1))
	var/obj/item/weapon/telephone/A = new(locate(5, 6, 1))
	var/obj/item/weapon/telephone/T = new(locate(21, 6, 1))
	var/obj/item/weapon/telephone/C = new(locate(43, 6, 1))
	var/list/served = B.exchange_phones()
	exchange_probe_check((A in served) && (T in served) && !(C in served) && !(B in served), "the board serves the phones on both lines beside it and no other")
	exchange_probe_check(B.patch_to(T.phonenumber) == "No caller is on the line.", "nothing to patch without a caller")
	// The caller rings the board and the operator answers.
	B.ringproc(A.phonenumber, A)
	exchange_probe_check(B.ringing && B.icon_state == "switchboard_lit", "a ringing board lights a lamp")
	B.attack_self(op)
	exchange_probe_check(B.connected == A.phonenumber && A.origincall == B && A.connected == B.phonenumber, "the operator answers the caller")
	exchange_probe_check(B.patch_to(A.phonenumber) == "That is the caller's own line.", "the caller's own number is refused")
	exchange_probe_check(B.patch_to(C.phonenumber) == "No phone at [C.phonenumber] is on the lines this board serves.", "a phone on another line is out of reach")
	exchange_probe_check(B.patch_to(T.phonenumber) == "Ringing [T.phonenumber] for the caller." && T.ringing && T.origincall == B && B.held_caller == A, "patching rings the far phone and holds the caller")
	exchange_probe_check(B.patch_to(T.phonenumber) == "A call is already being put through.", "one patch at a time")
	B.check_patch()
	exchange_probe_check(B.held_caller == A && A.origincall == B, "the caller holds while the far phone rings")
	T.attack_self(far)
	B.check_patch()
	exchange_probe_check(A.origincall == T && T.origincall == A && A.connected == T.phonenumber && T.connected == A.phonenumber, "answering joins the caller to the far phone")
	exchange_probe_check(!B.connected && !B.origincall && !B.held_caller && B.icon_state == "switchboard", "the board frees itself")
	// The two now talk directly; hang up.
	A.attack_self(op)
	exchange_probe_check(!A.connected && !T.connected && !T.origincall, "hanging up ends the joined call")
	// No answer: the operator gets the caller back.
	B.ringing = FALSE
	B.ringproc(A.phonenumber, A)
	B.attack_self(op)
	B.patch_to(T.phonenumber)
	B.patch_deadline = world.time - 1
	B.check_patch()
	exchange_probe_check(B.connected == A.phonenumber && B.origincall == A && !B.held_caller && !T.origincall, "with no answer the operator is back on the line")
	// The caller hangs up while holding.
	B.patch_to(T.phonenumber)
	A.attack_self(op)
	B.check_patch()
	exchange_probe_check(!B.held_caller && !T.origincall && !A.connected, "a caller hanging up while holding drops the patch")
	// A phone destroyed mid-call frees the one at the other end.
	A.ringing = FALSE
	A.ringproc(T.phonenumber, T)
	T.origincall = A
	A.attack_self(op)
	exchange_probe_check(A.connected && T.connected && A.origincall == T, "the two phones are on a call")
	qdel(T)
	exchange_probe_check(!A.connected && !A.origincall && !A.ringing, "destroying one phone ends the call at the other")
	// Answering a phone whose caller is gone leaves it free.
	var/obj/item/weapon/telephone/gone = new(locate(8, 6, 1))
	A.ringproc(gone.phonenumber, gone)
	qdel(gone)
	A.attack_self(op)
	exchange_probe_check(!A.connected && !A.origincall && !A.ringing, "answering a destroyed caller finds a dead line")
	// An unfastened board serves nothing.
	B.anchored = FALSE
	exchange_probe_check(!B.exchange_phones().len, "an unfastened board serves no lines")
