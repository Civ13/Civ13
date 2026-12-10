// python3 tests/ecology_spawning/run_linux.py . tests/map_copying/title_probe.dm 180
/world
	hub = ""
	hub_password = ""
	maxx = 5
	maxy = 5
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/map_title_runtime = FALSE
/world/Error(exception/e)
	map_title_runtime = TRUE
	world.log << "runtime error: [e] [e.file]:[e.line]"

/mob/living/human/map_title_probe/New()
	return

/obj/map_metadata/map_title_probe/New()
	map = src

/datum/agent_character/map_title_probe
	var/title_answer
	var/use_default = FALSE
	var/seen_default

/datum/agent_character/map_title_probe/answer_prompt(message, title, default, kind, list/choices, can_cancel)
	if (title == "Title the map")
		seen_default = default
		return use_default ? default : title_answer
	return ..()

/world/New()
	OpenPort("none")
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	new /obj/map_metadata/map_title_probe
	var/turf/spot = locate(3, 3, 1)
	var/mob/living/human/map_title_probe/artist = new(spot)
	var/datum/agent_character/map_title_probe/answers = new
	agent_characters[artist] = answers
	var/obj/item/weapon/cartography_map/chart = new(spot)
	chart.start_chart(spot)
	var/obj/item/weapon/pen/pen = new(artist)
	var/failures = 0
	for (var/text in list("Harbor", "Ash & Oak", "Label &amp; key"))
		answers.pending_choice_until = world.time + 100
		answers.pending_choice = "Title"
		answers.title_answer = text
		usr = artist
		chart.attackby(pen, artist)
		usr = null
		var/html = chart.map_html(spot)
		var/editor_html = chart.map_html(spot, TRUE)
		var/open = findtext(html, "<title>") + 7
		var/close = findtext(html, "</title>")
		var/visible_title = html_decode(copytext(html, open, close))
		var/heading = "<b>[html_encode(text)]</b>"
		var/ok = visible_title == text && findtext(html, heading) && findtext(editor_html, heading)
		if (!ok)
			failures++
		world.log << "[ok ? "PASS" : "FAIL"] expected [text] | stored [chart.name] | read title [visible_title]"
	var/stored = chart.name
	answers.use_default = TRUE
	answers.pending_choice = "Title"
	usr = artist
	chart.attackby(pen, artist)
	usr = null
	var/kept = chart.name == stored && answers.seen_default == "Label &amp; key"
	if (!kept)
		failures++
	world.log << "[kept ? "PASS" : "FAIL"] confirming the existing title preserves its spelling and stored value"
	answers.use_default = FALSE
	answers.title_answer = null
	answers.pending_choice = "Title"
	usr = artist
	chart.attackby(pen, artist)
	usr = null
	var/canceled = chart.name == stored
	if (!canceled)
		failures++
	world.log << "[canceled ? "PASS" : "FAIL"] canceling preserves the existing title"
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = failures, "runtime_error" = map_title_runtime)), "result.json")
	del(world)
