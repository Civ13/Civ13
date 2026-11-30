// Shared preferences fixture: the real preferences loader and shared file
// writer in a fake shard group. The world runs in <group>/europe with the
// mainland gaia and a gateway beside it. No client joins.
/world
	hub = ""
	hub_password = ""
	maxx = 5
	maxy = 5
	maxz = 1
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Topic(T, addr, master, key)
	return "Closed shared preferences fixture"

var/global/list/shared_prefs_probe_checks = list()
var/global/list/shared_prefs_probe_failed = list()
var/global/shared_prefs_probe_runtime_error = FALSE

/world/Error(exception/E)
	shared_prefs_probe_runtime_error = TRUE
	world.log << "Unexpected fixture runtime: [E] at [E.file]:[E.line]"
	return ..()

/proc/shared_prefs_probe_check(label, passed)
	shared_prefs_probe_checks += list(list("label" = label, "passed" = !!passed))
	if (!passed)
		shared_prefs_probe_failed += label

/proc/shared_prefs_probe_prefs(account)
	var/datum/preferences/P = new
	P.client_ckey = account
	P.load_preferences()
	return P

/proc/shared_prefs_probe_run()
	shard_group.enabled = FALSE
	shared_prefs_probe_check("lone/no_shared_file", isnull(shared_prefs_path("alice")))
	text2file("alice;tutorial_state=2|||", "SQL/charprefs.txt")
	text2file("bob;tutorial_state=2|||", "SQL/charprefs.txt")
	var/datum/preferences/P = shared_prefs_probe_prefs("bob")
	shared_prefs_probe_check("lone/reads_charprefs", P.tutorial_state == 2)

	shard_group.enabled = TRUE
	shard_group.region = "europe"
	shard_group.mainland = "gaia"
	shard_group.kind = "SURFACE"
	shard_group.order = list("gaia", "gateway", "asia")
	shard_group.peers = list("gaia" = list("kind" = "SURFACE"), "gateway" = list("kind" = "GATEWAY"), "asia" = list("kind" = "SURFACE"))
	shared_prefs_probe_check("group/path", shared_prefs_path("alice") == "../shared-prefs/a/alice.txt")
	shared_prefs_probe_check("group/bad_account", isnull(shared_prefs_path("../x")) && isnull(shared_prefs_path("Alice")))

	// Before the shared file: the mainland's row wins over this region's.
	text2file("alice;tutorial_state=3&UI_style=Midnight|||", "../gaia/SQL/charprefs.txt")
	text2file("carol;tutorial_state=3|||", "../asia/SQL/charprefs.txt")
	text2file("dave;tutorial_state=2|||", "../gateway/SQL/charprefs.txt")
	P = shared_prefs_probe_prefs("alice")
	shared_prefs_probe_check("seed/mainland_first", P.tutorial_state == 3 && P.UI_style == "Midnight")
	P = shared_prefs_probe_prefs("bob")
	shared_prefs_probe_check("seed/own_region", P.tutorial_state == 2)
	P = shared_prefs_probe_prefs("carol")
	shared_prefs_probe_check("seed/other_land", P.tutorial_state == 3)
	P = new
	P.client_ckey = "dave"
	shared_prefs_probe_check("seed/never_gateway", !P.preferences_exist(P.stored_charprefs()))

	// Writing: created with its folder, replaced in place, no temp left.
	shared_prefs_probe_check("write/created", write_shared_prefs("alice", "alice;tutorial_state=2&tutorial_done={move|hud}") && fexists("../shared-prefs/a/alice.txt"))
	shared_prefs_probe_check("write/replaced", write_shared_prefs("alice", "alice;tutorial_state=2&tutorial_done={move|hud|atlas}") && findtext(file2text("../shared-prefs/a/alice.txt"), "atlas"))
	shared_prefs_probe_check("write/no_temp", length(flist("../shared-prefs/a/")) == 1)

	// The shared file wins over every regional row once it exists.
	P = shared_prefs_probe_prefs("alice")
	shared_prefs_probe_check("load/shared_wins", P.tutorial_state == 2 && P.UI_style == initial(P.UI_style))
	shared_prefs_probe_check("load/lists", islist(P.tutorial_done) && P.tutorial_done.len == 3 && P.tutorial_done[3] == "atlas")

	// A cached datum reloads what another region wrote and keeps runtime state.
	P.muted = 4
	P.last_ip = "1.2.3.4"
	write_shared_prefs("alice", "alice;tutorial_state=3&tutorial_done={move}")
	P.load_preferences()
	shared_prefs_probe_check("reload/picks_up_changes", P.tutorial_state == 3 && P.tutorial_done.len == 1)
	shared_prefs_probe_check("reload/keeps_runtime", P.muted == 4 && P.last_ip == "1.2.3.4" && P.client_ckey == "alice")

	// The gateway reads, never writes.
	shard_group.kind = "GATEWAY"
	shared_prefs_probe_check("gateway/refused", !write_shared_prefs("alice", "alice;tutorial_state=1"))
	P = shared_prefs_probe_prefs("alice")
	shared_prefs_probe_check("gateway/reads", P.tutorial_state == 3)

/world/New()
	OpenPort("none")
	shared_prefs_probe_run()
	text2file(json_encode(list("commit" = world.params["tested_commit"], "check_count" = shared_prefs_probe_checks.len, "failed_labels" = shared_prefs_probe_failed, "runtime_error" = shared_prefs_probe_runtime_error, "checks" = shared_prefs_probe_checks)), "result.json")
	world.log << "COMPLETE shared preferences fixture"
	del(world)
