// In-world MTGPocket Arena table and standalone BYOND TGUI host.
//
// Players interact with /obj/structure/mtg_table (or run the standalone
// MTGPocket Arena verb) to open the React 19 MtgArena TGUI window inside
// Dream Seeker's WebView2. Identity is always derived from server-side
// user.ckey; guests are sandboxed to practice-only matches.

/obj/structure/mtg_table
	name = "MTGPocket card table"
	desc = "A sturdy wooden card table set up for Magic: The Gathering matches."
	icon = 'icons/obj/structures.dmi'
	icon_state = "table"
	density = TRUE
	anchored = TRUE

	var/active_match_id = null
	var/max_seats = 4
	var/list/seated_ckeys = null
	var/tmp/list/last_view_by_ckey = null
	var/tmp/list/last_events_by_ckey = null
	var/tmp/list/last_ticket_by_ckey = null
	var/tmp/last_status_message = null
	var/tmp/sidecar_offline = FALSE

/obj/structure/mtg_table/New()
	..()
	seated_ckeys = list()
	last_view_by_ckey = list()
	last_events_by_ckey = list()
	last_ticket_by_ckey = list()

/obj/structure/mtg_table/attack_hand(mob/user)
	if (!user || !user.client)
		return
	ui_interact(user)

/obj/structure/mtg_table/ui_actions(ui_key)
	return list("command", "refresh", "mint_ticket", "create_match", "join_match", "spectate")

/obj/structure/mtg_table/ui_action_fields(ui_key, action)
	if (action == "command")
		return list("payload")
	return null

/obj/structure/mtg_table/proc/build_tgui_data(mob/user)
	var/datum/mtgpocket_bridge/bridge = mtgpocket_bridge()
	bridge.ensure_config()
	var/user_ckey = user?.client ? ckey(user.client.ckey) : ""
	var/list/ticket_info = (user_ckey && last_ticket_by_ckey) ? last_ticket_by_ckey[user_ckey] : null
	var/list/data = list(
		"tableName" = name,
		"matchId" = active_match_id,
		"assetBaseUrl" = bridge.asset_base_url,
		"offline" = sidecar_offline ? 1 : 0,
		"isGuest" = mtgpocket_is_guest(user_ckey) ? 1 : 0,
		"ckey" = user_ckey,
		"spectating" = (user_ckey && seated_ckeys && !(user_ckey in seated_ckeys) && active_match_id) ? 1 : 0,
		"seatedCount" = seated_ckeys ? length(seated_ckeys) : 0,
		"maxSeats" = max_seats,
		"statusMessage" = last_status_message,
		"view" = (user_ckey && last_view_by_ckey) ? last_view_by_ckey[user_ckey] : null,
		"events" = (user_ckey && last_events_by_ckey) ? last_events_by_ckey[user_ckey] : list(),
	)
	if (islist(ticket_info))
		data["wsUrl"] = ticket_info["wsUrl"]
		data["sessionTicket"] = ticket_info["ticket"]
	return data

/obj/structure/mtg_table/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE, datum/topic_state/state = null)
	if (!user || !user.client)
		return
	var/user_ckey = ckey(user.client.ckey)
	if (active_match_id && length(user_ckey) && (!last_ticket_by_ckey || !last_ticket_by_ckey[user_ckey]))
		var/datum/mtgpocket_bridge/bridge = mtgpocket_bridge()
		var/role = (seated_ckeys && (user_ckey in seated_ckeys)) ? "player" : "spectator"
		var/list/ticket_res = bridge.mint_session(user_ckey, active_match_id, role)
		if (islist(ticket_res) && ticket_res["ok"])
			last_ticket_by_ckey[user_ckey] = list("ticket" = ticket_res["ticket"], "wsUrl" = ticket_res["wsUrl"])
	var/list/data = build_tgui_data(user)
	open_tgui(user, ui_key, "mtg_arena.tmpl", name, 1120, 720, data, ui = ui, force_open = force_open, state = state)

/obj/structure/mtg_table/proc/apply_sidecar_result(user_ckey, list/res)
	if (!islist(res))
		sidecar_offline = TRUE
		last_status_message = "MTGPocket sidecar is unreachable."
		return
	sidecar_offline = res["offline"] ? TRUE : FALSE
	if (!res["ok"])
		last_status_message = res["message"] || res["error"] || "Action rejected."
		return
	last_status_message = null
	if (res["matchId"])
		active_match_id = res["matchId"]
	if (islist(res["view"]))
		last_view_by_ckey[user_ckey] = res["view"]
	if (islist(res["events"]))
		last_events_by_ckey[user_ckey] = res["events"]

/obj/structure/mtg_table/ui_act(action, list/params, mob/user, datum/nanoui/ui)
	if (!user || !user.client)
		return FALSE
	var/user_ckey = ckey(user.client.ckey)
	if (!length(user_ckey))
		return FALSE
	var/datum/mtgpocket_bridge/bridge = mtgpocket_bridge()

	switch (action)
		if ("create_match")
			var/mode = (params && params["value"] == "table") ? "table" : "practice"
			if (mode == "table" && mtgpocket_is_guest(user_ckey))
				last_status_message = "Guest accounts may only start practice matches."
				return TRUE
			var/list/res = bridge.create_match(user_ckey, mode, "\ref[src]")
			apply_sidecar_result(user_ckey, res)
			if (res["ok"] && !(user_ckey in seated_ckeys))
				seated_ckeys += user_ckey
			return TRUE

		if ("join_match")
			if (!active_match_id)
				last_status_message = "No active match to join at this table."
				return TRUE
			if (!(user_ckey in seated_ckeys))
				if (length(seated_ckeys) >= max_seats)
					last_status_message = "This table is full ([max_seats] players). You may spectate instead."
					return TRUE
				seated_ckeys += user_ckey
			var/list/res = bridge.get_summary(active_match_id, user_ckey)
			apply_sidecar_result(user_ckey, res)
			return TRUE

		if ("spectate")
			if (!active_match_id)
				last_status_message = "No active match to spectate at this table."
				return TRUE
			var/list/res = bridge.get_summary(active_match_id, null)
			apply_sidecar_result(user_ckey, res)
			return TRUE

		if ("refresh")
			if (!active_match_id)
				sidecar_offline = FALSE
				last_status_message = null
				return TRUE
			var/list/res = bridge.get_summary(active_match_id, (user_ckey in seated_ckeys) ? user_ckey : null)
			apply_sidecar_result(user_ckey, res)
			return TRUE

		if ("mint_ticket")
			var/role = (user_ckey in seated_ckeys) ? "player" : "spectator"
			var/list/res = bridge.mint_session(user_ckey, active_match_id, role)
			if (res["ok"])
				last_ticket_by_ckey[user_ckey] = list("ticket" = res["ticket"], "wsUrl" = res["wsUrl"])
				sidecar_offline = FALSE
				last_status_message = null
			else
				apply_sidecar_result(user_ckey, res)
			return TRUE

		if ("command")
			if (!active_match_id)
				last_status_message = "No active match."
				return TRUE
			if (!(user_ckey in seated_ckeys))
				last_status_message = "Spectators cannot submit game commands."
				return TRUE
			var/raw_payload = params ? params["payload"] : null
			if (!istext(raw_payload) || !length(raw_payload) || length(raw_payload) > 16384)
				last_status_message = "Invalid command payload."
				return TRUE
			var/list/cmd = null
			try
				cmd = json_decode(raw_payload)
			catch
				cmd = null
			if (!islist(cmd) || !istext(cmd["type"]))
				last_status_message = "Malformed command JSON."
				return TRUE
			var/list/res = bridge.send_command(active_match_id, user_ckey, cmd)
			apply_sidecar_result(user_ckey, res)
			return TRUE

	return FALSE

// Standalone / Hub entry datum (lazy, never an eager global list) so players
// in a dedicated BYOND MTGPocket lobby or without a nearby table can open the
// Arena UI directly from Dream Seeker.
var/global/obj/structure/mtg_table/mtgpocket_lobby_table_instance = null

/proc/mtgpocket_lobby_table()
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /obj/structure/mtg_table
#endif
	if (!mtgpocket_lobby_table_instance)
		mtgpocket_lobby_table_instance = new /obj/structure/mtg_table
		mtgpocket_lobby_table_instance.name = "MTGPocket Arena"
	return mtgpocket_lobby_table_instance

/client/verb/open_mtgpocket_arena()
	set name = "Open MTGPocket Arena"
	set category = "OOC"
	if (!mob)
		return
	var/obj/structure/mtg_table/table = mtgpocket_lobby_table()
	table.ui_interact(mob, state = interactive_state)
