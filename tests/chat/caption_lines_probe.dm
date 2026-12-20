// Headless regression check for the real caption splitter. Rendering, timing,
// and rapid chat bursts still need a client with two visible speakers.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 3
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
		failures += caption_check(speech_captions_overlap(locate(2, 2, 1), locate(3, 2, 1)), "Captions over speakers side by side would overlap")
		failures += caption_check(speech_captions_overlap(locate(2, 1, 1), locate(5, 2, 1)), "Captions three tiles apart and a row off still overlap")
		failures += caption_check(!speech_captions_overlap(locate(1, 2, 1), locate(5, 2, 1)), "Captions four tiles apart stay where they are")
		failures += caption_check(!speech_captions_overlap(locate(2, 2, 1), locate(2, 2, 1)), "A speaker never moves out of their own way")
		var/mob/caption_speaker/speaker = new
		failures += caption_check(speaker.say_test("Café?") == "1", "Accented questions select the question bubble")
		failures += caption_check(speaker.say_test("<span><b>Go!!</b></span>") == "2", "Styled exclamations select the exclamation bubble")
		failures += caption_check(speaker.say_quote("船?") == "asks", "Multibyte questions keep their speech verb")
		failures += caption_check(speaker.say_test("Café.") == "0", "Accented statements select the ordinary bubble")
		text2file(json_encode(list("failures" = failures)), "result.json")
		del(world)

/proc/caption_check(condition, label)
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
	return condition ? 0 : 1

/mob/caption_speaker/New()
	return
