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

	// Other account files: seeded from the mainland, then kept beside the regions.
	shard_group.name = "Europe"
	var/savefile/legacy = new("../gaia/data/player_saves/a/alice/sketches.sav")
	legacy["codes"] << list()
	legacy = null
	var/datum/design_sketchbook/B = design_sketchbook_for("alice")
	shared_prefs_probe_check("sketches/seeded_shared", B.file_path() == "../shared-accounts/sketches/a/alice.sav" && fexists("../shared-accounts/sketches/a/alice.sav"))
	design_sketchbook_arrived("alice")
	shared_prefs_probe_check("sketches/dropped_on_arrival", B.dropped && !B.save() && design_sketchbook_for("alice") != B)

	GLOB.sticker_collections = list() // the global datum is not built in this fixture
	shard_group.enabled = FALSE
	var/legacy_stickers = "SQL/collectibles.txt"
	save_sticker_collection("erin", list("s2", "", "s1", "s2"))
	var/list/sticker_rows = file2list(legacy_stickers)
	var/list/album = load_sticker_collection("erin")
	shared_prefs_probe_check("stickers/legacy_appends_ordered_unique_ids", sticker_rows[1] == "erin;s2;s1" && album.len == 2 && album[1] == "s2" && album[2] == "s1")

	fdel(legacy_stickers)
	text2file("alice;gift\nerin;old\nerin;duplicate\nbob;kept", legacy_stickers)
	save_sticker_collection("erin", list("s3"))
	sticker_rows = file2list(legacy_stickers)
	shared_prefs_probe_check("stickers/legacy_replaces_duplicates_in_place", sticker_rows.len >= 3 && sticker_rows[1] == "alice;gift" && sticker_rows[2] == "erin;s3" && sticker_rows[3] == "bob;kept")

	save_sticker_collection("erin", list())
	sticker_rows = file2list(legacy_stickers)
	shared_prefs_probe_check("stickers/legacy_clear_keeps_empty_row", sticker_rows.len >= 3 && sticker_rows[1] == "alice;gift" && sticker_rows[2] == "erin" && sticker_rows[3] == "bob;kept" && !length(load_sticker_collection("erin")))

	shard_group.enabled = TRUE
	text2file("erin;s1;s2", "../gaia/SQL/collectibles.txt")
	album = load_sticker_collection("erin")
	shared_prefs_probe_check("stickers/seeded", album.len == 2 && album[2] == "s2")
	save_sticker_collection("erin", list("s1", "s2", "s3"))
	album = load_sticker_collection("erin")
	var/shared_stickers = "../shared-accounts/stickers/e/erin.txt"
	sticker_rows = fexists(shared_stickers) ? file2list(shared_stickers) : list()
	shared_prefs_probe_check("stickers/shared_file", album.len == 3 && sticker_rows.len && sticker_rows[1] == "erin;s1;s2;s3" && !findtext(file2text("../gaia/SQL/collectibles.txt"), "s3"))
	save_sticker_collection("erin", list())
	sticker_rows = file2list(shared_stickers)
	shared_prefs_probe_check("stickers/shared_clear_prevents_legacy_fallback", sticker_rows[1] == "erin" && !length(load_sticker_collection("erin")))

	text2file(json_encode(list("frank" = list("score" = 10, "at" = num2text(world.realtime, 12)))), "../gaia/data/nomad_reputation.json")
	shared_prefs_probe_check("nomad/seeded", nomad_rep_score("frank") == 10)
	shared_prefs_probe_check("nomad/saved_shared", nomad_rep_record("frank", "trade") == 11 && fexists("../shared-accounts/nomad_reputation/f/frank.json"))
	account_file_write("../shared-accounts/nomad_reputation/f/frank.json", json_encode(list("score" = -9, "at" = num2text(world.realtime, 12))))
	account_files_arrived("frank")
	shared_prefs_probe_check("nomad/reread_on_arrival", nomad_rep_score("frank") == -9)

	text2file(json_encode(list("gina" = list("name" = "Valithor", "title" = "The Weaver"))), "../gaia/data/divine_identities.json")
	var/list/gods = divine_identities_load()
	shared_prefs_probe_check("divine/seeded", islist(gods["gina"]) && fexists("../shared-accounts/divine_identities.json"))
	account_file_write("../shared-accounts/divine_identities.json", json_encode(list("hank" = list("name" = "Orun"))))
	gods = divine_identities_load(TRUE)
	shared_prefs_probe_check("divine/reread_when_changed", islist(gods["hank"]) && !gods["gina"])

	shared_prefs_probe_check("bed/shared_path", persistence_bed_notice_path("alice") == "../shared-accounts/bed-notices/bed-alice.pending")
	persistence_queue_bed_notice("alice", "Bob")
	shared_prefs_probe_check("bed/names_region", findtext(persistence_bed_notice_message(file2text("../shared-accounts/bed-notices/bed-alice.pending")), "bed in Europe"))

	// Toggles: one that is off by default and turned on must be saved, and one
	// turned back on elsewhere must not stay off in a world that remembers it off.
	P = shared_prefs_probe_prefs("alice")
	shared_prefs_probe_check("toggles/defaults", ("CHAT_TOOC" in P.preferences_enabled) && ("SQUARE_VIEW" in P.preferences_disabled) && !P.toggles_turned_on().len)
	P.preferences_enabled += "SQUARE_VIEW"
	P.preferences_disabled -= "SQUARE_VIEW"
	shared_prefs_probe_check("toggles/turned_on_listed", json_encode(P.toggles_turned_on()) == "\[\"SQUARE_VIEW\"]")
	write_shared_prefs("alice", "alice;preferences_disabled={CHAT_OOC}&toggles_on={SQUARE_VIEW}&cursor=icons/effects/red_cursors.dmi&map_icon_size=64&map_zoom_mode=blur")
	P = shared_prefs_probe_prefs("alice")
	shared_prefs_probe_check("toggles/turned_on_loaded", ("SQUARE_VIEW" in P.preferences_enabled) && !("SQUARE_VIEW" in P.preferences_disabled) && !("CHAT_OOC" in P.preferences_enabled))
	shared_prefs_probe_check("cursor/loaded_as_file", isfile(P.cursor) && P.cursor == 'icons/effects/red_cursors.dmi')
	shared_prefs_probe_check("map_scale/loaded", P.map_icon_size == 64 && P.map_zoom_mode == "blur")
	write_shared_prefs("alice", "alice;preferences_disabled={}&toggles_on={}")
	P.load_preferences()
	shared_prefs_probe_check("reload/toggle_back_on", ("CHAT_OOC" in P.preferences_enabled) && !("CHAT_OOC" in P.preferences_disabled))
	shared_prefs_probe_check("reload/toggle_back_off", !("SQUARE_VIEW" in P.preferences_enabled) && ("SQUARE_VIEW" in P.preferences_disabled))
	shared_prefs_probe_check("reload/default_cursor_and_scale", isnull(P.cursor) && P.map_icon_size == -1 && P.map_zoom_mode == "")

	// Settings changed at the gateway go to the lands too.
	shard_group.kind = "GATEWAY"
	shared_prefs_probe_check("gateway/writes", shared_prefs_gateway() && write_shared_prefs("alice", "alice;tutorial_state=3"))
	P = shared_prefs_probe_prefs("alice")
	shared_prefs_probe_check("gateway/reads", P.tutorial_state == 3)

/world/New()
	OpenPort("none")
	shared_prefs_probe_run()
	text2file(json_encode(list("commit" = world.params["tested_commit"], "check_count" = shared_prefs_probe_checks.len, "failed_labels" = shared_prefs_probe_failed, "runtime_error" = shared_prefs_probe_runtime_error, "checks" = shared_prefs_probe_checks)), "result.json")
	world.log << "COMPLETE shared preferences fixture"
	del(world)
