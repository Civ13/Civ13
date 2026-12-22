// Launcher voice chat, game side (issue #5122 Phase 3, docs/launcher-voice-plan.md).
//
// The launcher joins with byond://host:port?civ13_voice=<key>. The key is a
// random per-connection secret that only that launcher and this world know.
// The game, not the player, decides who hears whom:
// - Voice identity is the BYOND key, so no Discord login is needed. Every
//   roster POST (voice_roster) lists ckey, voice key and team. CivilizationBot
//   gives each ckey a Discord provisional account (or the player's linked
//   account), hands the launcher its token over HTTPS when it shows the voice
//   key, and answers with the Discord user ID of every ckey.
// - Discord social features (each voice player gets a Discord provisional
//   account) only go to players who meet Discord's minimum age. The launcher
//   (2.18.0 and later) asks the player and, only when they confirm, adds
//   civ13_age=1 to the join link beside civ13_voice. The roster sends "age": 1
//   for those players and omits the field for everyone else; the bot refuses a
//   member without it, so launchers before 2.18.0 (or players who did not
//   confirm) get no voice.
// - The bot keeps one Discord voice lobby per region and one per team, with
//   members set from that roster. Nobody outside it can join either call.
// - In the region call, a player hears only voice players their character can
//   see, louder when closer. The launcher reads that list with the
//   civ13_voice_state topic and sets each participant's volume.
// - In the team call, everyone on the same faction in this region hears the
//   speaker's team-radio key.
// - Talk and team radio are ordinary held keybindings (OOC > Keybindings,
//   default F5 and F6). The launcher reads "talk" and "team_talk" from this
//   answer, so the voice app never watches the keyboard.
// Volume is presentation, not confidentiality: a modified client can still
// play the whole region call. Players can always mute anyone themselves.

#define VOICE_KEY_MIN_LENGTH 32
#define VOICE_KEY_MAX_LENGTH 64
#define VOICE_RANGE 10
#define VOICE_STATE_CACHE (5) // deciseconds the in-sight list is reused
#define VOICE_POLL_INTERVAL (1) // deciseconds between answered polls per voice key
#define VOICE_ROSTER_INTERVAL (5 SECONDS)
#define VOICE_ROSTER_KEEPALIVE (20 SECONDS) // shorter than CivilizationBot's proposed 45-second lease
#define VOICE_EMPTY_LINGER (60 SECONDS) // keep serving empty rosters for bots with the old grace policy

/client/var/tmp/voice_key = null // the launcher's voice secret, never logged
/client/var/tmp/voice_age = FALSE // TRUE when the join link confirmed Discord's minimum age (civ13_age=1)

// The voice key from a join link's topic, or null. Anything malformed is ignored.
/// Returns the voice session key from a topic request if it is well formed, otherwise null.
/proc/voice_key_from_topic(topic)
	if(!istext(topic) || !length(topic) || length(topic) > 2048) return null
	var/list/params = params2list(topic)
	var/key = params["civ13_voice"]
	if(!istext(key) || length(key) < VOICE_KEY_MIN_LENGTH || length(key) > VOICE_KEY_MAX_LENGTH) return null
	var/static/regex/urlsafe = regex(@"^[A-Za-z0-9_-]+$")
	if(!urlsafe.Find(key)) return null
	return key

// Whether a join link's topic confirms the player meets Discord's minimum age.
// Only the exact value "1" counts; anything else, or nothing, is FALSE.
/// Returns TRUE when a topic request carries civ13_age=1, otherwise FALSE.
/proc/voice_age_from_topic(topic)
	if(!istext(topic) || !length(topic) || length(topic) > 2048) return FALSE
	var/list/params = params2list(topic)
	var/age = params["civ13_age"]
	if(!istext(age) || age != "1") return FALSE
	return TRUE

// What the launcher sends when it polls: sha1 of a label and its key, so the
// key itself never crosses the network after the join (the bot seals the
// launcher's Discord token with a key derived from it).
/// Returns the hashed poll id derived from a voice key.
/proc/voice_poll_id(key)
	return sha1("civ13-voice-state:[key]")

// 0-100: how loud a speaker this many tiles away sounds.
/// Returns the voice volume from 0 to 100 for a listener at the given distance in tiles.
/proc/voice_volume_at(distance)
	if(!isnum(distance) || distance < 0 || distance > VOICE_RANGE) return 0
	if(distance <= 2) return 100
	if(distance <= 5) return 75
	if(distance <= 8) return 50
	return 30

// A body that can talk: a living human whose player is conscious.
/// Returns TRUE when mob M can speak over voice chat, meaning a conscious human.
/proc/voice_can_speak(mob/M)
	return ishuman(M) && M.stat == CONSCIOUS

// A body that can hear: any living human, even knocked out (the SDK has no
// muffle, and waking up should not need a round trip).
/// Returns TRUE when mob M can hear voice chat, meaning a living human.
/proc/voice_can_hear(mob/M)
	return ishuman(M) && M.stat != DEAD

// The faction a voice player's team call belongs to, or null.
/// Returns the faction text of human M used as their voice team, or null.
/proc/voice_team(mob/M)
	if(!ishuman(M)) return null
	var/mob/living/human/H = M
	var/team = H.faction_text
	if(!istext(team) || !length(team) || length(team) > 64) return null
	return team

var/global/datum/voice_chat/voice_chat = new

/datum/voice_chat
	var/list/clients_by_key = list() // voice key -> client
	var/list/answers = list() // voice key -> list("at" = world.time, "gen", "hear")
	var/list/poll_next = list() // voice key -> world.time of the next answered poll
	var/list/generations = list() // voice key -> list("gen", "mob", "alive")
	var/list/ids = list() // ckey -> Discord user ID, from the bot's roster answer
	var/list/poll_ids = list() // voice_poll_id(key) -> voice key
	var/last_roster = null // json of the last roster POSTed
	var/last_roster_at = -100000
	var/datum/http_request/roster_request = null
	var/roster_timer = null
	var/empty_ack_at = null // first confirmed empty delivery in this idle period
	var/sent_empty = FALSE // the in-flight roster was empty and no client has attached since

/// Links voice key to client C unless another client already holds that key.
/datum/voice_chat/proc/attach(client/C, key)
	if(!C || !key) return
	if(clients_by_key[key] && clients_by_key[key] != C)
		return // a duplicate key keeps its first owner; the second launcher gets nothing
	empty_ack_at = null
	sent_empty = FALSE
	C.voice_key = key
	clients_by_key[key] = C
	player_activity.feature_used(C, "voice")
	poll_ids[voice_poll_id(key)] = key
	if(!roster_timer)
		roster_timer = addtimer(CALLBACK(src, PROC_REF(roster_tick)), VOICE_ROSTER_INTERVAL, TIMER_LOOP | TIMER_STOPPABLE)

/// Unlinks client C from voice chat and clears its stored voice state.
/datum/voice_chat/proc/detach(client/C)
	if(!C || !C.voice_key) return
	if(clients_by_key[C.voice_key] == C)
		clients_by_key -= C.voice_key
		poll_ids -= voice_poll_id(C.voice_key)
	answers -= C.voice_key
	generations -= C.voice_key
	poll_next -= C.voice_key
	C.voice_key = null

// A client that may use voice: it joined with a voice key and has a stable
// BYOND key (guest keys change every connect).
/// Returns TRUE when client C has a linked voice key and is not a guest.
/datum/voice_chat/proc/eligible(client/C)
	return C && C.voice_key && clients_by_key[C.voice_key] == C && !IsGuestKey(C.key)

// The Discord user ID a voice client is heard as, or null until the bot
// has answered with one.
/// Returns the Discord id of client C for voice chat, or null when not eligible or unknown.
/datum/voice_chat/proc/voice_id(client/C)
	if(!eligible(C)) return null
	var/id = ids[C.ckey]
	return is_discord_id(id) ? id : null

// The Discord user ID a body is heard as: its player's, when that player uses voice.
/// Returns the voice id of the client controlling mob M, or null.
/datum/voice_chat/proc/speaker_id(mob/M)
	return M && M.client ? voice_id(M.client) : null

// Reads the bot's roster answer: {"ids": {ckey: Discord user ID}}. Anything
// malformed leaves the known IDs alone.
/// Reads the id list from a roster reply body. Returns TRUE when the body was valid.
/datum/voice_chat/proc/take_ids(body)
	if(!istext(body) || length(body) > 262144) return FALSE
	var/list/answer
	try
		answer = json_decode(body)
	catch(var/exception/e)
		if(e) return FALSE
	if(!islist(answer) || !islist(answer["ids"])) return FALSE
	var/list/fresh = list()
	var/list/given = answer["ids"]
	for(var/ckey_value in given)
		var/id = given[ckey_value]
		if(istext(ckey_value) && ckey(ckey_value) == ckey_value && is_discord_id(id))
			fresh[ckey_value] = id
	ids = fresh
	answers.Cut()
	return TRUE

// Bumps a client's generation whenever its body changes or dies, so the
// launcher drops volumes that belonged to the old body at once.
/// Returns the generation number for client C, which grows when their mob or alive state changes.
/datum/voice_chat/proc/generation(client/C)
	var/list/entry = generations[C.voice_key]
	var/mob/M = C.mob
	var/alive = voice_can_hear(M)
	if(!entry)
		entry = list("gen" = 1, "mob" = M, "alive" = alive)
		generations[C.voice_key] = entry
	else if(entry["mob"] != M || entry["alive"] != alive)
		entry["gen"] = entry["gen"] + 1
		entry["mob"] = M
		entry["alive"] = alive
	return entry["gen"]

// Discord ID -> volume for every voice player this client's body can see.
// Dead, observing and lobby players hear nobody in the region call.
/// Returns the speakers listener can hear, with the volume for each.
/datum/voice_chat/proc/audible(mob/listener)
	. = list()
	if(!voice_can_hear(listener) || !isturf(listener.loc)) return
	for(var/mob/living/human/H in hearers(VOICE_RANGE, listener))
		if(H == listener || !voice_can_speak(H)) continue
		var/id = speaker_id(H)
		if(!id) continue
		var/volume = voice_volume_at(get_dist(listener, H))
		if(volume > .[id]) .[id] = volume

// The bot's public token address, or null when it is not a plain http(s) URL.
/// Returns the configured voice token address if it is valid, otherwise null.
/proc/voice_token_url()
	return voice_token_url_valid(config ? config.voice_token_url : null)

/// Returns url if it is a short valid web address, otherwise null.
/proc/voice_token_url_valid(url)
	if(!istext(url) || length(url) > 512) return null
	var/static/regex/web = regex(@"^https?:/{2}[^\s/?#@]+(/[^\s?#]*)?$", "i")
	return web.Find(url) ? url : null

// The answer for one voice key, as JSON text. Unknown keys get an answer
// that says the launcher is not attached.
/// Returns the JSON voice state text for the client holding key.
/datum/voice_chat/proc/state(key)
	var/client/C = clients_by_key[key]
	var/id = voice_id(C)
	if(!id)
		var/list/waiting = list("v" = 1, "gen" = 0, "ready" = eligible(C) ? 0 : -1)
		if(eligible(C) && voice_token_url()) waiting["token_url"] = voice_token_url()
		return json_encode(waiting)
	// Who is in sight is the costly part; reuse it briefly. Key state never waits.
	var/list/cached = answers[key]
	if(!cached || world.time < cached["at"] || world.time >= cached["at"] + VOICE_STATE_CACHE)
		cached = list("at" = world.time, "gen" = generation(C), "hear" = audible(C.mob))
		answers[key] = cached
	var/speak = voice_can_speak(C.mob)
	var/list/answer = list("v" = 1, "gen" = cached["gen"], "me" = id, "hear" = cached["hear"], "speak" = speak ? 1 : 0)
	answer["talk"] = speak && C.action_held("voice_talk") ? 1 : 0
	var/token_url = voice_token_url()
	if(token_url) answer["token_url"] = token_url
	var/team = voice_team(C.mob)
	if(team && voice_can_hear(C.mob))
		answer["team"] = team
		answer["team_talk"] = speak && C.action_held("voice_team") ? 1 : 0
	return json_encode(answer)

// Topic entry point, called before the generic once-per-two-minutes topic
// cooldown: a launcher asks about ten times a second, so push-to-talk follows
// the key closely. Faster polls for one voice key get nothing back, and never
// a ban. Players behind one address each have their own key, so a shared
// connection is not throttled.
/// Answers a voice state poll request from input and returns the reply text.
/datum/voice_chat/proc/handle_topic(list/input, addr)
	var/poll_id = input["civ13_voice_state"]
	var/static/regex/hex40 = regex(@"^[0-9a-f]{40}$")
	if(!istext(poll_id) || !hex40.Find(poll_id))
		return ""
	var/key = poll_ids[poll_id]
	if(!key)
		return "{\"v\":1,\"gen\":0,\"ready\":-1}"
	var/next = poll_next[key]
	if(isnum(next) && world.time < next && world.time >= next - VOICE_POLL_INTERVAL)
		return ""
	poll_next[key] = world.time + VOICE_POLL_INTERVAL
	return state(key)

// The held voice keys. Commands come from held_keybinding_catalog().
/// Hidden verb: starts the voice talk key being held.
/client/verb/voice_talk_down()
	set name = "voice-talk-down"
	set hidden = TRUE
	agent_human_input()
	hold_action("voice_talk", TRUE)

/// Hidden verb: releases the voice talk key.
/client/verb/voice_talk_up()
	set name = "voice-talk-up"
	set hidden = TRUE
	agent_human_input()
	hold_action("voice_talk", FALSE)

/// Hidden verb: starts the team voice key being held.
/client/verb/voice_team_down()
	set name = "voice-team-down"
	set hidden = TRUE
	agent_human_input()
	hold_action("voice_team", TRUE)

/// Hidden verb: releases the team voice key.
/client/verb/voice_team_up()
	set name = "voice-team-up"
	set hidden = TRUE
	agent_human_input()
	hold_action("voice_team", FALSE)

// One entry per eligible voice player in this world: ckey, the launcher's
// voice key (so the bot can hand that launcher its token), team ("" for none)
// and "age" = 1 only when the join link confirmed Discord's minimum age. The
// field is left out otherwise (never 0); the bot refuses members without it.
/// Returns the list of eligible voice clients with their ckey, key, team and, when confirmed, age.
/datum/voice_chat/proc/roster()
	var/list/members = list()
	for(var/key in clients_by_key)
		var/client/C = clients_by_key[key]
		if(!eligible(C)) continue
		var/team = voice_can_hear(C.mob) ? voice_team(C.mob) : null
		var/list/member = list("ckey" = C.ckey, "key" = key, "team" = team ? team : "")
		if(C.voice_age)
			member["age"] = 1
		members += list(member)
	return members

// Where to POST the roster: WEBHOOK_ADDRESS + "/voice_roster", only when that
// address is loopback or https (it carries the webhook key). Null otherwise.
/// Returns the roster endpoint derived from the given verify address, or null.
/proc/voice_roster_endpoint(address)
	var/verify = discord_verify_endpoint(address)
	if(!verify) return null
	return copytext(verify, 1, length(verify) - length("/discord_verify") + 1) + "/voice_roster"

// Send changes immediately at the next roster tick and refresh stable rosters
// before the bot's lease expires. A failed request clears last_roster for retry.
/// Returns TRUE when the roster body changed or the keepalive time has passed.
/datum/voice_chat/proc/roster_due(body, now)
	return body != last_roster || now < last_roster_at || now >= last_roster_at + VOICE_ROSTER_KEEPALIVE

// The old receiver measures its removal grace from receipt, not send time.
// Start at the first successful acknowledgment and finish only after a later
// request was sent outside the grace window and also acknowledged.
/// Tracks acknowledgement of an empty roster. Returns TRUE once the empty roster has lingered long enough.
/datum/voice_chat/proc/empty_delivery_done(sent_at, received_at)
	if(isnull(empty_ack_at) || sent_at < empty_ack_at || received_at < sent_at)
		empty_ack_at = received_at
		return FALSE
	return sent_at >= empty_ack_at + VOICE_EMPTY_LINGER

// Only a valid successful reply can advance the idle shutdown handshake.
/// Handles the roster reply. Returns TRUE when an empty roster was delivered and voice can stop.
/datum/voice_chat/proc/accept_roster_reply(datum/http_response/response, now)
	if(!response || response.error || response.status_code != 200 || !take_ids(response.body))
		last_roster = null // retry on the next tick
		return FALSE
	return sent_empty && !length(clients_by_key) && empty_delivery_done(last_roster_at, now)

// One request at a time. If a request is still pending, no second request is made.
/// Periodic update that drops stale voice clients and sends the roster when it is due.
/datum/voice_chat/proc/roster_tick()
	for(var/key in clients_by_key.Copy())
		var/client/C = clients_by_key[key]
		if(!C || C.voice_key != key)
			clients_by_key -= key
			poll_ids -= voice_poll_id(key)
			answers -= key
			generations -= key
			poll_next -= key
	if(roster_request)
		if(!roster_request.is_complete()) return
		var/datum/http_response/response = roster_request.into_response()
		roster_request = null
		if(accept_roster_reply(response, world.time) && roster_timer)
			deltimer(roster_timer)
			roster_timer = null
			empty_ack_at = null
			return
	if(!webhook_enabled()) return
	var/url = voice_roster_endpoint(config.webhook_address)
	if(!url) return
	var/body = json_encode(list("v" = 1, "members" = roster()))
	if(!roster_due(body, world.time)) return
	var/datum/http_request/request = new
	request.prepare(RUSTG_HTTP_METHOD_POST, url, body, list("Content-Type" = "application/json", "X-Webhook-Key" = config.webhook_key))
	request.begin_async()
	roster_request = request
	last_roster = body
	last_roster_at = world.time
	sent_empty = !length(clients_by_key)

#undef VOICE_KEY_MIN_LENGTH
#undef VOICE_KEY_MAX_LENGTH
#undef VOICE_STATE_CACHE
#undef VOICE_POLL_INTERVAL
#undef VOICE_ROSTER_INTERVAL
#undef VOICE_ROSTER_KEEPALIVE
#undef VOICE_EMPTY_LINGER
