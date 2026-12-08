// Synthetic game records only. Check that the paper describes the cards actually searched.
/world
	hub = ""
	hub_password = ""
	maxx = 14
	maxy = 12
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/register_report_probe/New()
	map = src

/mob/living/human/register_report_probe/New()
	icon_update = FALSE
	hand = FALSE

var/register_checks = 0
var/register_failures = 0
var/register_runtime = FALSE

/proc/register_check(result, label)
	register_checks++
	if (!result)
		register_failures++
	world.log << "[result ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	register_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		movementMachine = new
		new /obj/map_metadata/register_report_probe
		register_search_checks()
	catch(var/exception/e)
		register_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = register_checks, "failures" = register_failures, "runtime_error" = register_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/register_test_card(atom/where, subject, pattern)
	var/obj/item/weapon/forensics/sample/print/card = new(where)
	card.subject = subject
	card.evidence = list("fixture" = pattern)
	return card

/proc/register_search_checks()
	var/turf/site = locate(5, 5, 1)
	var/turf/feet = locate(5, 4, 1)
	var/obj/structure/filingcabinet/fingerprints/cabinet = new(site)
	var/mob/living/human/register_report_probe/H = new(feet)
	var/obj/item/weapon/forensics/sample/print/lifted = register_test_card(H, null, "bbbbbbbb")
	var/obj/item/weapon/forensics/sample/print/first = register_test_card(cabinet, "First fixture", "aaaaaaaa")
	var/obj/item/weapon/forensics/sample/print/second = register_test_card(feet, "Second fixture", "bbbbbbbb")
	H.r_hand = lifted
	spawn(1)
		second.forceMove(cabinet)
	cabinet.attackby(lifted, H)
	var/obj/item/weapon/paper/report = locate() in site
	register_check(report && findtext(report.info, "Second fixture"), "a card filed during the search is included in its result")
	register_check(report && findtext(report.info, "Cards on file: 2") && findtext(report.court_evidence?["facts"], "Cards on file: 2"), "the paper and its evidence record both count the two cards actually searched")
	if (report)
		qdel(report)
	spawn(1)
		first.forceMove(feet)
		second.forceMove(feet)
	cabinet.attackby(lifted, H)
	register_check(!(locate(/obj/item/weapon/paper) in site), "emptying the register during the search does not print a misleading no-match report")
	for (var/obj/item/weapon/paper/earlier in site)
		qdel(earlier)
	second.forceMove(cabinet)
	cabinet.attackby(lifted, H)
	report = locate() in site
	register_check(report && findtext(report.info, "Cards on file: 1") && findtext(report.info, "Second fixture"), "a normal search with an unchanged register still prints the one matching card")
