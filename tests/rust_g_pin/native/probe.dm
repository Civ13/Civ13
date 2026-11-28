// Exercises every rust_g export Civ13 calls, through the same bindings and
// argument shapes the game uses. run.py builds and runs it; see README.md.
#include "../../../code/__defines/_rust_g.dm"
#include "../../../code/datums/http.dm"

#define PROBE_CONFIG "probe-config.json"
#define PROBE_RESULTS "probe-results.json"

/var/list/probe_results = list()
/var/list/probe_config

/proc/stack_trace(msg)
	world.log << "stack_trace: [msg]"

/proc/probe_record(name, passed, detail)
	probe_results[name] = list("passed" = passed ? 1 : 0, "detail" = "[detail]")
	world.log << "[passed ? "PASS" : "FAIL"] [name]: [detail]"

/world/New()
	..()
	spawn(1)
		probe_config = json_decode(file2text(PROBE_CONFIG))
		try
			probe_run()
		catch(var/exception/e)
			probe_record("probe", FALSE, "exception [e] at [e.file]:[e.line]")
		fdel(PROBE_RESULTS)
		text2file(json_encode(probe_results), PROBE_RESULTS)
		// Leave an async request in flight so shutdown runs with HTTP work
		// pending: rust_g 3.0.0 panicked in exactly this state.
		var/datum/http_request/pending = new
		pending.prepare(RUSTG_HTTP_METHOD_GET, "[probe_config["base"]]/slow", "", list())
		pending.begin_async()
		sleep(2)
		shutdown()

/proc/probe_run()
	// The 7.1.0 release build reports 7.0.0, so only the major version is checked.
	var/list/expected = splittext(probe_config["version"], ".")
	var/list/reported = splittext(rustg_get_version(), ".")
	probe_record("version", reported.len == 3 && reported[1] == expected[1], rustg_get_version())
	probe_logging()
	probe_http()
	probe_acreplace()
	probe_png()
	var/stamp = text2num(rustg_unix_timestamp())
	probe_record("unix_timestamp", abs(stamp - probe_config["now"]) < 300, "[rustg_unix_timestamp()] vs [probe_config["now"]]")

/proc/probe_logging()
	// code/_helpers/_logging.dm: WRITE_LOG and WRITE_LOG_NO_FORMAT.
	var/path = "logs/probe.log"
	rustg_log_write(path, "formatted line", "true")
	rustg_log_write(path, "plain line", "false")
	rustg_log_write(path, "multi\nline", "true")
	rustg_log_close_all()
	var/text = file2text(path)
	var/list/lines = splittext(text, "\n")
	var/formatted = length(lines) >= 1 && findtext(lines[1], "\[") == 1 && findtext(lines[1], "] formatted line")
	probe_record("log_write format true", formatted, lines.len ? lines[1] : "(empty)")
	// "false" writes the text exactly, with no newline of its own.
	probe_record("log_write format false", length(lines) >= 2 && findtext(lines[2], "plain line\[") == 1, length(lines) >= 2 ? lines[2] : "(missing)")
	probe_record("log_write multiline", findtext(text, "multi") && findtext(text, "line"), replacetext(text, "\n", "\\n"))
	// A closed handle reopens on the next write.
	rustg_log_write(path, "after close", "false")
	rustg_log_close_all()
	probe_record("log_write after close_all", findtext(file2text(path), "after close"), "")

/proc/probe_response(datum/http_request/R, method, body, header)
	var/datum/http_response/response = R.into_response()
	if (response.error)
		return "error [response.error]"
	if (response.status_code != 200)
		return "status [response.status_code]"
	var/list/echo = json_decode(response.body)
	if (echo["method"] != uppertext(method))
		return "method [echo["method"]]"
	if (echo["body"] != body)
		return "body [echo["body"]]"
	if (header && echo["x_probe"] != header)
		return "header [echo["x_probe"]]"
	if (!islist(response.headers))
		return "no response headers"
	return null

/proc/probe_http()
	var/base = probe_config["base"]
	var/body = json_encode(list("ckey" = "probe", "text" = "café \"quoted\" <b>"))
	// Blocking, as bug_reports.dm and the transfer bridge use it.
	for (var/method in list(RUSTG_HTTP_METHOD_GET, RUSTG_HTTP_METHOD_POST, RUSTG_HTTP_METHOD_PUT))
		var/datum/http_request/R = new
		var/sent = method == RUSTG_HTTP_METHOD_GET ? "" : body
		R.prepare(method, "[base]/echo?q=a%20b", sent, list("Content-Type" = "application/json", "X-Probe" = "header-[method]"))
		R.execute_blocking()
		var/problem = probe_response(R, method, sent, "header-[method]")
		probe_record("http blocking [method]", !problem, problem || "ok")
	// An empty header list, as ToRban.dm and webhooks.dm send it.
	var/datum/http_request/plain = new
	plain.prepare(RUSTG_HTTP_METHOD_GET, "[base]/echo", "", list())
	plain.execute_blocking()
	var/plain_problem = probe_response(plain, RUSTG_HTTP_METHOD_GET, "", null)
	probe_record("http blocking no headers", !plain_problem, plain_problem || "ok")
	// Async with polling, as the transfer bridge, translator and Discord verify use it.
	var/list/requests = list()
	for (var/i in 1 to 5)
		var/datum/http_request/R = new
		R.prepare(RUSTG_HTTP_METHOD_POST, "[base]/echo", "[body][i]", list("Content-Type" = "application/json", "X-Probe" = "async-[i]"))
		R.begin_async()
		requests += R
	var/waited = 0
	for (var/datum/http_request/R in requests)
		while (!R.is_complete() && waited < 200)
			sleep(1)
			waited++
	var/async_ok = 0
	var/async_problem
	for (var/i in 1 to requests.len)
		var/problem = probe_response(requests[i], RUSTG_HTTP_METHOD_POST, "[body][i]", "async-[i]")
		if (problem)
			async_problem = problem
		else
			async_ok++
	probe_record("http async x5", async_ok == 5, async_problem || "[waited] ticks")
	// Non-200 status comes back as a response, not an error.
	var/datum/http_request/missing = new
	missing.prepare(RUSTG_HTTP_METHOD_GET, "[base]/missing", "", list())
	missing.execute_blocking()
	var/datum/http_response/missing_response = missing.into_response()
	probe_record("http 404 status", missing_response.status_code == 404, "[missing_response.status_code] [missing_response.error]")
	// A transfer agent refusal is a 200 with ok false, so its reason arrives.
	var/datum/http_request/refusal = new
	refusal.prepare(RUSTG_HTTP_METHOD_POST, "[base]/refuse", "{}", list("Content-Type" = "application/json"))
	refusal.execute_blocking()
	var/datum/http_response/refusal_response = refusal.into_response()
	var/list/refusal_answer = refusal_response.error ? null : json_decode(refusal_response.body)
	probe_record("http refusal body", islist(refusal_answer) && refusal_answer["held"] && refusal_answer["error"] == "region held", refusal_response.error || refusal_response.body)
	// A refused connection is an error string, not a crash.
	var/datum/http_request/refused = new
	refused.prepare(RUSTG_HTTP_METHOD_GET, "http://127.0.0.1:[probe_config["closed_port"]]/", "", list())
	refused.execute_blocking()
	var/datum/http_response/refused_response = refused.into_response()
	probe_record("http refused", refused_response.error || refused_response.status_code != 200, "[refused_response.error]")
	var/datum/http_request/refused_async = new
	refused_async.prepare(RUSTG_HTTP_METHOD_GET, "http://127.0.0.1:[probe_config["closed_port"]]/", "", list())
	refused_async.begin_async()
	waited = 0
	while (!refused_async.is_complete() && waited < 200)
		sleep(1)
		waited++
	var/datum/http_response/refused_async_response = refused_async.into_response()
	probe_record("http refused async", refused_async.is_complete() && (refused_async_response.error || refused_async_response.status_code != 200), "[refused_async_response.error]")
	// output_file option of /datum/http_request.
	var/datum/http_request/saved = new
	fdel("data/probe-download.txt")
	text2file("", "data/.keep")
	saved.prepare(RUSTG_HTTP_METHOD_GET, "[base]/file", "", list(), "data/probe-download.txt")
	saved.execute_blocking()
	probe_record("http output_file", file2text("data/probe-download.txt") == "downloaded body", file2text("data/probe-download.txt"))

/proc/probe_acreplace()
	// code/_helpers/dictionary.dm calls these exports directly.
	var/list/patterns = list("colour", "honour", "gaol")
	var/list/tokens = list("\[1]", "\[2]", "\[3]")
	RUSTG_CALL(RUST_G, "setup_acreplace_with_options")("probe_dictionary", json_encode(list("ascii_case_insensitive" = 1, "match_kind" = "LeftmostLongest")), json_encode(patterns), json_encode(tokens))
	var/result = RUSTG_CALL(RUST_G, "acreplace")("probe_dictionary", "The COLOUR of honour in gaol, colours")
	probe_record("acreplace with options", result == "The \[1] of \[2] in \[3], \[1]s", result)
	rustg_setup_acreplace("probe_plain", list("a", "b"), list("x", "y"))
	var/plain = rustg_acreplace("probe_plain", "abcA")
	probe_record("acreplace", plain == "xycA", plain)

/proc/probe_png()
	// code/game/mob/groups/faction_symbol.dm: grid of #RRGGBB strings.
	var/list/data = list()
	for (var/i in 1 to 32 * 32)
		data += (i == 1) ? "#FF0000" : "#FFFFFF"
	if (!fexists("data/faction_symbols"))
		text2file("", "data/faction_symbols/.keep")
	var/path = "data/faction_symbols/probe.png"
	fdel(path)
	var/result = rustg_dmi_create_png(path, "32", "32", data.Join(""))
	if (result)
		probe_record("dmi_create_png", FALSE, result)
		return
	var/icon/I = new(path)
	var/top_left = I.GetPixel(1, 32)
	var/other = I.GetPixel(2, 32)
	probe_record("dmi_create_png", I.Width() == 32 && I.Height() == 32 && top_left == "#ff0000" && other == "#ffffff", "[I.Width()]x[I.Height()] [top_left] [other]")
