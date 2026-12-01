// Links between a body's colonies (code/modules/space/space_body_links.dm):
// the real plan files are read, every link holds both ways, a bad plan adds
// nothing, and a link opens only while the colony beyond is in the group.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf/floor/dirt
	area = /area/caribbean
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/body_failures = 0
var/body_runtime_error = FALSE
/proc/body_check(condition, label)
	if (!condition)
		body_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	body_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/body_checks()
	var/list/all = space_body_links_all()
	var/list/moon = all["moon"]
	var/list/moon2 = all["moon2"]
	body_check(islist(moon) && islist(moon["east"]) && islist(moon["east"]["moon2"]) && moon["east"]["moon2"][1] == 0 && moon["east"]["moon2"][2] == 1, "the Moon's plan file links moon east to moon2")
	body_check(islist(moon2) && islist(moon2["west"]) && islist(moon2["west"]["moon"]), "the link holds both ways")
	var/list/into = list()
	var/list/bad = list("colonies" = list("a" = list(), "b" = list()), "links" = list(list("from" = "a", "side" = "east", "to" = "b"), list("from" = "a", "side" = "up", "to" = "b")))
	body_check(!space_body_links_add(into, bad) && !into.len, "a plan with a bad link adds nothing")
	var/list/stretched = list("colonies" = list("a" = list(), "b" = list()), "links" = list(list("from" = "a", "side" = "north", "to" = "b", "stretch" = list(0.2, 0.6), "to_stretch" = list(0.1, 0.5))))
	body_check(space_body_links_add(into, stretched) && into["a"]["north"]["b"][1] == 0.2 && into["b"]["south"]["a"][2] == 0.5, "stretches are kept each way")
	body_check(!space_body_links_add(list(), list("colonies" = list("a" = list()), "links" = list(list("from" = "a", "side" = "east", "to" = "a")))), "a colony cannot link to itself")
	// Not in the group: no edge opens.
	shard_group.peers = list()
	body_check(isnull(space_body_links("moon")), "no link while moon2 is not in the group")
	shard_group.peers = list("moon2" = list("name" = "Mare Serenitatis"))
	var/list/open = space_body_links("moon")
	body_check(islist(open) && islist(open["east"]) && islist(open["east"]["moon2"]), "the link opens once moon2 is in the group")
	body_check(isnull(space_body_links("mars")), "a region in no plan has no links")
	body_check(!body_runtime_error, "no runtime errors")

/proc/body_run()
	try
		body_checks()
	catch(var/exception/e)
		body_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = body_failures, "runtime_error" = body_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	spawn(0)
		body_run()
