// Async rust_g HTTP bridge between Civ13 DreamDaemon and the 64-bit PHP 8.6
// mtgpocket ReactPHP sidecar (default 127.0.0.1:45304).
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
#define MTGPOCKET_DEFAULT_ASSET_BASE "/mtg/cards"
#define MTGPOCKET_HTTP_TIMEOUT_TICKS 60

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
	if (!asset_base_url)
		var/env_assets = world.GetConfig("env", "MTGPOCKET_ASSET_BASE_URL")
		asset_base_url = (istext(env_assets) && length(env_assets)) ? env_assets : MTGPOCKET_DEFAULT_ASSET_BASE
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

/datum/mtgpocket_bridge/proc/is_configured()
	ensure_config()
	return (istext(base_url) && length(base_url) && istext(token) && length(token)) ? TRUE : FALSE

/datum/mtgpocket_bridge/proc/is_safe_match_id(match_id)
	if (!istext(match_id) || !length(match_id) || length(match_id) > 64)
		return FALSE
	var/static/regex/safe_id = regex(@"^[A-Za-z0-9_-]+$")
	return safe_id.Find(match_id) ? TRUE : FALSE

/// Performs an async rust_g HTTP request against the local mtgpocket sidecar.
/// Never blocks the world tick with world.Export().
/datum/mtgpocket_bridge/proc/request(method, path, list/payload = null)
	ensure_config()
	if (rustg_unavailable)
		return list("ok" = FALSE, "offline" = TRUE, "error" = "rust_g_unavailable", "message" = "MTGPocket bridge requires rust_g async HTTP.")
	if (!is_configured())
		return list("ok" = FALSE, "offline" = TRUE, "error" = "unconfigured", "message" = "MTGPocket sidecar token is not configured.")
	if (world.time < offline_until)
		return list("ok" = FALSE, "offline" = TRUE, "error" = "offline", "message" = "MTGPocket sidecar is temporarily offline.")

	var/url = "[base_url][path]"
	var/body = islist(payload) ? json_encode(payload) : ""
	var/list/headers = list(
		"Accept" = "application/json",
		"X-Sidecar-Token" = token,
	)
	if (length(body))
		headers["Content-Type"] = "application/json"

	var/datum/http_request/R = new
	R.prepare(method, url, body, headers)
	try
		R.begin_async()
	catch
		rustg_unavailable = TRUE
		world.log << "MTGPocket: rust_g async HTTP unavailable; table service disabled."
		return list("ok" = FALSE, "offline" = TRUE, "error" = "rust_g_unavailable", "message" = "MTGPocket bridge requires rust_g async HTTP.")

	for (var/i in 1 to MTGPOCKET_HTTP_TIMEOUT_TICKS)
		if (R.is_complete())
			break
		sleep(1)

	if (!R.is_complete())
		offline_until = world.time + 50
		return list("ok" = FALSE, "offline" = TRUE, "error" = "timeout", "message" = "MTGPocket sidecar did not answer in time.")

	var/datum/http_response/response = R.into_response()
	if (response.error)
		offline_until = world.time + 50
		return list("ok" = FALSE, "offline" = TRUE, "error" = "transport_error", "message" = "MTGPocket sidecar is unreachable.")

	offline_until = 0
	var/list/decoded = null
	if (istext(response.body) && length(response.body))
		try
			decoded = json_decode(response.body)
		catch
			decoded = null

	if (!islist(decoded))
		return list("ok" = FALSE, "offline" = FALSE, "status" = response.status_code, "error" = "bad_json", "message" = "Invalid response from MTGPocket sidecar.")

	if (response.status_code < 200 || response.status_code >= 300)
		decoded["ok"] = FALSE
		decoded["status"] = response.status_code
		return decoded

	decoded["ok"] = TRUE
	decoded["status"] = response.status_code
	return decoded

/// Mints a short-lived single-use WebSocket/session ticket for an authenticated BYOND ckey.
/datum/mtgpocket_bridge/proc/mint_session(ckey_value, match_id = null, role = "player")
	if (!istext(ckey_value) || !length(ckey_value))
		return list("ok" = FALSE, "error" = "missing_ckey")
	var/list/payload = list(
		"provider" = "byond_ckey",
		"externalId" = ckey(ckey_value),
		"isGuest" = mtgpocket_is_guest(ckey_value) ? TRUE : FALSE,
		"role" = role,
	)
	if (is_safe_match_id(match_id))
		payload["matchId"] = match_id
	return request(RUSTG_HTTP_METHOD_POST, "/internal/v1/sessions/mint", payload)

/// Creates a new match in the sidecar for the given BYOND ckey and mode ("practice" or "table").
/datum/mtgpocket_bridge/proc/create_match(ckey_value, mode = "practice", table_id = null)
	if (!istext(ckey_value) || !length(ckey_value))
		return list("ok" = FALSE, "error" = "missing_ckey")
	var/safe_mode = (mode == "table" && !mtgpocket_is_guest(ckey_value)) ? "table" : "practice"
	var/list/payload = list(
		"mode" = safe_mode,
		"seats" = list(list("provider" = "byond_ckey", "externalId" = ckey(ckey_value))),
		"isGuest" = mtgpocket_is_guest(ckey_value) ? TRUE : FALSE,
	)
	if (istext(table_id) && length(table_id))
		payload["tableId"] = table_id
	return request(RUSTG_HTTP_METHOD_POST, "/internal/v1/matches/create", payload)

/// Fetches a lightweight in-world table summary or viewer GameView snapshot.
/datum/mtgpocket_bridge/proc/get_summary(match_id, ckey_value = null)
	if (!is_safe_match_id(match_id))
		return list("ok" = FALSE, "error" = "invalid_match_id")
	var/query = ""
	if (istext(ckey_value) && length(ckey_value))
		query = "?ckey=[url_encode(ckey(ckey_value))]"
	return request(RUSTG_HTTP_METHOD_GET, "/internal/v1/matches/[match_id]/summary[query]")

/// Dispatches an atomic GameCommand JSON object on behalf of an authenticated BYOND ckey.
/datum/mtgpocket_bridge/proc/send_command(match_id, ckey_value, list/command)
	if (!is_safe_match_id(match_id))
		return list("ok" = FALSE, "error" = "invalid_match_id")
	if (!istext(ckey_value) || !length(ckey_value) || !islist(command))
		return list("ok" = FALSE, "error" = "bad_command")
	var/list/payload = list(
		"provider" = "byond_ckey",
		"externalId" = ckey(ckey_value),
		"command" = command,
	)
	return request(RUSTG_HTTP_METHOD_POST, "/internal/v1/matches/[match_id]/command", payload)

/// Fetches match replay data for post-game inspection.
/datum/mtgpocket_bridge/proc/get_replay(match_id)
	if (!is_safe_match_id(match_id))
		return list("ok" = FALSE, "error" = "invalid_match_id")
	return request(RUSTG_HTTP_METHOD_GET, "/internal/v1/matches/[match_id]/replay")

#undef MTGPOCKET_DEFAULT_URL
#undef MTGPOCKET_DEFAULT_TOKEN_FILE
#undef MTGPOCKET_DEFAULT_ASSET_BASE
#undef MTGPOCKET_HTTP_TIMEOUT_TICKS
