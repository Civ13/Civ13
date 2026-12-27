// Async rust_g HTTP bridge between Civ13 DreamDaemon and the 64-bit PHP 8.6
// mtgpocket ReactPHP sidecar (default 127.0.0.1:45304). The sidecar keeps the
// games and knows the rules; the world only passes on who plays and what they click.
//
// Guardrails:
// - Never store card catalogs or match state in DM globals (32-bit dd.exe +
//   Civ13 global initialiser limit). Use lazy /proc/mtgpocket_bridge().
// - Never fall back to blocking world.Export(): if rust_g or the sidecar is
//   unavailable, fail closed with an offline status payload.
// - Never hardcode secrets: read X-Sidecar-Token from env or an untracked
//   token file.

#define MTGPOCKET_DEFAULT_URL "http://127.0.0.1:45304"
#define MTGPOCKET_DEFAULT_TOKEN_FILE "config/sidecar-mtgpocket-token.txt"
/// Where a game window gets its card pictures: one by one from the card database, which allows it.
#define MTGPOCKET_DEFAULT_ASSETS "https://cards.scryfall.io"
/// The same for the Discord page, which may only load from its own address (tools/discord_activity/mtg.mjs).
#define MTGPOCKET_PAGE_ASSETS "/mtg/cards"
#define MTGPOCKET_HTTP_TIMEOUT_TICKS 60
#define MTGPOCKET_UNAVAILABLE "The card game is not available on this server right now."

var/global/datum/mtgpocket_bridge/mtgpocket_bridge_instance = null

/// Returns the lazy MTGPocket sidecar bridge singleton.
/proc/mtgpocket_bridge()
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/mtgpocket_bridge
#endif
	if (!mtgpocket_bridge_instance)
		mtgpocket_bridge_instance = new /datum/mtgpocket_bridge
	return mtgpocket_bridge_instance

/// TRUE when account (key or ckey) is a BYOND guest account.
/proc/mtgpocket_is_guest(account)
#ifdef CORE_HAS_DISCORD_LINK
	return is_guest_account(account)
#else
	var/static/regex/guest = regex(@"^guestw?[0-9]*$")
	return guest.Find(ckey(account)) ? TRUE : FALSE
#endif

/datum/mtgpocket_bridge
	var/tmp/base_url = null
	var/tmp/asset_base_url = null
	var/tmp/token = null
	var/tmp/rustg_unavailable = FALSE
	var/tmp/offline_until = 0

/datum/mtgpocket_bridge/proc/ensure_config()
	if (!base_url)
		var/env_url = world.GetConfig("env", "MTGPOCKET_SIDECAR_URL")
		base_url = (istext(env_url) && length(env_url)) ? env_url : MTGPOCKET_DEFAULT_URL
		var/regex/trailing = regex(@"/+$")
		base_url = trailing.Replace(base_url, "")
	if (isnull(asset_base_url))
		// Another address can be set. Anything that is not one, such as "none", leaves cards with their text.
		var/env_assets = world.GetConfig("env", "MTGPOCKET_ASSET_BASE_URL")
		var/static/regex/web_address = regex(@"^https?://[^\s'<>]+$")
		if (!length(env_assets))
			asset_base_url = MTGPOCKET_DEFAULT_ASSETS
		else
			asset_base_url = web_address.Find(env_assets) ? env_assets : ""
	if (!token)
		var/env_token = world.GetConfig("env", "MTGPOCKET_SIDECAR_TOKEN")
		if (istext(env_token) && length(trim(env_token)))
			token = trim(env_token)
		else
			var/token_path = world.GetConfig("env", "MTGPOCKET_SIDECAR_TOKEN_FILE")
			if (!istext(token_path) || !length(token_path))
				token_path = MTGPOCKET_DEFAULT_TOKEN_FILE
			if (fexists(token_path))
				token = trim(file2text(token_path))

/// Returns where the window of this user loads card pictures from, or "" for no pictures.
/datum/mtgpocket_bridge/proc/assets_for(mob/user)
	ensure_config()
	return (asset_base_url && !user?.client) ? MTGPOCKET_PAGE_ASSETS : asset_base_url

/datum/mtgpocket_bridge/proc/is_configured()
	ensure_config()
	return (istext(base_url) && length(base_url) && istext(token) && length(token)) ? TRUE : FALSE

/datum/mtgpocket_bridge/proc/is_safe_match_id(match_id)
	if (!istext(match_id) || !length(match_id) || length(match_id) > 64)
		return FALSE
	var/static/regex/safe_id = regex(@"^[A-Za-z0-9_-]+$")
	return safe_id.Find(match_id) ? TRUE : FALSE

/// Performs an async rust_g HTTP request against the local mtgpocket sidecar. body is a list or JSON text.
/// Returns the decoded answer with "ok" set, and "message" for the player when it is not.
/// Never blocks the world tick with world.Export().
/datum/mtgpocket_bridge/proc/request(method, path, body = null)
	if (rustg_unavailable || !is_configured() || world.time < offline_until)
		return list("ok" = FALSE, "offline" = TRUE, "message" = MTGPOCKET_UNAVAILABLE)

	if (islist(body))
		body = json_encode(body)
	// rust_g drops the body of a refusal, so the sidecar is asked to put the status there as well.
	var/list/headers = list("Accept" = "application/json", "X-Sidecar-Token" = token, "X-Status-In-Body" = "1")
	if (length(body))
		headers["Content-Type"] = "application/json"

	var/datum/http_request/R = new
	R.prepare(method, "[base_url][path]", body || "", headers)
	try
		R.begin_async()
	catch
		rustg_unavailable = TRUE
		world.log << "MTGPocket: rust_g async HTTP unavailable; table service disabled."
		return list("ok" = FALSE, "offline" = TRUE, "message" = MTGPOCKET_UNAVAILABLE)

	for (var/i in 1 to MTGPOCKET_HTTP_TIMEOUT_TICKS)
		if (R.is_complete())
			break
		sleep(1)

	if (!R.is_complete())
		offline_until = world.time + 50
		return list("ok" = FALSE, "offline" = TRUE, "message" = "The card game did not answer in time. Try again in a moment.")

	var/datum/http_response/response = R.into_response()
	if (response.error && !response.status_code)
		offline_until = world.time + 50
		return list("ok" = FALSE, "offline" = TRUE, "message" = MTGPOCKET_UNAVAILABLE)

	var/list/decoded = null
	if (istext(response.body) && length(response.body))
		try
			decoded = json_decode(response.body)
		catch
			decoded = null
	if (!islist(decoded))
		return list("ok" = FALSE, "status" = response.status_code, "message" = "The card game sent an answer that could not be read. Try again.")

	var/status = isnum(decoded["status"]) ? decoded["status"] : response.status_code
	decoded["ok"] = (status >= 200 && status < 300) ? TRUE : FALSE
	decoded["status"] = status
	if (!decoded["ok"])
		decoded["message"] = istext(decoded["error"]) ? decoded["error"] : "That did not work."
	return decoded

/// Starts a practice game or the solo battle battle_id, or opens a table that waits for a second player.
/datum/mtgpocket_bridge/proc/create_match(player_id, player_name, practice = TRUE, battle_id = null)
	return request(RUSTG_HTTP_METHOD_POST, "/api/v1/matches/create", list(
		"battle" = battle_id,
		"practice" = practice ? 1 : 0,
		"rulesStrict" = 1,
		"seats" = list(list("id" = player_id, "name" = player_name)),
	))

/// Asks for something between games: packs, cards, decks, the shop. request_json is the JSON text of the window, passed on unchanged;
/// player_id is written after it, so that nothing in that text can name another player.
/datum/mtgpocket_bridge/proc/pocket(player_id, player_name, request_json)
	return request(RUSTG_HTTP_METHOD_POST, "/api/v1/pocket", "{\"request\":[request_json],\"name\":[json_encode(player_name)],\"playerId\":[json_encode(player_id)]}")

/// Lists the tables that wait for a player and the games that go on.
/datum/mtgpocket_bridge/proc/list_matches()
	return request(RUSTG_HTTP_METHOD_GET, "/api/v1/matches")

/// Takes the free seat at a table, or returns to one's own.
/datum/mtgpocket_bridge/proc/join_match(match_id, player_id, player_name)
	if (!is_safe_match_id(match_id))
		return list("ok" = FALSE, "message" = "That table is no longer there.")
	return request(RUSTG_HTTP_METHOD_POST, "/internal/v1/matches/[match_id]/join", list("playerId" = player_id, "name" = player_name))

/// Fetches the game as player_id may see it: their own hand, or no hand at all without a seat.
/datum/mtgpocket_bridge/proc/get_view(match_id, player_id)
	if (!is_safe_match_id(match_id))
		return list("ok" = FALSE, "message" = "That table is no longer there.")
	var/list/answer = request(RUSTG_HTTP_METHOD_GET, "/api/v1/matches/[match_id]/view?playerId=[url_encode(player_id)]")
	return answer["ok"] ? list("ok" = TRUE, "view" = answer) : answer

/// Sends one move for player_id. command_json is the JSON text of the window, passed on unchanged;
/// player_id is written after it, so that nothing in that text can name another player.
/datum/mtgpocket_bridge/proc/send_command(match_id, player_id, command_json)
	if (!is_safe_match_id(match_id))
		return list("ok" = FALSE, "message" = "That table is no longer there.")
	return request(RUSTG_HTTP_METHOD_POST, "/internal/v1/matches/[match_id]/command", "{\"command\":[command_json],\"playerId\":[json_encode(player_id)]}")

#undef MTGPOCKET_DEFAULT_URL
#undef MTGPOCKET_DEFAULT_TOKEN_FILE
#undef MTGPOCKET_DEFAULT_ASSETS
#undef MTGPOCKET_PAGE_ASSETS
#undef MTGPOCKET_HTTP_TIMEOUT_TICKS
#undef MTGPOCKET_UNAVAILABLE
