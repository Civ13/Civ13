// Gateway region (shard kind GATEWAY): a small world that stays up on the group's
// public port and hosts no play. Players and the BYOND hub only ever see this
// world, so the listing never depends on a game world's restarts or standby
// handovers (a standby that takes over a port with world.OpenPort is not listed
// again). Every player who joins is sent on through the routing relay
// (region_relay.dm) to the land their character lives in, or to the start
// region when they have none. An optional, private Characters screen helps
// choose where to continue; it cannot change slots or claim a body. Nobody
// plays, saves or starts a character here.
//
// Ordinary automatic routing asks the local agent about the client's active
// character. The opt-in chooser instead uses a read-only coordinator lookup,
// refuses incomplete answers and wakes only a confirmed destination after a
// click. The destination still makes its own admission check on arrival.
// See scripts/shard-group/README.md, "Gateway world".

// How long a player is kept trying before they are offered a manual retry.
#define GATEWAY_FORWARD_WAIT (2 MINUTES)
#define GATEWAY_RETRY_DELAY (0.5 SECONDS)
#define GATEWAY_ROSTER_RETRY_DELAY (0.3 SECONDS)
#define GATEWAY_STATUS_INTERVAL (1 MINUTES)
// The shard board polls once a minute; allow a delayed poll but not a stuck cache.
#define GATEWAY_POPULATION_MAX_AGE (3 MINUTES)

/obj/map_metadata/gateway
	building_levels = 0
	season_dry_min_z = 1
	ID = MAP_GATEWAY
	title = "Gateway"
	description = "The way in: every player is sent on to their land."
	// The cartographer's room, with a painting on the back wall
	// (region_gateway_room.dm).
	lobby_icon = 'icons/lobby/gateway_room.dmi'
	lobby_icon_wide = 'icons/lobby/gateway_room_wide.dmi'
	no_winner = "The gateway never closes."
	faction_organization = list(CIVILIAN)
	roundend_condition_sides = list(list(CIVILIAN) = /area/caribbean/gateway)
	age = "1713"
	ordinal_age = 2
	faction_distribution_coeffs = list(CIVILIAN = 1)
	battle_name = "gateway"
	mission_start_message = ""
	faction1 = CIVILIAN
	is_singlefaction = TRUE
	gamemode_vote = FALSE
	gamemode = "Gateway"
	no_time_of_day_cycle = TRUE
	valid_weather_types = list(WEATHER_NONE)
	has_hunger = FALSE
	research_active = FALSE

/obj/map_metadata/gateway/cross_message(faction)
	return ""

/obj/map_metadata/gateway/reverse_cross_message(faction)
	return ""

// The gateway round never ends.
/obj/map_metadata/gateway/update_win_condition()
	return TRUE

/area/caribbean/gateway
	name = "Gateway"
	icon_state = "green1"
	location = AREA_INSIDE
	artillery_integrity = INFINITY
	dynamic_lighting = FALSE

/proc/region_gateway_here()
	return shard_group && shard_group.enabled && shard_group.kind == "GATEWAY"

/mob/new_player/var/tmp/gateway_forwarding = FALSE
/client/var/tmp/gateway_character_lobby = FALSE // UI preference from the connection, not admission
/client/var/tmp/gateway_stop_in_room = FALSE // UI preference: stop in the room after returning from a land
/client/var/tmp/gateway_companion_mode = null // UI preference: route directly to a companion mode (e.g. "fortress")
/client/var/tmp/gateway_expected_slot = 0 // untrusted assertion; may only refuse a handoff

// The public front door of a Persistence group, not a TDM waiting room.
/proc/region_gateway_roster_address()
	if(!shard_group || !shard_group.enabled || !shard_group.gate || !shard_group.start_region)
		return null
	// peers never lists this world itself: the start region (Gaia) and the
	// gateway read their own kind, or the lobby was never open from them
	// (Val, 2026-12-02, "The gateway lobby is not available right now").
	if(region_gateway_region_kind(shard_group.gate) != "GATEWAY" || region_gateway_region_kind(shard_group.start_region) != "SURFACE" || region_gateway_battle_peer())
		return null
	return shard_group.gate_address()

/// Returns the kind of region id in this group, this world's own included, or null.
/proc/region_gateway_region_kind(id)
	if(id == shard_group.region)
		return shard_group.kind
	var/list/peer = shard_group.peers[id]
	return islist(peer) ? peer["kind"] : null

// A region lobby returns straight to the public front door. Reuse the room
// hint so the Gateway stops here rather than immediately routing them back.
/proc/region_gateway_lobby_room_url()
	if(region_gateway_here())
		return null
	var/address = region_gateway_roster_address()
	return address ? "byond://[address]?gateway_room=1" : null

/proc/region_gateway_lobby_return(mob/new_player/lobby)
	var/client/C = lobby?.client
	if(!C || usr != lobby || C.mob != lobby || QDELETED(lobby) || lobby.spawning || lobby.lobby_join_active || lobby.region_home_checking || C.next_region_go > world.time)
		return FALSE
	var/url = region_gateway_lobby_room_url()
	if(!url)
		return FALSE
	C.next_region_go = world.time + (5 SECONDS)
	C << link(device_login_link(C, civ13_voice_link(C, launcher_presence_link(C, url, shard_group.gate))))
	return TRUE

/// Sends a client on a non-gateway land back to the gateway's cartographer's room.
/proc/region_gateway_room_return(client/C)
	if(!C || !C.mob || usr != C.mob || QDELETED(C.mob) || C.next_region_go > world.time)
		return FALSE
	var/mob/new_player/lobby = C.mob
	if(istype(lobby) && (lobby.spawning || lobby.lobby_join_active || lobby.region_home_checking))
		return FALSE
	var/url = region_gateway_lobby_room_url()
	if(!url)
		return FALSE
	C.next_region_go = world.time + (5 SECONDS)
	C << link(device_login_link(C, civ13_voice_link(C, launcher_presence_link(C, url, shard_group.gate))))
	return TRUE

// Requested only as a UI hint. Never pass a slot, owner key, or route on a
// connect URL; the new world derives those from the authenticated client.
/proc/region_gateway_open_roster(client/C)
	var/address = region_gateway_roster_address()
	if(!accolade_client_ckey(C) || !address || character_lobby_departure_refusal(C))
		return FALSE
	C << link(device_login_link(C, civ13_voice_link(C, launcher_presence_link(C, "byond://[address]?character_lobby=1", shard_group.gate))))
	return TRUE

/proc/region_gateway_roster_enabled(client/C)
	return region_gateway_here() && C && C.gateway_character_lobby && accolade_client_ckey(C) && region_gateway_roster_address()

/proc/region_gateway_roster_choice_allowed(client/C, list/state, slot)
	return isnum(slot) && slot == round(slot) && slot >= 1 && slot <= character_slots_max && character_slot_open(state, slot) && (slot == 1 || character_slots_verified(C))

/proc/region_gateway_active_slot(client/C, list/state)
	var/slot = state?["active"]
	return region_gateway_roster_choice_allowed(C, state, slot) ? slot : 1

// Only a play-session viewer may see their own last-played slot's saved sheet.
/proc/region_gateway_active_summary(client/C)
	if(!C || !region_gateway_here() || region_gateway_overview_session(C) || IsGuestKey(C.key))
		return null
	var/account = accolade_client_ckey(C)
	if(!account)
		return null
	var/list/state = character_slot_state(account)
	var/slot = region_gateway_active_slot(C, state)
	var/list/summary = character_summary_for(account, slot)
	// An old bed record can outlive a character replaced in the same slot.
	var/list/named = state["names"]?["[slot]"]
	if(islist(summary) && islist(named) && istext(named[1]) && summary["name"] != html_encode(named[1]))
		return null
	return summary

// Never adopt the slot from a URL. The destination still independently
// restores and verifies its record; a stale copy may not embody another slot.
/proc/region_gateway_expected_slot_ok(client/C)
	if(!C || !C.gateway_expected_slot)
		return TRUE
	var/account = accolade_client_ckey(C)
	return region_home_enabled() && account && C.character_slot == C.gateway_expected_slot && region_gateway_active_slot(C, character_slot_state(account)) == C.gateway_expected_slot

// The look of the gateway's own windows (layout and palette by Fable): the
// house browns of the panel windows, one card per choice, one button per card.
/proc/region_gateway_style()
	return {"<meta charset='utf-8'><style>
		html,body{margin:0;padding:0;background:#211c16;color:#eee5d3;font-family:Verdana,Geneva,sans-serif;font-size:13px;line-height:1.45}
		.gw{padding:14px 16px 18px}
		.gw-eyebrow{font-size:10px;letter-spacing:.14em;text-transform:uppercase;color:#c9a25c}
		.gw h1{font-family:Georgia,'Times New Roman',serif;font-weight:normal;font-size:26px;line-height:1.15;color:#f6ecd6;margin:2px 0}
		.gw-lede{color:#bfae96;margin:0 0 12px}
		.gw-card{display:flex;align-items:center;gap:12px;background:#30271e;border:1px solid #66513b;border-left:3px solid #66513b;border-radius:4px;padding:10px 12px;margin:0 0 8px}
		.gw-card.gw-current{border-left-color:#6caa68;background:#342b20}
		.gw-who{flex:1 1 auto;min-width:0}
		.gw-slot{font-size:10px;letter-spacing:.1em;text-transform:uppercase;color:#bfae96}
		.gw-name{font-family:Georgia,'Times New Roman',serif;font-size:18px;line-height:1.25;color:#f6ecd6;overflow-wrap:anywhere}
		.gw-detail{color:#bfae96;font-size:12px;margin-top:2px}
		.gw-pill{display:inline-block;vertical-align:middle;margin-left:8px;border:1px solid #66513b;border-radius:10px;padding:0 8px;font-family:Verdana,Geneva,sans-serif;font-size:11px;line-height:17px;color:#c9b9a0;background:#443623}
		.gw-pill.gw-good{border-color:#6caa68;color:#c4e8c0;background:#253b25}
		.gw-pill.gw-info{border-color:#6fb3e0;color:#cfe6f7;background:#1f3342}
		.gw-pill.gw-warn{border-color:#c77a39;color:#f3c79a;background:#3d2a18}
		a.gw-btn{flex:0 0 auto;display:inline-block;border:1px solid #b48c4d;border-radius:3px;padding:6px 14px;color:#f3e2bd;text-decoration:none;white-space:nowrap;cursor:pointer}
		a.gw-btn:hover{background:#443623}
		a.gw-btn.gw-main{background:#b48c4d;color:#1c160f;font-weight:bold}
		a.gw-btn.gw-main:hover{background:#c9a25c}
		.gw-note{color:#a99b87;font-size:11.5px;margin:10px 2px 0}
		.gw-note a{color:#9ed2ff}
		.gw-tabs{display:flex;gap:18px;border-bottom:1px solid #66513b;margin:0 0 14px}
		.gw-tabs a,.gw-tabs strong{display:block;padding:0 1px 7px;margin-bottom:-1px;font-size:14px;font-weight:normal;color:#c9b9a0;text-decoration:none;border-bottom:2px solid transparent}
		.gw-tabs a:hover{color:#f6ecd6}
		.gw-tabs strong{color:#ffd985;font-weight:bold;border-bottom-color:#ffd985}
		</style>"}

// One page of character cards (layout by Fable). A row is list(slot, safe
// name, kind, summary, wait, away), where kind is "current", "switch", "wait"
// or "locked", summary is the saved sheet or null, and wait is in seconds. away
// is null (or missing) for a card with no away choice, else list(works,
// faction_works): works is TRUE when the character works for their faction
// while the player is logged off, and faction_works is null unless they lead a
// faction, else whether its members may work while away. tabs is ready-made
// markup placed above the heading. Each card is a portrait, the name and its
// state, the saved sheet, the small away choices, and the card's one button.
/proc/region_gateway_roster_page(list/rows, tabs = "")
	var/list/cards = list({"<html><head><title>Characters</title>[region_gateway_style()]<style>
		.gw-card.gw-char{align-items:flex-start}
		.gw-char>a.gw-btn{align-self:center}
		.gw-port{flex:0 0 auto;box-sizing:content-box;width:96px;height:96px;border:1px solid #66513b;border-radius:3px;background:#261f18;overflow:hidden}
		.gw-port canvas{display:block;width:96px;height:96px;image-rendering:pixelated}
		.gw-port.gw-none{display:flex;align-items:center;justify-content:center;text-align:center;font-size:10px;letter-spacing:.1em;text-transform:uppercase;color:#8c7c66}
		.gw-sheet{margin-top:8px;padding-top:7px;border-top:1px solid #54432f}
		.gw-saved{font-size:10px;letter-spacing:.1em;text-transform:uppercase;color:#c9a25c;margin-bottom:3px}
		.gw-facts{font-size:12px;color:#eee5d3;overflow-wrap:anywhere}
		.gw-facts span{white-space:nowrap;margin-right:14px}
		.gw-facts i,.gw-sign i{font-style:normal;color:#a99b87;margin-right:5px}
		.gw-sign{font-size:12px;margin-top:2px;color:#ffd985}
		.gw-sign-text{font-size:11px;line-height:1.4;color:#bfae96;overflow-wrap:anywhere}
		.gw-skills{display:grid;grid-template-columns:1fr 1fr;gap:2px 18px;margin-top:7px}
		.gw-skill{display:flex;align-items:center;gap:6px;font-size:11px;line-height:16px;min-width:0}
		.gw-skill b{flex:0 0 70px;font-weight:normal;color:#bfae96}
		.gw-bar{flex:1 1 auto;height:5px;border-radius:2px;background:#443623;overflow:hidden}
		.gw-bar i{display:block;height:5px;background:#b48c4d}
		.gw-skill u{flex:0 0 34px;text-decoration:none;text-align:right;color:#eee5d3}
		.gw-empty{font-size:11.5px;color:#a99b87}
		.gw-away{display:flex;flex-wrap:wrap;gap:6px 24px;margin-top:9px;padding-top:8px;border-top:1px solid #54432f}
		.gw-away-row{display:flex;align-items:center;gap:8px}
		.gw-away-label{font-size:10px;letter-spacing:.1em;text-transform:uppercase;color:#c9a25c;white-space:nowrap}
		.gw-seg{display:inline-flex;border:1px solid #66513b;border-radius:3px;overflow:hidden;font-size:11px;line-height:18px;white-space:nowrap}
		.gw-seg strong,.gw-seg a{display:block;padding:0 9px}
		.gw-seg strong{font-weight:normal;background:#443623;color:#ffd985}
		.gw-seg a{color:#9ed2ff;text-decoration:underline;cursor:pointer}
		.gw-seg a:hover{background:#3a2e21;color:#cfe6f7}
		@media (max-width:560px){
			.gw-card.gw-char{flex-wrap:wrap}
			.gw-char>.gw-port{width:64px;height:64px}
			.gw-char>.gw-port canvas{width:64px;height:64px}
			.gw-char>.gw-who{flex:1 1 0}
			.gw-char>a.gw-btn{flex:1 1 100%;align-self:auto;text-align:center}
			.gw-skills{grid-template-columns:1fr}
		}
		</style></head><body><div class='gw'>[tabs]<div class='gw-eyebrow'>Private &middot; your account</div><h1>Your characters</h1><p class='gw-lede'>Choose a character to continue.</p>"})
	var/list/draws = list()
	var/explain_away = FALSE
	for(var/list/row in rows)
		var/slot = row[1]
		var/pill = ""
		var/detail = ""
		var/button = ""
		switch(row[3])
			if("current")
				pill = "<span class='gw-pill gw-good'>Current</span>"
				detail = "The character you last played."
				button = "<a class='gw-btn gw-main' href='byond://?gateway_character_slot=[slot]'>Continue</a>"
			if("switch")
				pill = "<span class='gw-pill gw-info'>Can switch</span>"
				detail = "Takes you to your current character's land, where the switch is checked."
				button = "<a class='gw-btn' href='byond://?gateway_character_slot=[slot]'>Switch</a>"
			if("wait")
				pill = "<span class='gw-pill gw-warn'>Resting</span>"
				detail = character_slot_return_wait_message(row[5])
				button = "<a class='gw-btn' href='byond://?gateway_tab=characters'>Refresh</a>"
			else
				pill = "<span class='gw-pill'>Locked</span>"
				detail = "Verify your account to play this character."
		var/list/summary = row.len >= 4 ? row[4] : null
		var/list/art = islist(summary) ? summary["portrait"] : null
		var/portrait = "<div class='gw-port gw-none'>No<br>portrait</div>"
		if(islist(art) && art.len == 4)
			portrait = "<div class='gw-port'><canvas id='gwp[slot]' width='96' height='96'></canvas></div>"
			draws += "drawArt(document.getElementById('gwp[slot]'),[art[1]],[art[2]],'[art[3]]'.split(','),unpackArt('[art[4]]',[art[1] * art[2]]),3);"
		var/list/away = row.len >= 6 ? row[6] : null
		var/away_choices = ""
		if(islist(away) && away.len >= 2)
			explain_away = TRUE
			away_choices = "<div class='gw-away'>[region_gateway_roster_away("While away", "Works", "Rests", away[1], "gateway_away=[slot]")][isnull(away[2]) ? "" : region_gateway_roster_away("Members while away", "Work", "Rest", away[2], "gateway_away=[slot]", ";whose=faction")]</div>"
		cards += "<div class='gw-card gw-char[row[3] == "current" ? " gw-current" : ""]'>[portrait]<div class='gw-who'><div class='gw-slot'>Slot [slot]</div><div class='gw-name'>[row[2]][pill]</div><div class='gw-detail'>[detail]</div>[region_gateway_roster_sheet(summary, row[2])][away_choices]</div>[button]</div>"
	if(explain_away)
		cards += "<p class='gw-note'>A character who works gets up by day while you are away and hauls, farms or fells trees for their faction, then goes back to bed at night. They can be hurt or robbed while they are up.</p>"
	cards += "<p class='gw-note'>New characters are made with Join in the land itself, not here.[region_gateway_practice_link()]</p></div>"
	if(draws.len)
		cards += "<script>[painting_draw_script()][jointext(draws, "")]</script>"
	cards += "</body></html>"
	return jointext(cards, "")

// One away choice on a card: its label and two options. The option in force is
// marked and the other is a link that sets it; the page is drawn again after.
/proc/region_gateway_roster_away(label, on_text, off_text, on, query, tail = "")
	var/on_part = on ? "<strong>&#10003; [on_text]</strong>" : "<a href='byond://?[query];works=1[tail]'>[on_text]</a>"
	var/off_part = on ? "<a href='byond://?[query];works=0[tail]'>[off_text]</a>" : "<strong>&#10003; [off_text]</strong>"
	return "<div class='gw-away-row'><span class='gw-away-label'>[label]</span><span class='gw-seg'>[on_part][off_part]</span></div>"

// The saved sheet under a card's name: when it was saved, the facts line, the
// birth sign and the skill bars. Every text value arrives html-encoded.
// card_name is the name already shown on the card, so it is not repeated.
/proc/region_gateway_roster_sheet(list/summary, card_name)
	if(!islist(summary))
		return "<div class='gw-sheet gw-empty'>No sheet yet. It is saved when this character sleeps in their bed.</div>"
	var/saved = character_summary_saved_text(summary["at"])
	var/list/sheet = list("<div class='gw-sheet'><div class='gw-saved'>Saved when they last slept[saved ? ", [saved]" : ""]</div>")
	var/list/facts = list()
	if(istext(summary["name"]) && summary["name"] != card_name)
		facts += "<span><i>Name</i>[summary["name"]]</span>"
	if(isnum(summary["age"]))
		facts += "<span><i>Age</i>[summary["age"]]</span>"
	if(istext(summary["land"]))
		facts += "<span><i>Land</i>[summary["land"]]</span>"
	if(istext(summary["faction"]))
		facts += "<span><i>Faction</i>[summary["faction"]]</span>"
	if(facts.len)
		sheet += "<div class='gw-facts'>[jointext(facts, " ")]</div>"
	if(istext(summary["sign"]))
		sheet += "<div class='gw-sign'><i>Born under</i>[summary["sign"]]</div>"
	var/sign_text = summary["sign_text"]
	if(istext(sign_text))
		// The line above already names the sign, so the summary starts after it.
		var/lead = "Born under [summary["sign"]], "
		if(istext(summary["sign"]) && findtext(sign_text, lead) == 1)
			sign_text = capitalize(copytext(sign_text, length(lead) + 1))
		sheet += "<div class='gw-sign-text'>[sign_text]</div>"
	if(istext(summary["flavor"]))
		sheet += "<div class='gw-sign-text'>[replacetext(summary["flavor"], "\n", "<br>")]</div>"
	var/list/skills = summary["skills"]
	if(islist(skills) && skills.len)
		// Bars share one scale: the highest a skill can reach.
		var/top = STAT_MAX // stats.dm
		for(var/skill in skills)
			if(isnum(skills[skill]))
				top = max(top, skills[skill])
		sheet += "<div class='gw-skills'>"
		for(var/skill in skills)
			var/value = skills[skill]
			if(!isnum(value))
				continue
			sheet += "<div class='gw-skill'><b>[skill]</b><span class='gw-bar'><i style='width:[clamp(round(value / top * 100), 2, 100)]%'></i></span><u>[value]</u></div>"
		sheet += "</div>"
	sheet += "</div>"
	return jointext(sheet, "")

/proc/region_gateway_show_roster(mob/new_player/lobby)
	var/client/C = lobby?.client
	if(!C || C.mob != lobby || !region_gateway_roster_enabled(C))
		return FALSE
	var/account = accolade_client_ckey(C)
	var/list/state = character_slot_state(account)
	var/active = region_gateway_active_slot(C, state)
	var/list/names = state["names"]
	var/list/rows = list()
	for(var/slot = 1 to character_slots_max)
		if(slot != active && !character_slot_open(state, slot))
			continue
		var/list/entry = names["[slot]"]
		var/name = islist(entry) && istext(entry[1]) ? html_encode(entry[1]) : "Character [slot]"
		var/wait = slot == active ? 0 : character_slot_return_wait(state, slot)
		var/kind = "locked"
		if(slot == active)
			kind = "current"
		else if(wait)
			kind = "wait"
		else if(region_gateway_roster_choice_allowed(C, state, slot))
			kind = "switch"
		// The sheet the character's land saved when they last slept in bed.
		var/list/summary = character_summary_for(account, slot)
		// Works or rests while away, and the same for the faction they lead (character_away.dm).
		var/list/away = kind == "locked" ? null : list(character_away_works(account, slot), summary?["leads"] ? character_away_faction_works(account, slot) : null)
		rows += list(list(slot, name, kind, summary, wait, away))
	show_browse(C, region_gateway_roster_page(rows, region_gateway_tabs(C)), "window=gateway_characters;size=700x640")
	return TRUE

/proc/region_gateway_choose_character(mob/new_player/lobby, slot)
	var/client/C = lobby?.client
	if(!C || C.mob != lobby || !region_gateway_roster_enabled(C) || lobby.gateway_forwarding)
		return FALSE
	var/list/state = character_slot_state(accolade_client_ckey(C))
	if(!region_gateway_roster_choice_allowed(C, state, slot) || (slot != region_gateway_active_slot(C, state) && character_slot_return_wait(state, slot)))
		region_gateway_show_roster(lobby)
		return FALSE
	// An alternate choice sends the active character to their own land
	// first, where the existing Characters panel can check sleep, custody,
	// cooldown and injury. The gateway deliberately writes no switch record.
	lobby.gateway_character_choice = slot
	region_gateway_forward(lobby)
	return TRUE

/mob/new_player/var/tmp/gateway_character_choice = 0

// Where the gateway sends the player with this key next: list("home" = region
// id), or list("wait" = what to tell them) while the answer is not ready. Sleeps.
/proc/region_gateway_destination(key, slot = 1, roster = FALSE)
	var/account = owner_key_for(ckey(key), slot)
	// Guests own no character and cannot travel: they start where new players do.
	if(IsGuestKey(key))
		return list("home" = shard_group.start_region)
	if(!account || !transfer_bridge || !transfer_bridge.enabled())
		if(roster || slot > 1)
			return list("wait" = "The character directory is unavailable. No character has been selected or moved.")
		return list("home" = shard_group.start_region)
	if(roster)
		return region_gateway_owner_route(account)
	var/list/answer = transfer_bridge.request("/account", list("ckey" = account, "op" = "claim"))
	var/list/result = (answer && answer["ok"] && islist(answer["result"])) ? answer["result"] : null
	if(!result)
		return list("wait" = "The world directory is not answering yet. Waiting for it...")
	switch(result["verdict"])
		if("ELSEWHERE")
			var/home = result["home"]
			if(region_home_parked_land(home))
				if(region_home_summon(account, home))
					return list("wait" = "Your character is on a land across the sea whose harbour was laid up while nobody was there. It is being made ready now, which takes a few minutes.")
				return list("wait" = "Your character is on a land across the sea that is laid up, and no word can be sent to make it ready yet. Trying again...")
			if(istext(home) && shard_group.peers[home])
				return list("home" = home)
			log_game("Gateway: [account]'s home [home] is not a region of this group.")
			return list("wait" = "Your land is not known here. Ask an admin.")
		if("PENDING")
			return list("wait" = "Your account is being settled. Waiting for the world directory...")
		if("TRAVELLING")
			return list("wait" = "Your character is still on its way between lands. It is safe; you are sent on once it arrives.")
		if("HOME")
			// Nobody can live in the gateway (shard_group.py refuses it as a start
			// region); a home here is a mistake an admin must fix.
			log_game("Gateway: the coordinator gave [account] a home in the gateway.")
			message_admins("[account]'s home is recorded as the gateway [shard_group.region], where nobody can play. Send them to a land.")
			return list("wait" = "Your home land could not be worked out. An admin has been told.")
	return list("wait" = "The world directory gave no answer yet. Waiting...")

// The roster and the dedicated session use the same non-mutating directory
// route. Their callers supply an owner established by their own admission.
/proc/region_gateway_owner_route(owner)
	var/list/reply = transfer_bridge.request("/lobby/home", list("ckey" = owner))
	var/list/status = reply?["ok"] && islist(reply["result"]) ? reply["result"] : null
	switch(status?["state"])
		if("HOME", "NO_HOME")
			var/home = status["region"]
			if(istext(home) && home != shard_group.region && shard_group.peers[home] && (status["state"] != "NO_HOME" || home == shard_group.start_region))
				return list("home" = home)
		if("PARKED")
			var/home = status["home"]
			if(region_home_parked_land(home))
				return list("parked" = home)
		if("PENDING")
			return list("wait" = "Checking your character's land. Please wait...")
		if("TRAVELLING")
			return list("wait" = "Your character is still on its way between lands. It is safe; you are sent on once it arrives.")
	return list("wait" = "The character directory cannot confirm your land yet. No character has been selected or moved.")

// The practice rooms link a waiting player is offered, or "" without a tutorial
// region that is up or can be woken (tutorial_region.dm).
/proc/region_gateway_practice_link()
	return tutorial_region_peer() ? " While you wait, <a href='byond://?gateway_practice=1'>try the practice rooms</a>; you come back here when you leave them." : ""

// Sends a lobby on to the account's land, trying again until it works or
// GATEWAY_FORWARD_WAIT passes. Admins go too: there is no work to do here.
// While the land cannot be reached the player is offered the practice rooms
// (Val, 2026-11-21: the tutorial stays available when the lands are not), and
// leaving them brings the player back here to be sent on again.
/proc/region_gateway_send_companion(mob/new_player/lobby, id)
	set waitfor = FALSE
	var/client/C = lobby?.client
	if(!C || C.mob != lobby || !region_gateway_here() || !islist(shard_group.companions))
		return FALSE
	var/key = lowertext("[id]")
	var/list/comp = shard_group.companions[key]
	if(!islist(comp))
		return FALSE
	show_browse(C, null, "window=gateway_room")
	to_chat(C, SPAN_NOTICE("Taking you to [html_encode(comp["name"])]..."))
	return shard_group.send_player_companion(C, key)

/proc/region_gateway_forward(mob/new_player/lobby)
	set waitfor = FALSE
	var/client/C = lobby ? lobby.client : null
	if(!C || C.mob != lobby || lobby.gateway_forwarding)
		return FALSE
	if(region_gateway_overview_session(C))
		return region_gateway_show_overview(lobby)
	if(C.gateway_companion_mode && islist(shard_group.companions) && shard_group.companions[C.gateway_companion_mode])
		var/target_mode = C.gateway_companion_mode
		C.gateway_companion_mode = null
		return region_gateway_send_companion(lobby, target_mode)
	var/roster = region_gateway_roster_enabled(C)
	var/choice = lobby.gateway_character_choice
	if(roster && !choice)
		return region_gateway_show_roster(lobby)
	var/persistence_front = !!region_gateway_roster_address()
	var/account = persistence_front ? accolade_client_ckey(C) : null
	var/slot = account ? region_gateway_active_slot(C, character_slot_state(account)) : 1
	lobby.gateway_forwarding = TRUE
	var/deadline = world.time + GATEWAY_FORWARD_WAIT
	var/told = null
	var/offered = FALSE
	var/sent = FALSE
	while(lobby && C && lobby.client == C && C.mob == lobby)
		var/list/where = region_gateway_destination(C.key, slot, roster)
		if(!lobby || !C || lobby.client != C || C.mob != lobby)
			break
		var/list/state = account ? character_slot_state(account) : null
		var/slot_changed = persistence_front && (account != accolade_client_ckey(C) || slot != region_gateway_active_slot(C, state))
		var/choice_refused = roster && (!region_gateway_roster_enabled(C) || !region_gateway_roster_choice_allowed(C, state, choice) || (choice != slot && character_slot_return_wait(state, choice)))
		if(slot_changed || choice_refused)
			lobby.gateway_character_choice = 0
			to_chat(C, SPAN_WARNING("Your character selection changed. Recheck your Characters screen or reconnect."))
			if(roster)
				region_gateway_show_roster(lobby)
			break
		var/home = where["home"]
		var/parked = where["parked"]
		if(roster && parked)
			var/owner = owner_key_for(account, slot)
			where["wait"] = region_home_summon(owner, parked) ? "Your character is on a laid-up land. Its harbour is being made ready; this can take a few minutes." : "Your character is on a laid-up land. Nobody could wake it yet; trying again."
			if(lobby?.client != C || C.mob != lobby)
				break
		if(home)
			var/list/peer = shard_group.peers[home]
			var/name = peer ? peer["name"] : home
			if(told != home)
				told = home
				if(roster && choice != slot)
					to_chat(C, SPAN_NOTICE("After arrival, use OOC > Characters to switch. Your current character must satisfy the land's switching rules."))
				to_chat(C, SPAN_NOTICE("Taking you to [html_encode(name)]... If nothing happens, <a href='byond://?gateway_retry=1'>try again</a>."))
			if(roster && shard_group.relay_on() && peer && peer["state"] != "UP")
				// Waking may take minutes. Ask the directory again on the
				// next pass rather than using this answer after the wait.
				if(!shard_group.peer_wakeable(home))
					shard_group.refresh_peer(home)
				if(lobby?.client != C || C.mob != lobby)
					break
				if(peer["state"] != "UP")
					var/why = shard_group.wake_peer(home, lobby)
					if(why && lobby?.client == C && C.mob == lobby)
						to_chat(C, SPAN_WARNING(why))
			else
				// A land that is up is a hop with no wait: no panel opens, and any
				// open one closes before link(). Opening and closing a browser
				// window in the same tick as link() is the likeliest trigger of
				// DreamSeeker closing on the hand-off (Val, 2026-12-02).
				var/awake = peer && peer["state"] == "UP"
				if(awake)
					// Only a panel an earlier wake opened needs closing.
					if(lobby.gateway_wake_land)
						region_gateway_wake_close(lobby)
				else
					region_gateway_wake_panel(lobby, name, "sending", "Taking you to [name]...")
				if(shard_group.send_player(C, home, !roster, roster ? slot : 0))
					sent = TRUE
					if(!awake)
						region_gateway_wake_close(lobby)
					break
		else if(where["wait"] != told)
			told = where["wait"]
			to_chat(C, SPAN_NOTICE(told))
		if(!C || lobby.client != C)
			break
		if(!offered)
			var/practice = region_gateway_practice_link()
			if(practice)
				offered = TRUE
				to_chat(C, SPAN_NOTICE(trim(practice)))
		if(world.time >= deadline)
			region_gateway_wake_panel(lobby, null, "failed", "Your land could not be reached yet. Try again, or reconnect in a few minutes.")
			to_chat(C, SPAN_WARNING("Your land could not be reached yet. <a href='byond://?gateway_retry=1'>Try again</a>, or reconnect in a few minutes.[region_gateway_practice_link()]"))
			break
		sleep(roster ? GATEWAY_ROSTER_RETRY_DELAY : GATEWAY_RETRY_DELAY)
	if(lobby)
		lobby.gateway_forwarding = FALSE
	return sent

// Count connected clients in the regions behind the gateway, not clients
// waiting to be forwarded here. Reuse the shard board's observations; this
// must not make network requests or wake sleeping regions.
/proc/region_gateway_population()
	var/players = 0
	var/unknown = 0
	for(var/id in shard_group.peers)
		var/list/peer = shard_group.peers[id]
		var/checked = peer["checked"]
		if(!isnum(checked) || world.time - checked > GATEWAY_POPULATION_MAX_AGE)
			unknown++
			continue
		// The doorman has confirmed these regions cannot host clients.
		if(peer["state"] in list("ASLEEP", "COLD", "STOPPED"))
			continue
		var/count = peer["players"]
		if(peer["state"] != "UP" || !isnum(count) || isnan(count) || isinf(count) || count < 0 || count != round(count))
			unknown++
			continue
		players += count
	return list("players" = players, "unknown" = unknown)

/proc/region_gateway_battle_peer()
	for(var/id in shard_group.peers)
		var/list/peer = shard_group.peers[id]
		if(islist(peer) && peer["kind"] == "BATTLE")
			return peer
	return null

// BYOND's built-in count is for the listed world itself. Use its status text
// for the region-wide population: the known sum as a plain number, or no line
// while no region has reported yet.
/proc/region_gateway_hub_status()
	var/list/mainland = shard_group.peers[shard_group.mainland]
	var/label = "Mainland"
	var/title = islist(mainland) && istext(mainland["map"]) ? mainland["map"] : null
	// A TDM group's front door shows the battle being fought, not the waiting room.
	var/list/battle = region_gateway_battle_peer()
	if(battle)
		label = "Battle"
		title = istext(battle["map"]) ? battle["map"] : null
	var/list/population = region_gateway_population()
	var/players = population["players"]
	var/unknown = population["unknown"]
	. = ""
	if(!unknown || unknown < length(shard_group.peers))
		. += "<b>Players across regions:</b> [players]<br>"
	// After the total: the hub keeps only the start of a status (world.dm).
	if(title)
		. += "<b>[label]:</b> [hub_status_text(title)]<br>"

// The peers' player counts change without anyone logging in here.
// Every minute it also tells the routing relay its own port: a player who joins
// the relay's port straight away (BYOND's reconnect or recent servers list keep
// it after a redirect) has no route there, and was dropped with "Connection
// failed during handshake" (2026-11-23). The relay sends such a login here.
/proc/region_gateway_status_loop()
	set waitfor = FALSE
	while(region_gateway_here())
		region_gateway_tell_relay()
		sleep(GATEWAY_STATUS_INTERVAL)
		world.update_status()

/proc/region_gateway_tell_relay()
	if(!shard_group.relay_on() || shard_group.gate != shard_group.region)
		return FALSE
	var/list/reply = shard_group.ask_relay("gate=1&port=[region_address_port(shard_group.address)]")
	return reply && reply["ok"]

/hook/startup/proc/region_gateway_startup()
	if(region_gateway_here())
		region_gateway_status_loop()
	return TRUE

#undef GATEWAY_FORWARD_WAIT
#undef GATEWAY_RETRY_DELAY
#undef GATEWAY_ROSTER_RETRY_DELAY
#undef GATEWAY_STATUS_INTERVAL
#undef GATEWAY_POPULATION_MAX_AGE
