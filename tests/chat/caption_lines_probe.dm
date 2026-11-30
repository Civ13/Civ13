// Headless regression check for the real caption splitter. Rendering, timing,
// and rapid chat bursts still need a client with two visible speakers.
/world
	hub = ""
	hub_password = ""
	maxx = 1
	maxy = 1
	maxz = 1
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/world/New()
	OpenPort("none")
	spawn(0)
		var/failures = 0
		var/list/lines = speech_caption_lines("All clear.")
		failures += caption_check(lines.len == 1 && lines[1] == "All clear.", "Short speech fits without another frame")
		lines = speech_caption_lines("Wait! The mooring line is loose.")
		failures += caption_check(lines.len == 2 && lines[1] == "Wait!" && lines[2] == "The mooring line is loose.", "A natural pause preserves both phrases")
		lines = speech_caption_lines("<b>Hold &amp; wait.</b> Alex said &lt;go&gt;.")
		failures += caption_check(lines.len == 1 && lines[1] == "Hold & wait. Alex said <go>.", "Maptext splits decoded text, never fragments of HTML")
		lines = speech_caption_lines("船船船船船船船船船船船船船船船船船船船船船船船船船船船船船船")
		failures += caption_check(lines.len == 2 && "[lines[1]][lines[2]]" == "船船船船船船船船船船船船船船船船船船船船船船船船船船船船船船", "A long unbroken word can wrap without splitting UTF-8 bytes")
		lines = speech_caption_lines("Look at the ship on the left. It has already set sail and probably will not be back until tomorrow.")
		failures += caption_check(lines.len == 2 && copytext_char(lines[2], -1) == "…", "Caption overflow is marked, with no third line")
		text2file(json_encode(list("failures" = failures)), "result.json")
		del(world)

/proc/caption_check(condition, label)
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
	return condition ? 0 : 1
