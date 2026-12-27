// Native voice chat probe, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. It drives code/modules/voice/voice_chat.dm on the shared
// core's discord_voice.dm with real humans, walls and factions; clients are stood
// in for by a probe datum that maps bodies to Discord IDs.
/world
	hub = ""
	hub_password = ""
	maxx = 60
	maxy = 60
	maxz = 2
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
/obj/map_metadata/voice_probe/New()
	map = src
/mob/living/human/voice_tester/New()
	return
/mob/living/human/voice_tester/adaptStat(stat, amount)
	return
/turf/wall/voice_probe_wall
	opacity = 1
	density = 1
/datum/discord_voice/civ13/voice_probe
	var/list/probe_ids = list()
/datum/discord_voice/civ13/voice_probe/speaker_id(mob/M)
	return probe_ids[M]
var/voice_failures = 0
var/voice_runtime_error = FALSE
/proc/voice_check(condition, label)
	if (!condition)
		voice_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	voice_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/voice_probe
		if (!config)
			config = new /datum/configuration
		voice_topic_checks()
		voice_volume_checks()
		voice_sight_checks()
		voice_ids_checks()
		voice_limiter_checks()
		voice_roster_cadence_checks()
		voice_empty_delivery_checks()
	catch(var/exception/e)
		voice_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = voice_failures, "runtime_error" = voice_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/voice_tester(x, y, z = 1)
	var/mob/living/human/H = new /mob/living/human/voice_tester(locate(x, y, z))
	H.stat = CONSCIOUS
	return H

/proc/voice_topic_checks()
	var/good = "abcdefghijklmnopqrstuvwxyzABCDEF0123456789_-"
	voice_check(discord_voice().key_from_topic("civ13_voice=[good]") == good, "a launcher join link carries its voice key")
	voice_check(discord_voice().key_from_topic("civ13_ticket=x&civ13_voice=[good]") == good, "next to a sign-in ticket")
	voice_check(!discord_voice().key_from_topic("civ13_voice=short"), "a short key is ignored")
	voice_check(!discord_voice().key_from_topic("civ13_voice=[good]%20x"), "a key with other characters is ignored")
	voice_check(!discord_voice().key_from_topic("civ13_voice=[good][good]"), "a key over 64 characters is ignored")
	voice_check(!discord_voice().key_from_topic(null) && !discord_voice().key_from_topic(""), "no topic, no key")
	voice_check(discord_voice().age_from_topic("civ13_voice=[good]&civ13_age=1") == TRUE, "a confirmed age beside the voice key is read")
	voice_check(discord_voice().age_from_topic("civ13_voice=[good]") == FALSE, "a join link without civ13_age has no age")
	voice_check(discord_voice().age_from_topic("civ13_voice=[good]&civ13_age=0") == FALSE, "civ13_age=0 is not a confirmation")
	voice_check(discord_voice().age_from_topic("civ13_voice=[good]&civ13_age=true") == FALSE, "only the exact value 1 counts")
	voice_check(discord_voice().age_from_topic("civ13_age=1%20x") == FALSE && discord_voice().age_from_topic("civ13_age=11") == FALSE, "junk ages are ignored")
	voice_check(discord_voice().age_from_topic("civ13_age=1&pad=[jointext(new /list(2050), "x")]") == FALSE, "an overlong topic is ignored")
	voice_check(discord_voice().age_from_topic(null) == FALSE && discord_voice().age_from_topic("") == FALSE, "no topic, no age")

/proc/voice_volume_checks()
	voice_check(discord_voice().volume_at(0) == 100 && discord_voice().volume_at(2) == 100, "right next to you is full volume")
	voice_check(discord_voice().volume_at(5) == 75 && discord_voice().volume_at(8) == 50 && discord_voice().volume_at(10) == 30, "quieter with distance")
	voice_check(discord_voice().volume_at(11) == 0 && discord_voice().volume_at(-1) == 0 && discord_voice().volume_at(null) == 0, "out of range is silent")

/proc/voice_sight_checks()
	var/datum/discord_voice/civ13/voice_probe/V = new
	var/mob/living/human/listener = voice_tester(10, 10)
	var/mob/living/human/near = voice_tester(12, 10)
	var/mob/living/human/far = voice_tester(19, 10)
	var/mob/living/human/beyond = voice_tester(25, 10)
	var/mob/living/human/walled = voice_tester(10, 14)
	var/mob/living/human/upstairs = voice_tester(11, 10, 2)
	var/mob/living/human/no_voice = voice_tester(11, 11)
	var/mob/living/human/knocked_out = voice_tester(9, 10)
	var/mob/living/human/corpse = voice_tester(9, 9)
	knocked_out.stat = UNCONSCIOUS
	corpse.stat = DEAD
	new /turf/wall/voice_probe_wall(locate(10, 12, 1))
	new /turf/wall/voice_probe_wall(locate(9, 12, 1))
	new /turf/wall/voice_probe_wall(locate(11, 12, 1))
	V.probe_ids[near] = "100000000000000001"
	V.probe_ids[far] = "100000000000000002"
	V.probe_ids[beyond] = "100000000000000003"
	V.probe_ids[walled] = "100000000000000004"
	V.probe_ids[upstairs] = "100000000000000005"
	V.probe_ids[knocked_out] = "100000000000000006"
	V.probe_ids[corpse] = "100000000000000007"
	V.probe_ids[listener] = "100000000000000008"
	var/list/heard = V.audible(listener)
	voice_check(heard["100000000000000001"] == 100, "a player two tiles away is full volume")
	voice_check(heard["100000000000000002"] == 30, "nine tiles away is quiet")
	voice_check(!heard["100000000000000003"], "fifteen tiles away is not heard")
	voice_check(!heard["100000000000000004"], "a player behind a wall is not heard")
	voice_check(!heard["100000000000000005"], "another level is not heard")
	voice_check(!heard["100000000000000006"], "a knocked-out player cannot talk")
	voice_check(!heard["100000000000000007"], "a dead player cannot talk")
	voice_check(!heard["100000000000000008"], "you do not hear yourself")
	voice_check(heard.len == 2, "nobody without voice is listed")
	var/list/from_knocked_out = V.audible(knocked_out)
	voice_check(from_knocked_out["100000000000000001"] == 75, "a knocked-out player still hears (three tiles)")
	voice_check(!length(V.audible(corpse)), "the dead hear nobody")
	listener.faction_text = "GERMAN"
	near.faction_text = null
	voice_check(voice_team(listener) == "GERMAN" && !voice_team(near), "the team call follows the faction")
	voice_check(!voice_team(null), "no body, no team")
	// IC speech/hearing gating: sleeping, silent, mute, SSD, deaf.
	near.sleeping = 5
	voice_check(!voice_can_speak(near), "a sleeping human cannot speak over voice")
	near.sleeping = 0
	near.inducedSSD = TRUE
	voice_check(!voice_can_speak(near), "an SSD human cannot speak over voice")
	near.inducedSSD = FALSE
	near.silent = 5
	voice_check(!voice_can_speak(near), "a silenced human cannot speak over voice")
	near.silent = 0
	near.sdisabilities |= MUTE
	voice_check(!voice_can_speak(near), "a mute human cannot speak over voice")
	near.sdisabilities &= ~MUTE
	near.ear_deaf = 5
	voice_check(!voice_can_hear(near), "a deaf human cannot hear voice")
	near.ear_deaf = 0
	// Occlusion: single built wall muffles within occluded_range; rockwall blocks completely.
	var/mob/living/human/behind_wall = voice_tester(10, 13)
	voice_check(V.wall_muffle(listener, behind_wall) == DISCORD_VOICE_WALL_MUFFLE, "single built wall muffles voice")
	new /turf/wall/rockwall(locate(10, 11, 1))
	voice_check(V.wall_muffle(listener, behind_wall) == 0, "rockwall blocks voice completely")
	qdel(behind_wall)
	for (var/mob/M in list(listener, near, far, beyond, walled, upstairs, no_voice, knocked_out, corpse))
		qdel(M)

/proc/voice_ids_checks()
	var/datum/discord_voice/civ13/V = new
	voice_check(V.take_ids(json_encode(list("ids" = list("alpha" = "123456789012345678", "Bad Key" = "123456789012345679", "beta" = "nope")))), "the bot's answer is read")
	voice_check(V.ids["alpha"] == "123456789012345678", "a ckey gets its Discord user ID")
	voice_check(!("Bad Key" in V.ids) && !("beta" in V.ids), "malformed ckeys and IDs are dropped")
	voice_check(!V.take_ids("not json") && V.ids["alpha"], "a broken answer keeps the known IDs")
	voice_check(!V.take_ids(json_encode(list("other" = 1))) && V.ids["alpha"], "an answer without ids keeps them too")
	voice_check(V.take_ids(json_encode(list("ids" = list()))) && !length(V.ids), "an empty answer clears them")
	voice_check(discord_link().endpoint_for("https://bot.example/webhook/tdm", "voice_roster") == "https://bot.example/webhook/tdm/voice_roster", "the roster goes beside discord_verify")
	voice_check(discord_link().endpoint_for("http://127.0.0.1:55555/webhook/tdm/", "voice_roster") == "http://127.0.0.1:55555/webhook/tdm/voice_roster", "loopback works")
	voice_check(!discord_link().endpoint_for("http://bot.example/webhook/tdm", "voice_roster"), "plain http to another host never carries the key")
	voice_check(!length(V.roster()), "no voice players, empty roster")
	voice_check(discord_voice().valid_token_url("http://valzargaming.com:8080/voice/token") == "http://valzargaming.com:8080/voice/token", "a bot token address is passed on")
	voice_check(!discord_voice().valid_token_url("javascript:alert(1)") && !discord_voice().valid_token_url("http://user@host/x") && !discord_voice().valid_token_url("http://host/x?y") && !discord_voice().valid_token_url(null), "anything else is not")

/proc/voice_limiter_checks()
	var/datum/discord_voice/civ13/V = new
	var/key = "abcdefghijklmnopqrstuvwxyzABCDEF"
	voice_check(discord_voice().poll_id(key) == sha1("civ13-voice-state:[key]") && length(discord_voice().poll_id(key)) == 40, "the poll id is a sha1 of the key")
	var/list/input = list("civ13_voice_state" = discord_voice().poll_id(key))
	var/list/answer = json_decode(V.handle_topic(input))
	voice_check(answer["v"] == 1 && answer["gen"] == 0 && answer["ready"] == -1, "an unknown key gets an empty answer")
	voice_check(V.handle_topic(input) != "" && !length(V.poll_next), "unknown keys are never tracked")
	LAZYSET(V.poll_ids, V.poll_id(key), key)
	voice_check(V.handle_topic(input) != "", "a known key is answered")
	voice_check(V.handle_topic(input) == "", "a second poll for that key inside the interval gets nothing")
	var/other = "ZYXWVUTSRQPONMLKJIHGFEDCBA012345"
	LAZYSET(V.poll_ids, V.poll_id(other), other)
	voice_check(V.handle_topic(list("civ13_voice_state" = discord_voice().poll_id(other))) != "", "another player behind the same address is not slowed down")
	voice_check(V.handle_topic(list("civ13_voice_state" = "short")) == "", "a malformed poll id gets nothing")
	voice_check(V.handle_topic(list("civ13_voice_state" = key)) == "", "the raw key is not accepted on the wire")
	V.poll_next[key] = world.time - 1
	voice_check(V.handle_topic(input) != "", "after the interval it answers again")
	voice_check(held_keybinding_catalog()["voice_talk"][2] == "voice-talk" && held_keybinding_catalog()["voice_team"][2] == "voice-team", "talk and team radio are rebindable held keys")

/proc/voice_roster_cadence_checks()
	var/datum/discord_voice/civ13/V = new
	var/roster = "stable roster"
	voice_check(V.roster_due(roster, 1000), "initial roster sends without waiting")
	V.last_roster = roster
	V.last_roster_at = 1000
	voice_check(!V.roster_due(roster, 1199), "stable roster is coalesced between heartbeats")
	voice_check(V.roster_due(roster, 1200), "stable roster refreshes at twenty seconds")
	// A receiver that misses the first scheduled refresh can still get the
	// following one within CivilizationBot's proposed 45-second lease.
	V.last_roster_at = 1200
	voice_check(V.roster_due(roster, 1400), "next refresh is due before the forty-five-second lease expires")
	voice_check(V.roster_due("different roster", 1201), "membership changes bypass heartbeat suppression")
	voice_check(V.roster_due(roster, 1199), "clock rewind triggers a fresh roster")
	V.last_roster = null
	voice_check(V.roster_due(roster, 1201), "failed delivery can retry before the heartbeat")

/proc/voice_empty_delivery_checks()
	var/datum/discord_voice/civ13/V = new
	V.empty_ack_at = null
	voice_check(!V.empty_delivery_done(1000, 1700), "first accepted empty roster starts the cleanup window")
	voice_check(!V.empty_delivery_done(1900, 2400), "a delayed acknowledgment cannot substitute for a later send")
	voice_check(V.empty_delivery_done(2500, 2550), "only a later acknowledged empty delivery completes cleanup")
	voice_check(!V.empty_delivery_done(50, 60), "clock rewind starts a fresh acknowledgment window")
	// The bot is not configured here, so nothing may be sent or left busy.
	V.roster_tick()
	voice_check(!V.roster_busy && isnull(V.last_roster) && isnull(V.roster_url), "without a bot address no roster goes out")
	config.webhook_can_fire = TRUE
	config.webhook_address = "http://bot.example/webhook/tdm"
	config.webhook_key = "probe"
	voice_check(!V.read_config(), "nor to an address that would carry the key in the clear")
	config.webhook_address = "http://127.0.0.1:1/webhook/tdm"
	voice_check(V.read_config() && V.roster_url == "http://127.0.0.1:1/webhook/tdm/voice_roster", "a loopback address is used as soon as it is set")
	config.webhook_can_fire = FALSE
	voice_check(!V.read_config(), "and dropped as soon as it is withdrawn")
