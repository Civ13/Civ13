// Native admin href token and proc-call guard probe, included by
// tests/ecology_spawning/run_linux.py, never by the game DME. It drives
// code/modules/admin/href_token.dm.
/world
	hub = ""
	hub_password = ""
	maxx = 1
	maxy = 1
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
var/token_failures = 0
var/token_runtime_errors = 0
/proc/token_check(condition, label)
	if (!condition)
		token_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	token_runtime_errors++
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/token_probe_add(a, b)
	return a + b
/proc/token_probe_broken_step()
	var/list/nothing = null
	nothing.len = 3
	return 1
/// As in normal play, the caller of a proc that hits a runtime error carries on.
/proc/token_probe_carries_on()
	token_probe_broken_step()
	return 42
/datum/token_probe_target/proc/triple(n)
	return n * 3

/world/New()
	OpenPort("none")
	config = new /datum/configuration
	token_checks()
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = token_failures, "runtime_errors_seen" = token_runtime_errors, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/token_checks()
	// ---- the token ----
	var/first = GenerateToken()
	var/second = GenerateToken()
	var/strong = length(first) == 64 && !findtext(first, "weak:")
	var/weak = findtext(first, "weak:") == 1 && length(first) >= 37
	world.log << "token source: [strong ? "rust-g ChaCha20" : "marked weak fallback (rust-g not loaded here)"]"
	token_check(strong || weak, "a token is 64 hex characters, or the marked weak fallback when rust-g is missing")
	token_check(first != second, "two tokens differ")
	token_check(token_runtime_errors == 0, "making a token raises no runtime error, with or without rust-g")

	// ---- the guarded call ----
	token_check(AdminProcCall(null, "token_probe_add", list(2, 3)) == 5, "a global proc is called by its bare name")
	token_check(AdminProcCall(null, "/proc/token_probe_add", list(4, 5)) == 9, "a global proc is called by its full path")
	var/datum/token_probe_target/target = new
	token_check(AdminProcCall(target, "triple", list(7)) == 21, "a proc is called on a target")
	token_check(AdminProcCall(target, "triple") == 0, "a call without an argument list still runs")
	token_check(token_runtime_errors == 0, "none of those calls raised a runtime error")

	token_check(isnull(AdminProcCall(null, "token_probe_no_such_proc", list())), "a global proc that does not exist returns null")
	token_check(token_runtime_errors == 0, "and is refused with a message, not a runtime error")

	var/before = token_runtime_errors
	token_check(AdminProcCall(null, "token_probe_carries_on", list()) == 42, "a runtime error inside the called proc leaves its caller running, as in normal play")
	token_check(token_runtime_errors == before + 1, "and that error reaches the runtime log")

	before = token_runtime_errors
	token_check(isnull(AdminProcCall(target, "token_probe_no_such_proc", list())), "a call that cannot be made returns null")
	token_check(token_runtime_errors == before + 1, "and its error reaches the runtime log")
	token_check(AdminProcCall(null, "token_probe_add", list(1, 1)) == 2, "the next call after a failed one still runs")
	token_check(!IsAdminAdvancedProcCall(), "nothing is left marked as an admin proc call afterwards")

	// ---- the link check ----
	GLOB.href_token = GenerateToken()
	var/datum/admins/holder = new("Probe Admin", 1, "tokenprobe")
	token_check(holder.href_token && holder.href_token != GLOB.href_token, "an admin gets a token of their own")
	token_check(admin_datums["tokenprobe"] == holder, "the admin datum was made outside a proc-browser call")

	token_check(AdminHrefKind(list("_src_" = "holder", "admin_token" = "x", "adminmoreinfo" = "ref")) == "adminmoreinfo", "a link is named by its first action key")
	token_check(AdminHrefKind(list("src" = "ref", "<b>bold</b>" = "1")) == "&lt;b&gt;bold&lt;/b&gt;", "a link's name is made safe to show")
	token_check(length(AdminHrefKind(list("[add_zero("", 90)]" = "1"))) == 40, "a link's name is cut to 40 characters")
	token_check(AdminHrefKind(list("_src_" = "vars")) == "no action", "a link with no action key is named as such")

	token_check(isnull(admin_href_reported_kinds), "nothing is reported before the first click")
	token_check(holder.CheckAdminHref("_src_=vars;Vars=1", list("_src_" = "vars", "Vars" = "1")) == TRUE, "report-only: a click with no token is allowed")
	token_check(admin_href_reported_kinds.len == 1, "and its kind is reported")
	for (var/i in 1 to 50)
		holder.CheckAdminHref("_src_=vars;Vars=[i]", list("_src_" = "vars", "Vars" = "[i]"))
	token_check(admin_href_reported_kinds.len == 1, "fifty more clicks of the same kind are not reported again")
	holder.CheckAdminHref("_src_=holder;adminmoreinfo=1", list("_src_" = "holder", "adminmoreinfo" = "1"))
	token_check(admin_href_reported_kinds.len == 2, "another kind of link is reported once")
	token_check(holder.CheckAdminHref("x", list("_src_" = "vars", "admin_token" = "wrong", "Vars" = "1")) == TRUE, "report-only: a click with a bad token is allowed")
	token_check(admin_href_reported_kinds.len == 3, "and reported apart from the same link with no token")

	var/reported = admin_href_reported_kinds.len
	token_check(holder.CheckAdminHref("x", list("_src_" = "vars", "admin_token" = holder.href_token, "Vars" = "1")) == TRUE, "a click with the admin's own token passes")
	token_check(holder.CheckAdminHref("x", list("_src_" = "vars", "admin_token" = GLOB.href_token, "Vars" = "1")) == TRUE, "a click with the round's token passes")
	token_check(admin_href_reported_kinds.len == reported, "and neither is reported")

	for (var/i in 1 to 400)
		holder.CheckAdminHref("x", list("_src_" = "vars", "kind[i]" = "1"))
	token_check(admin_href_reported_kinds.len == 300, "the list of reported kinds stops at 300")

	config.admin_href_tokens_enforced = TRUE
	token_check(holder.CheckAdminHref("x", list("_src_" = "vars", "Vars" = "1")) == FALSE, "enforced: a click with no token is refused")
	token_check(holder.CheckAdminHref("x", list("_src_" = "vars", "admin_token" = "wrong", "Vars" = "1")) == FALSE, "enforced: a click with a bad token is refused")
	token_check(holder.CheckAdminHref("x", list("_src_" = "vars", "admin_token" = holder.href_token, "Vars" = "1")) == TRUE, "enforced: a click with the admin's own token passes")
	config.admin_href_tokens_enforced = FALSE
