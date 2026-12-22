// Player house scenarios (faction_houses.dm). The stubs above this line come
// from tests/faction_recruitment/probe.dm; run.py joins them.

/world/New()
	..()
	try
		run_probe()
	catch(var/exception/E)
		probe_failures += "runtime: [E.name] line [E.line]"
	text2file(probe_failures.len ? "FAIL: [jointext(probe_failures, "; ")]\n" : "PASS\n", "result.txt")
	del(world)

/proc/roster_row(faction, house)
	var/list/roster = map.faction_rosters()[faction]
	return islist(roster) ? roster[house] : null

/proc/run_probe()
	map = new
	config = new
	// realtime is a large float: offsets are whole hours (H) so they stay distinct.
	var/now = world.realtime
	var/H = 36000

	// A house's second character follows the faction its house is pledged to.
	var/mob/living/human/L = person("Lea", "none", "lea")
	found("Alpha", L)
	map.faction_roster_add("Alpha", "lea")
	var/mob/living/human/L2 = person("Lia", "none", "@2lea")
	map.faction_roster_touch(L2)
	check(L2.civilization == "Alpha", "kin follows the house pledge")
	check(map.faction_roster("Alpha").len == 1 && roster_row("Alpha", "lea") && !roster_row("Alpha", "@2lea"), "house holds one roster place")
	check(map.is_faction_leader(L2, "Alpha"), "kin exercises the house seat")
	check(map.faction_house_pledge("lea") == "Alpha", "pledge read from the roster")

	// A lone character is a house of one, as before.
	var/mob/living/human/R = person("Rex", "Alpha", "rex")
	map.faction_roster_touch(R)
	check(R.civilization == "Alpha" && roster_row("Alpha", "rex"), "lone member keeps its place")
	check(!map.is_faction_leader(R, "Alpha"), "other houses do not share the seat")

	// Leaving takes the whole house out, with a house cooldown.
	L2.faction_leaving_proc()
	check(L.civilization == "none" && L2.civilization == "none", "leaving moves the whole house")
	check(!roster_row("Alpha", "lea"), "leaving frees the house's place")
	check(!map.custom_civs["Alpha"][4], "leaving clears the house's seat")
	var/mob/living/human/L3 = person("Lu", "none", "@3lea")
	check(L3.faction_enrollment_block("Alpha", TRUE), "house cooldown blocks every character")

	// Joining moves the whole house.
	var/mob/living/human/O = person("Oli", "none", "oli")
	found("Beta", O)
	map.faction_roster_add("Beta", "oli")
	var/mob/living/human/A = person("Ann", "none", "ann")
	var/mob/living/human/A2 = person("Ani", "none", "@2ann")
	check(A.enroll_in_faction("Beta"), "house joins")
	check(A2.civilization == "Beta", "joining moves the whole house")
	check(roster_row("Beta", "ann") && !roster_row("Beta", "@2ann"), "joining takes one place")

	// A captive in the house blocks joining; a member elsewhere must consent.
	var/mob/living/human/K = person("Kai", "none", "kai")
	var/mob/living/human/K2 = person("Kit", "none", "@2kai")
	K2.probe_restrained = TRUE
	check(K.faction_enrollment_block("Beta", TRUE), "captive kin blocks joining")
	var/mob/living/human/M = person("Max", "none", "max")
	person("Mo", "Alpha", "@2max")
	check(M.faction_enrollment_block("Beta", FALSE), "kin in another faction must leave first")
	check(!M.faction_enrollment_block("Beta", TRUE), "a consenting switch is allowed")

	// Permissions are granted to the house.
	A.faction_house_set_perm(4, TRUE)
	check(A2.faction_perms[4] == 1, "permission reaches the whole house")

	// The seat passes between houses; the old house loses it everywhere.
	var/mob/living/human/O2 = person("Oz", "none", "@2oli")
	map.faction_roster_touch(O2)
	check(O2.civilization == "Beta" && map.is_faction_leader(O2, "Beta"), "leader's kin share the seat")
	check(map.change_faction_leader("Beta", O, A), "seat transfers to another house")
	check(map.is_faction_leader(A2, "Beta") && A2.leader, "new house holds the seat")
	check(!map.is_faction_leader(O2, "Beta") && !O2.leader && !O.leader, "old house loses the seat")
	var/mob/living/human/A3 = person("Amy", "none", "@3ann")
	map.faction_roster_touch(A3)
	check(A3.civilization == "Beta" && A3.faction_perms[4] == 1 && map.is_faction_leader(A3, "Beta"), "new character takes the house faction and powers")

	// Older saves: slot rows merge into their house; one roster per house.
	found("Gamma", person("Gus", "none", "gus"))
	var/list/rosters = map.faction_rosters()
	rosters["Alpha"]["@2zed"] = list(now - 100*H, now - 10*H)
	rosters["Alpha"]["zed"] = list(now - 200*H, now - 50*H)
	rosters["Beta"]["zed"] = list(now - 300*H, now - 5*H)
	rosters["Alpha"]["@2xia"] = list(now - 100*H, now - 10*H)
	rosters["Alpha"]["xia"] = list(now - 200*H, now - 50*H)
	rosters["Gamma"] = list("@2yan" = list(now - 100*H, now - 1*H))
	map.faction_roster_normalize()
	check(!roster_row("Alpha", "@2zed") && !roster_row("Alpha", "zed") && roster_row("Beta", "zed"), "a house keeps the roster it played last")
	var/list/xia = roster_row("Alpha", "xia")
	check(islist(xia) && xia[1] == now - 200*H && xia[2] == now - 10*H && !roster_row("Alpha", "@2xia"), "slot rows merge into the house row")
	check(roster_row("Gamma", "yan") && map.faction_house_pledge("yan") == "Gamma", "a slot-only row becomes its house's")

	// Discord, agent and managed accounts keep their places; broken keys and guests do not.
	var/list/kept_keys = list("d:123456789012345678", "agent@ada", "managed@bob")
	for (var/key in kept_keys + list("d:12", "Bad Key", "guest123"))
		rosters["Gamma"][key] = list(now - 10*H, now - 1*H)
	map.faction_roster_normalize()
	for (var/key in kept_keys)
		check(roster_row("Gamma", key), "[key] keeps its place on the roster")
	check(!roster_row("Gamma", "d:12") && !roster_row("Gamma", "Bad Key") && !roster_row("Gamma", "guest123"), "malformed and guest keys leave the roster")
