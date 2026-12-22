// Native probe of server-side chat translation (code/modules/chat/chat_translate.dm on the shared core's),
// included by tests/ecology_spawning/run_linux.py, never by the game DME. The
// translator service and the chat window are stood in for: post returns canned answers
// and deliver records what each window would receive.
/world
	hub = ""
	hub_password = ""
	maxx = 5
	maxy = 5
	maxz = 1
	turf = /turf/floor/plating
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/client/New()
	del(src)
	return

/datum/tr_window
/datum/chat_translator/civ13/tr_probe
	var/list/answers = list() // key -> list(source, translation) or null for a failure
	var/list/asked = list()
	var/list/bodies = list()
	var/list/received = list() // "window id" -> list(source, translation)
	var/model_ticks = 2
/datum/chat_translator/civ13/tr_probe/post(body)
	var/list/request = json_decode(body)
	var/key = "[request["target"]]\n[request["text"]]"
	bodies += body
	asked += key
	sleep(model_ticks)
	var/list/answer = answers[key]
	return islist(answer) ? json_encode(list("source" = answer[1], "translation" = answer[2])) : answer
/datum/chat_translator/civ13/tr_probe/deliver(C, id, source, translation)
	received["\ref[C] [id]"] = list(source, translation)

var/tr_failures = 0
var/tr_runtime_error = FALSE
/proc/tr_check(condition, label)
	if (!condition)
		tr_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	tr_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/tr_ask(datum/chat_translator/civ13/tr_probe/T, W, id, lang, text)
	T.handle_topic(W, list("chat_translate" = "[id]", "lang" = lang, "text" = text))

/proc/tr_got(datum/chat_translator/civ13/tr_probe/T, W, id)
	return T.received["\ref[W] [id]"]

/proc/tr_checks()
	var/ooc_sender = chat_translate_ooc_sender("Visible_Alias")
	var/tagged = chat_translate_mark("hola amigo", TRUE, ooc_sender, TRUE)
	tr_check(ooc_sender == "ooc_visiblealias" && findtext(tagged, "data-chat-translate-sender='ooc_visiblealias'") && findtext(tagged, ">hola amigo</span>"), "OOC marker carries the displayed alias separately from the spoken body")
	var/garbled = chat_translate_mark("h*la", FALSE, ooc_sender)
	tr_check(findtext(garbled, "chat-notr") && !findtext(garbled, "data-chat-translate-sender"), "garbled chat has neither a sender marker nor a translate affordance")
	config = new
	var/datum/chat_translator/civ13/tr_probe/T = new
	var/datum/tr_window/A = new
	var/datum/tr_window/B = new

	// Off without an address: still answers, never asks the translator.
	tr_ask(T, A, 1, "en", "hola amigo")
	tr_check(!T.asked.len && islist(tr_got(T, A, 1)) && tr_got(T, A, 1)[2] == "", "off: answered empty, translator not asked")
	config.chat_translate_url = "http://127.0.0.1:55581/"
	tr_check(T.enabled(), "on with an address")

	// Bad requests are ignored.
	tr_ask(T, A, 0, "en", "hola")
	tr_ask(T, A, 2, "xx", "hola")
	tr_ask(T, A, "2.5", "en", "hola")
	tr_check(T.received.len == 1, "bad id or language gets no answer")

	// English for an English reader never reaches the model.
	tr_ask(T, A, 3, "en", "the storm is coming, get inside")
	tr_check(!T.asked.len && tr_got(T, A, 3)[2] == "", "English line skipped for English readers")
	tr_ask(T, A, 4, "en", "!!! 123")
	tr_check(!T.asked.len && tr_got(T, A, 4)[2] == "", "no letters: skipped")

	// A Spanish line: one model call shared by two readers, cached after.
	T.answers["en\nhola amigo"] = list("es", "hello friend")
	tr_ask(T, A, 5, "en", "hola amigo")
	tr_ask(T, B, 1, "en", "hola amigo")
	sleep(10)
	tr_check(T.asked.len == 1, "two readers, one translator call")
	tr_check(tr_got(T, A, 5)[1] == "es" && tr_got(T, A, 5)[2] == "hello friend", "first reader gets the translation")
	tr_check(tr_got(T, B, 1)[2] == "hello friend", "second reader gets it too")
	tr_ask(T, B, 2, "en", "hola amigo")
	tr_check(T.asked.len == 1 && tr_got(T, B, 2)[2] == "hello friend", "repeat answered from the cache")

	// A cold pair answers without translating, then warms for an identical later line.
	var/cold_key = "de\nhola mundo"
	T.answers[cold_key] = "{\"source\":\"es\",\"translation\":\"\"}"
	var/before_cold = T.asked.len
	T.failures = 2
	tr_ask(T, A, 12, "de", "hola mundo")
	sleep(10)
	tr_check(T.asked.len == before_cold + 1 && islist(tr_got(T, A, 12)) && tr_got(T, A, 12)[2] == "", "cold pair delivers the original without a translation")
	tr_check(!T.cache.has(cold_key) && !T.failures && !T.paused_until, "cold reply is not cached or counted as a failure")
	T.answers[cold_key] = "{\"source\":\"es\",\"translation\":\"hallo welt\"}"
	tr_ask(T, A, 13, "de", "hola mundo")
	sleep(10)
	tr_check(T.asked.len == before_cold + 2 && islist(tr_got(T, A, 13)) && tr_got(T, A, 13)[2] == "hallo welt", "identical new line is translated after the pair warms")
	tr_ask(T, B, 3, "de", "hola mundo")
	tr_check(T.asked.len == before_cold + 2 && islist(tr_got(T, B, 3)) && tr_got(T, B, 3)[2] == "hallo welt", "warm translation is cached")

	// A reply explicitly identified as already in its target language stays cacheable.
	var/same_key = "de\nguten morgen"
	T.answers[same_key] = "{\"source\":\"DE\",\"translation\":\"\"}"
	var/before_same = T.asked.len
	tr_ask(T, A, 14, "de", "guten morgen")
	sleep(10)
	tr_ask(T, B, 4, "de", "guten morgen")
	tr_check(T.asked.len == before_same + 1 && islist(tr_got(T, B, 4)) && tr_got(T, B, 4)[2] == "", "same-language empty answer is cached")

	// Accented text is never taken for English; English for a German reader goes to the model.
	T.answers["en\ncafé por favor"] = list("es", "coffee please")
	T.answers["de\nthe storm is coming"] = list("en", "der Sturm kommt")
	tr_ask(T, A, 6, "en", "café por favor")
	tr_ask(T, A, 7, "de", "the storm is coming")
	sleep(10)
	tr_check(tr_got(T, A, 6)[2] == "coffee please", "accented line translated")
	tr_check(tr_got(T, A, 7)[2] == "der Sturm kommt", "English translated for a German reader")

	// A failed call answers empty; three in a row pause translation.
	tr_ask(T, A, 8, "en", "bonjour un")
	tr_ask(T, A, 9, "en", "bonjour deux")
	tr_ask(T, A, 10, "en", "bonjour trois")
	sleep(20)
	tr_check(tr_got(T, A, 8)[2] == "" && tr_got(T, A, 10)[2] == "", "failures answered empty")
	tr_check(world.time < T.paused_until, "three failures pause translation")
	var/before = T.asked.len
	tr_ask(T, A, 11, "en", "bonjour quatre")
	tr_check(T.asked.len == before && tr_got(T, A, 11)[2] == "", "paused: answered empty, translator not asked")
	T.paused_until = 0

	// Per-window limit.
	T.rate_window = world.time
	T.rate = null
	// Plain English lines for an English reader cost the translator nothing
	// and do not use up the allowance (busy chat in automatic mode).
	for (var/i in 1 to 45)
		tr_ask(T, B, 100 + i, "en", "the line [i] is english")
	tr_check(!length(T.rate) && tr_got(T, B, 145) && tr_got(T, B, 145)[2] == "", "English lines do not count against the limit")
	for (var/i in 1 to 45)
		T.answers["en\nlinea [i] del rio"] = list("es", "line [i] of the river")
		tr_ask(T, B, 200 + i, "en", "linea [i] del rio")
	tr_check(tr_got(T, B, 245) && tr_got(T, B, 245)[2] == "" && T.rate[REF(B)] == 40, "a window is limited to 40 a minute")
	sleep(120)
	tr_check(tr_got(T, B, 240) && tr_got(T, B, 240)[2] == "line 40 of the river", "lines inside the limit are translated")

	// Translate chat modes (Val, 2026-11-29); stand-in windows are never off.
	tr_check(T.clean_mode("off") == "off" && T.clean_mode("demand") == "demand" && T.clean_mode("auto") == "auto", "the three modes are known")
	tr_check(T.clean_mode("on") == "" && T.clean_mode(null) == "", "anything else is no mode")
	tr_check(T.clean_scope("all") == "all" && T.clean_scope("selected") == "selected", "both saved speaker scopes are accepted")
	tr_check(T.clean_scope("any") == "" && T.clean_scope(null) == "", "unknown and legacy absent scopes are not applied")
	tr_check(T.clean_language_choice("system") == "system" && T.clean_language_choice("en") == "en", "save symbolic System and explicit English choices")
	tr_check(T.clean_language_choice("zz") == "" && !T.languages["system"], "reject unknown choices and do not send System to the provider")
	tr_check(T.reader_choice(B)[1] == "", "a stand-in window has no saved choice")

	// Queue limit: the oldest waiting text is dropped and answered empty.
	T.model_ticks = 50
	T.rate = null
	var/list/readers = list()
	for (var/i in 1 to 45)
		var/datum/tr_window/R = new
		readers += R
		tr_ask(T, R, 1, "fr", "ligne numero [i]")
	tr_check(T.queue.len == 40 && T.dropped == 4, "queue bounded ([T.queue.len] waiting, [T.dropped] dropped)")
	tr_check(islist(tr_got(T, readers[2], 1)) && !tr_got(T, readers[45], 1), "dropped line answered, newest still waiting")
	T.model_ticks = 0
	T.queue = null
	T.waiting = null

	// Request body and reply parsing.
	var/list/decoded = json_decode(T.bodies[1])
	tr_check(decoded["text"] == "hola amigo" && decoded["target"] == "en" && decoded.len == 2, "only the text and the language are sent")
	var/list/r = T.parse_reply("{\"source\":\"ES\",\"translation\":\" hallo \"}", "de", "hola")
	tr_check(r && r[1] == "es" && r[2] == "hallo", "reply parsed")
	r = T.parse_reply("{\"source\":\"de\",\"translation\":\"hola\"}", "de", "hola")
	tr_check(r && r[2] == "", "same language gives no translation")
	r = T.parse_reply("{\"source\":\"und\",\"translation\":\"\"}", "de", "hmm")
	tr_check(r && r[2] == "", "undetected language gives no translation")
	tr_check(isnull(T.parse_reply("not json", "de", "x")), "bad reply is a failure")
	tr_check(isnull(T.parse_reply("\"nope\"", "de", "x")) && isnull(T.parse_reply("{\"error\":\"failed\"}", "de", "x")), "bad content is a failure")
	tr_check(istype(chat_translator(), /datum/chat_translator/civ13), "the game's own translator answers the chat window")
	var/started = world.timeofday
	tr_check(isnull(core_hooks().http_post("http://127.0.0.1:9/translate", "{}", null)) && world.timeofday - started < 100, "a missing service is no answer, soon")

/world/New()
	OpenPort("none")
	try
		tr_checks()
	catch(var/exception/e)
		tr_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = tr_failures, "runtime_error" = tr_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
