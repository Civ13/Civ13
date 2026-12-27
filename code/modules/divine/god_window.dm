// ============================================================
// The god's window (playable gods expansion, step 2). Hidden mechanic: keep it
// out of changelog lines, the wiki and the public Crafting Atlas.
// ------------------------------------------------------------
// Divine Patron opens one panel window (tgui_panel.dm) instead of a plain list:
//
//   Today       the god's standing, reserve, what is left today, war and champion
//   Prayers     uses waiting for an answer, and what was last prayed to the god
//   Followers   each follower in this land, with what the god can do for them
//   Acts        domain acts, rites and favours with their prices
//   Signs       dreams, omens and prophecies (divine_portents.dm)
//   Faiths      the god's faiths and their open trials
//   Other gods  standing with every other god, what allies do together, the council
//               and the holy war
//   Staff       tools only staff have
//
// The window decides nothing. Every button leads to the same proc as before,
// which checks rights, claim, reserve and target again. A tool is reached by
// its name, and only if god_window_tools() lists it for this viewer now.
// Nothing refreshes on a timer: a button press, a prayer, an answered request
// and news for the god (god_window_refresh) redraw it.
//
// A God-role player (divine_god_role.dm) sees names only, never keys or karma.
// Later features add a section to a tab, or a tab to god_window_tabs().
// ============================================================

#define GOD_WINDOW_PRAYERS 10      // spoken prayers kept per god, in memory only
#define GOD_WINDOW_FOLLOWERS 60    // followers listed at once

/client/var/tmp/datum/god_window/god_window = null

// god key -> list(list("who" = weakref, "name", "text", "at" = world.time)), oldest first.
var/global/list/god_window_prayers = null

/datum/god_window
	var/client/viewer = null
	var/tab = "today"
	var/staff = FALSE

/datum/god_window/New(client/C)
	..()
	viewer = C

/datum/god_window/Destroy()
	GLOB.nanomanager.close_uis(src)
	if (viewer && viewer.god_window == src)
		viewer.god_window = null
	viewer = null
	return ..()

/datum/topic_state/god_window/can_use_topic(src_object, mob/user)
	var/datum/god_window/W = src_object
	if (!istype(W) || !W.viewer || !user || user.client != W.viewer || !divine_client_allowed(W.viewer))
		return STATUS_CLOSE
	return STATUS_INTERACTIVE

/client/proc/god_window_open(tab)
	if (!mob || !divine_rights(src))
		return FALSE
	if (!god_window)
		god_window = new /datum/god_window(src)
	if (tab)
		god_window.tab = tab
	var/claim = divine_claim_of(src)
	if (claim)
		pantheon_touch(claim, ckey) // pantheon.dm: acting as the god keeps it awake
		divine_providence_of(claim) // ensure event-driven providence provider is active
	god_window.ui_interact(mob)
	return TRUE

// Redraws the window of everyone who speaks as god.
/proc/god_window_refresh(god)
	for (var/client/C in divine_online_operators(god))
		if (C.god_window)
			GLOB.nanomanager.update_uis(C.god_window)

/datum/god_window/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	if (!viewer || !user || user.client != viewer)
		return
	staff = divine_staff_client(viewer) ? TRUE : FALSE
	open_panel(user, "Divine Patron", 760, 720, sections(divine_claim_of(viewer), viewer.ckey), ui_key = ui_key, ui = ui, force_open = force_open, state = /datum/topic_state/god_window)

// ---- What the window offers ---------------------------------------------------------

/proc/god_window_tabs(claim, staff)
	. = list()
	if (claim)
		. += list("today" = "Today", "prayers" = "Prayers", "followers" = "Followers", "acts" = "Acts", "signs" = "Signs", "faiths" = "Faiths", "gods" = "Other gods")
	else
		. += list("today" = "Today")
	if (staff)
		. += list("staff" = "Staff")

// The tools (divine_patron_act, admin/verbs/divine_patron.dm) under each tab.
/proc/god_window_tools(tab, claim, staff)
	switch (tab)
		if ("today")
			return claim ? list("Pantheon", "Speak to the faithful", "Pantheon channel", "Stop speaking as a god") : list("Speak as a god", "Pantheon", "Pantheon channel")
		if ("prayers")
			return claim ? list("Speak to the faithful") : list()
		if ("followers")
			return claim ? list("Initiate a follower", "Teach an invocation", "Take back an invocation", "Release a follower", "Renounce a follower", "List followers", "Permissions", "Permission policy", "Recent uses", "List apostates", "List enchantments", "Strip enchantment", "Set customs", "Set rites", "Promote or demote", "Champion", "Saints") : list()
		if ("acts")
			return claim ? list("Grant favour", "Send disfavour", "Lift a favour", "Divine reserve") : list()
		if ("faiths")
			return claim ? list("Faiths", "Trials", "Taboo stances") : list()
		if ("gods")
			return claim ? list("Holy war") : list()
		if ("staff")
			return staff ? list("Set my divine name", "Tend repositories", "List the stained", "Heteromorph forms", "Offerings of the self") : list()
	return list()

/datum/god_window/proc/who(mob/M)
	if (!M)
		return "someone"
	return staff ? "[M.real_name] ([M.ckey ? M.ckey : "no player"])" : M.real_name

/datum/god_window/proc/tool_buttons(claim)
	. = list()
	for (var/tool in god_window_tools(tab, claim, staff))
		. += list(panel_button(tool, "tool", tool))

// ---- The sections --------------------------------------------------------------------

/datum/god_window/proc/sections(claim, viewer_ckey)
	var/list/tabs = god_window_tabs(claim, staff)
	if (!(tab in tabs))
		tab = "today"
	var/list/tab_buttons = list()
	for (var/id in tabs)
		var/label = tabs[id]
		if (id == "prayers")
			var/waiting = length(god_window_requests(claim, viewer_ckey))
			if (waiting)
				label = "[label] ([waiting])"
		tab_buttons += list(panel_button(label, "tab", id, selected = (id == tab)))
	. = list(panel_section(claim ? "[divine_label_for(claim)]" : "No god", buttons = tab_buttons))
	switch (tab)
		if ("today")
			. += today_sections(claim, viewer_ckey)
		if ("prayers")
			. += prayer_sections(claim, viewer_ckey)
		if ("followers")
			. += follower_sections(claim)
		if ("acts")
			. += act_sections(claim)
		if ("signs")
			. += sign_sections(claim)
		if ("faiths")
			. += faith_sections(claim)
		if ("gods")
			. += god_sections(claim)
	var/list/tools = tool_buttons(claim)
	if (tools.len)
		. += list(panel_section("More", buttons = tools))

/datum/god_window/proc/today_sections(claim, viewer_ckey)
	. = list()
	if (!claim)
		var/label = divine_identity_label(divine_identity_of(viewer_ckey))
		var/note = "You are not speaking as any god."
		if (label)
			note += " Players see you as [label]."
		else
			note += staff ? " Set your divine name first, under Staff." : " Staff have not given you a god yet."
		. += list(panel_section("Today", notes = list(note)))
		return
	var/list/row = pantheon_god(claim, FALSE)
	var/status = pantheon_status(claim)
	var/list/reserve = divine_reserve_load()[claim]
	var/fed = islist(reserve) && reserve["day"] == pantheon_today() ? round(reserve["fed"]) : 0
	var/list/M = god_might_of(claim)
	var/list/rows = list(
		panel_row("Standing", status, status == "active" ? "good" : "warn"),
		panel_row("Domains", row && length(row["domains"]) ? english_list(row["domains"]) : "none chosen", row && length(row["domains"]) ? null : "warn"),
		panel_row("Ethos", row ? row["ethos"] : "none"),
		panel_row("Might", M["might"]),
		panel_row("Reserve", "[round(divine_reserve_of(claim))] of [divine_reserve_capacity(claim)]"),
		panel_row("Fed today", "[fed] of [god_balance_num("reserve_daily", 1000)]"))
	. += list(panel_section("Today", rows = rows))
	var/list/left = list(
		panel_row("Domain acts", god_window_left(claim, "act", "act_daily", 3)),
		panel_row("Rites", god_window_left(claim, "rite", "rite_daily", 3)),
		panel_row("High favours", god_window_left(claim, "favour_high", "favour_high_daily", 3)))
	. += list(panel_section("Left today", rows = left))
	var/list/news = list()
	var/waiting = length(god_window_requests(claim, viewer_ckey))
	news += list(panel_row("Prayers waiting", waiting ? "[waiting]" : "none", waiting ? "ready" : "muted"))
	var/list/champion = divine_champion_of(claim)
	news += list(panel_row("Champion", champion ? champion["name"] : "none", champion ? null : "muted"))
	var/list/W = divine_war_of(claim)
	news += list(panel_row("Holy war", W ? god_window_war_text(claim, W) : "none", W ? "warn" : "muted"))
	. += list(panel_section("Now", rows = news))

/proc/god_window_left(god, kind, key, fallback)
	var/cap = god_balance_num(key, fallback)
	return "[max(0, cap - pantheon_daily_count(god, kind))] of [cap]"

/proc/god_window_war_text(god, list/W)
	var/first = divine_war_side(W, god) == "a" // an ally's side counts as its own
	var/hours = max(0, round((W["until"] - world.realtime) / 36000, 0.1))
	return "against [divine_label_for(first ? W["b"] : W["a"])], sites and relics taken [divine_war_sites(W, first ? "a" : "b")] to [divine_war_sites(W, first ? "b" : "a")], [hours] h left"

// Uses waiting for this viewer's answer as god (covenant.dm).
/proc/god_window_requests(god, viewer_ckey)
	. = list()
	for (var/datum/divine_use_request/R in divine_pending_requests)
		if (R.covenant && R.covenant.caster && R.covenant.deity_id == god && (viewer_ckey in R.covenant.operator_ckeys))
			. += R

/datum/god_window/proc/prayer_sections(claim, viewer_ckey)
	. = list()
	var/list/items = list()
	for (var/datum/divine_use_request/R in god_window_requests(claim, viewer_ckey))
		var/mob/living/human/caster = R.covenant.caster
		var/mob/target = R.target
		var/detail = "Asks for [divine_invocation_names_get()[R.spell_id]]"
		if (ismob(target) && target != caster)
			detail += " on [who(target)]"
		if (R.state == "requested")
			items += list(panel_item(who(caster), "[detail]. Unanswered, it fades within a minute.", list(panel_button("Grant", "grant", "\ref[R]"), panel_button("Refuse", "refuse", "\ref[R]"))))
		else
			items += list(panel_item(who(caster), "[detail]. Already granted and under way."))
	. += list(panel_section("Waiting for your answer", items = items, empty = "No one is asking for an invocation."))
	var/list/spoken = list()
	var/list/heard = islist(god_window_prayers) ? god_window_prayers[claim] : null
	for (var/i in length(heard) to 1 step -1)
		var/list/P = heard[i]
		var/datum/weakref/W = P["who"]
		var/mob/living/human/H = W ? W.resolve() : null
		var/list/buttons = null
		if (istype(H) && !QDELETED(H) && H.stat != DEAD)
			if (divine_book_key(H.divine_patron) == claim)
				buttons = list(panel_button("Answer", "answer", "\ref[H]"))
			else if (!H.divine_patron)
				buttons = list(panel_button("Invite", "invite", "\ref[H]"))
		var/minutes = round((world.time - P["at"]) / 600)
		spoken += list(panel_item(staff && H ? who(H) : P["name"], "\"[P["text"]]\" ([minutes ? "[minutes] min ago" : "just now"])", buttons))
	. += list(panel_section("Last prayers to you", items = spoken, empty = "No one has prayed to you since this land last started."))

// A spoken prayer (pray.dm). Kept in memory only, the last few for each god.
/proc/god_window_prayer_heard(deity, mob/M, text)
	var/god = divine_book_key(deity)
	if (!god || !M || !text)
		return
	if (!islist(god_window_prayers))
		god_window_prayers = list()
	var/list/heard = god_window_prayers[god]
	if (!islist(heard))
		heard = list()
		god_window_prayers[god] = heard
	heard += list(list("who" = WEAKREF(M), "name" = M.real_name, "text" = html_decode(text), "at" = world.time))
	while (heard.len > GOD_WINDOW_PRAYERS)
		heard.Cut(1, 2)
	god_window_refresh(god)

// The living followers of god in this land, those awake first.
/proc/god_window_followers(god)
	var/list/awake = list()
	var/list/asleep = list()
	for (var/mob/living/human/H in human_mob_list)
		if (QDELETED(H) || H.stat == DEAD || !get_turf(H) || divine_book_key(H.divine_patron) != god)
			continue
		if (H.client)
			awake += H
		else
			asleep += H
	return awake + asleep

/datum/god_window/proc/follower_sections(claim)
	var/list/items = list()
	var/list/followers = god_window_followers(claim)
	for (var/mob/living/human/H in followers)
		if (items.len >= GOD_WINDOW_FOLLOWERS)
			break
		var/list/bits = list(H.client ? "awake" : "away")
		if (H.religion && H.religion != "none")
			bits += "of [H.religion]"
		var/list/F = H.divine_favour_now()
		if (F && F["god"] == claim)
			bits += "carries your [lowertext(divine_favour_name(F["tier"], F["sign"]))]"
		for (var/act in H.divine_gifts)
			var/list/G = H.divine_gift(act)
			if (G && G["god"] == claim)
				bits += "carries your gift of [act]"
		if (!H.magic_allowed())
			bits += "has not verified a Discord account"
		var/ref = "\ref[H]"
		var/list/buttons = list()
		if (H.client)
			buttons += list(panel_button("Speak", "answer", ref))
		buttons += list(panel_button("Favour", "favour", ref), panel_button("Disfavour", "disfavour", ref), panel_button("Teach", "teach", ref), panel_button("Dream", "dream", ref))
		items += list(panel_item(who(H), capitalize(jointext(bits, ", ")), buttons))
	var/list/notes = followers.len > items.len ? list("Showing [items.len] of [followers.len].") : null
	return list(panel_section("Followers in this land", notes = notes, items = items, empty = "None of your followers is in this land."))

/datum/god_window/proc/act_sections(claim)
	. = list()
	var/list/row = pantheon_god(claim, FALSE)
	var/list/items = list()
	if (row && islist(row["domains"]))
		for (var/act in row["domains"])
			var/why = divine_act_refusal(claim, act)
			items += list(panel_item("[divine_act_name(act)] ([act])", "[divine_act_about(act)] Costs [divine_act_cost(claim, act)].[why ? " Not now: [why]." : ""]", list(panel_button("Work it", "act", act, disabled = !!why))))
	. += list(panel_section("Domain acts, [god_window_left(claim, "act", "act_daily", 3)] left today", notes = list("Your reserve holds [round(divine_reserve_of(claim))].[divine_avatar_acting(claim) ? " Your avatar walks, so these cost less." : ""]"), items = items, empty = "Choose your domains first, in Today under Pantheon, to get one act for each."))
	var/list/rites = list()
	var/list/kinds = divine_rite_kinds()
	for (var/kind in kinds)
		var/why = divine_rite_refusal(claim, kind)
		rites += list(panel_item(kinds[kind], "Costs [divine_rite_cost(kind, claim)].[why ? " Not now: [why]." : ""]", list(panel_button("Work it", "rite", kind, disabled = !!why))))
	. += list(panel_section("Rites, [god_window_left(claim, "rite", "rite_daily", 3)] left today", items = rites))
	var/list/lines = list()
	var/list/T = divine_favour_tiers()
	for (var/i in 1 to T.len)
		var/list/tier = T[i]
		lines += list(list(divine_favour_name(i, 1), divine_favour_cost(claim, i, 1), divine_favour_name(i, -1), divine_favour_cost(claim, i, -1), "[tier["hours"]] h"))
	. += list(panel_section("Favour and disfavour, [god_window_left(claim, "favour_high", "favour_high_daily", 3)] high ones left today", table = panel_table(list("Favour", "Cost", "Disfavour", "Cost", "Lasts"), lines)))

/datum/god_window/proc/sign_sections(claim)
	. = list()
	var/why = divine_portent_refusal(claim, "dream")
	var/list/items = list()
	for (var/list/D in divine_dreams_waiting(claim))
		items += list(panel_item(D["name"], "\"[html_decode(D["text"])]\""))
	. += list(panel_section("Dreams, [god_window_left(claim, "dream", "dream_daily", 10)] left today", notes = list("A follower dreams it when they next wake from a sleep, in any land. Costs [divine_portent_cost("dream")].[why ? " Not now: [why]." : ""]"), items = items, empty = "No dream is waiting to be dreamt.", buttons = list(panel_button("Send a dream", "dream", "", disabled = !!why))))
	why = divine_portent_refusal(claim, "omen")
	var/list/signs = list()
	var/list/omens = divine_omens()
	for (var/kind in omens)
		signs += list(panel_item(omens[kind][1], omens[kind][4], list(panel_button("Show it", "omen", kind, disabled = !!why))))
	. += list(panel_section("Omens, [god_window_left(claim, "omen", "omen_daily", 1)] left today", notes = list("Everyone awake in this land notices. Only your followers know it is yours. Costs [divine_portent_cost("omen")].[why ? " Not now: [why]." : ""]"), items = signs))
	why = divine_portent_refusal(claim, "prophecy")
	var/list/told = list()
	var/list/all = divine_prophecies_of(claim)
	for (var/i in all.len to 1 step -1)
		var/list/P = all[i]
		told += list(panel_item(html_decode(divine_prophecy_line(P)), null, divine_prophecy_open(P) ? list(panel_button("Declare it fulfilled", "fulfil", P["id"])) : null))
	. += list(panel_section("Prophecies, [god_window_left(claim, "prophecy", "prophecy_daily", 1)] left today", notes = list("Your followers in every land hear it and can read it at an altar. Costs [divine_portent_cost("prophecy")].[why ? " Not now: [why]." : ""]"), items = told, empty = "You have foretold nothing yet.", buttons = list(panel_button("Speak a prophecy", "prophecy", 1, disabled = !!why))))

/datum/god_window/proc/faith_sections(claim)
	. = list()
	var/list/items = list()
	for (var/name in faith_god_faiths(claim))
		var/list/F = faith_get(name)
		if (!F)
			continue
		var/detail = "Led by [F["head_name"] || "no one"]. [faith_members_here(name)] members in this land."
		if (islist(F["missing"]) && length(F["missing"]))
			detail += " Falls short of your requirements."
		items += list(panel_item(name, detail))
	. += list(panel_section("Your faiths", items = items, empty = "No faith is yours yet.", buttons = list(panel_button("Ledger and requirements", "ledger"))))
	var/list/trials = list()
	for (var/list/T in divine_trials_open(claim))
		var/list/done = T["done"]
		trials += list(panel_item("[capitalize(divine_trial_kind_text(T))]", "Set to [T["faith"]]. Reward: [divine_trial_reward_text(T)]. [length(done)] of [T["winners"]] fulfilled it."))
	. += list(panel_section("Open trials", items = trials, empty = "You have set no trial."))
	var/why = divine_relic_refusal(claim)
	var/list/relics = list()
	for (var/list/R in divine_relics_of(claim))
		relics += list(panel_item(R["name"], "[R["was"] ? "Once \a [R["was"]]. " : ""][divine_relic_history(R)][R["holder_god"] && R["holder_god"] != claim ? " In the hands of a follower of [divine_label_for(R["holder_god"])]." : ""]", list(panel_button("Let it go", "unrelic", R["id"]))))
	. += list(panel_section("Relics", notes = list("Its bearer is in better spirits and learns a little faster, unless they follow another god. Costs [divine_relic_cost()].[why ? " Not now: [why]." : ""]"), items = relics, empty = "You have no relic.", buttons = list(panel_button("Make a relic", "relic", 1, disabled = !!why))))

/datum/god_window/proc/god_sections(claim)
	. = list()
	var/list/W = divine_war_of(claim)
	if (W)
		var/list/beside = divine_war_gods(W, divine_war_side(W, claim)) - claim
		var/list/names = list()
		for (var/god in beside)
			names += divine_label_for(god)
		. += list(panel_section("Holy war", notes = list("You are at war [god_window_war_text(claim, W)].[names.len ? " Beside you: [english_list(names)]." : ""]")))
	var/list/asked = list()
	for (var/list/A in divine_joint_asks(claim))
		var/list/T = divine_joint_trial(A["from"], A["trial"])
		asked += list(panel_item("[divine_label_for(A["from"])] asks you to set this trial too", "[capitalize(divine_trial_kind_text(T))]. Reward: [divine_trial_reward_text(T)].", list(panel_button("Set it", "joint_yes", A["id"]), panel_button("Refuse", "joint_no", A["id"]))))
	if (asked.len)
		. += list(panel_section("Joint trials", items = asked))
	if (god_feature_enabled("council"))
		. += list(council_section(claim))
	var/list/items = list()
	for (var/key in pantheon_all_gods())
		if (key == claim || pantheon_god_fallen(key))
			continue
		var/list/row = pantheon_god(key, FALSE)
		var/now = pantheon_relation(claim, key)
		var/list/buttons = list()
		for (var/state in pantheon_relation_states())
			buttons += list(panel_button(capitalize(state), "stand_[state]", key, disabled = (state == now), selected = (state == now)))
		var/help = ""
		if (divine_allied(claim, key))
			buttons += list(panel_button("Pledge", "pledge", key), panel_button("Joint trial", "joint", key))
			if (!divine_war_join_refusal(claim, key))
				buttons += list(panel_button("Join its war", "joinwar", key))
			var/given = divine_pledge_left(claim, key)
			var/had = divine_pledge_left(key, claim)
			help = "[given ? "It may draw [given] from you. " : ""][had ? "You may draw [had] from it. " : ""]"
		var/asks = god_window_asks(key, claim)
		items += list(panel_item(divine_label_for(key), "[row && length(row["domains"]) ? "Of [english_list(row["domains"])]. " : ""][pantheon_god_asleep(key) ? "Silent of late. " : ""][help][asks ? "Asks to be [asks] with you." : ""]", buttons))
	. += list(panel_section("Other gods", notes = list("Rival and neutral take effect at once. Allied and feud need both gods to ask."), items = items, empty = "There is no other god."))

/datum/god_window/proc/council_section(claim)
	var/list/C = divine_council()
	if (C && !C["result"])
		var/list/count = divine_council_count(C)
		var/mine = C["votes"][claim]
		var/hours = max(0, round((C["until"] - world.realtime) / 36000, 0.1))
		return panel_section("Council", notes = list("[divine_label_for(C["by"])] asks the gods to agree. [count[1]] yes, [count[2]] no; [hours] h left."), items = list(panel_item(divine_council_text(C), null, list(panel_button("Yes", "council_yes", C["id"], selected = (mine == "yes")), panel_button("No", "council_no", C["id"], selected = (mine == "no"))))))
	var/list/notes = list("One god a week may put a matter to all the others.")
	if (C)
		var/ruling = isnum(C["rule_until"]) && C["rule_until"] > world.realtime
		notes += "Last council, [C["result"]]: [divine_council_text(C)].[ruling ? " It holds for [round((C["rule_until"] - world.realtime) / 36000, 0.1)] h more." : ""]"
	var/why = divine_council_refusal(claim)
	if (why)
		notes += "Not now: [why]."
	return panel_section("Council", notes = notes, buttons = list(panel_button("Call a council", "council", 1, disabled = !!why)))

// What god a has asked of god b and b has not agreed to, or null.
/proc/god_window_asks(a, b)
	var/list/row = pantheon_load()["relations"][pantheon_pair(a, b)]
	return islist(row) && islist(row["wants"]) ? row["wants"][divine_book_key(a)] : null

// ---- Buttons --------------------------------------------------------------------------

/datum/god_window/ui_actions(ui_key)
	return list("tab", "tool", "grant", "refuse", "answer", "invite", "favour", "disfavour", "teach", "act", "rite", "dream", "omen", "prophecy", "fulfil", "relic", "unrelic", "pledge", "joint", "joint_yes", "joint_no", "joinwar", "council", "council_yes", "council_no", "ledger", "stand_allied", "stand_neutral", "stand_rival", "stand_feud")

/datum/god_window/ui_act(action, list/params, mob/user, datum/nanoui/ui)
	if (!viewer || !user || user.client != viewer || !divine_rights(user))
		return TRUE
	var/value = params["value"]
	if (action == "tab")
		if (value in god_window_tabs(divine_claim_of(viewer), divine_staff_client(viewer)))
			tab = value
		return TRUE
	work(action, value)
	return TRUE

// The tools ask questions of their own, so the button press doesn't wait for them.
/datum/god_window/proc/work(action, value)
	set waitfor = FALSE
	var/client/C = viewer
	var/claim = divine_claim_of(C)
	if (action == "tool")
		if (value in god_window_tools(tab, claim, divine_staff_client(C)))
			C.divine_patron_act(value)
	else if (claim)
		pantheon_touch(claim, C.ckey)
		god_work(C, claim, action, value)
	if (!QDELETED(src))
		GLOB.nanomanager.update_uis(src)

/datum/god_window/proc/god_work(client/C, claim, action, value)
	switch (action)
		if ("grant", "refuse")
			for (var/datum/divine_use_request/R in god_window_requests(claim, C.ckey))
				if ("\ref[R]" == value && R.state == "requested")
					if (action == "grant")
						divine_grant(R, C)
					else
						divine_refuse(R, C)
					return
			to_chat(C, SPAN_NOTICE("That prayer is no longer waiting."))
		if ("answer", "favour", "disfavour", "teach")
			for (var/mob/living/human/H in god_window_followers(claim))
				if ("\ref[H]" == value)
					switch (action)
						if ("answer")
							C.divine_answer_prayer(H)
						if ("favour")
							C.divine_patron_act("Grant favour", H)
						if ("disfavour")
							C.divine_patron_act("Send disfavour", H)
						if ("teach")
							C.divine_patron_act("Teach an invocation", H)
					return
			to_chat(C, SPAN_NOTICE("They are no longer here."))
		if ("invite")
			var/list/heard = islist(god_window_prayers) ? god_window_prayers[claim] : null
			for (var/list/P in heard)
				var/datum/weakref/W = P["who"]
				var/mob/living/human/H = W ? W.resolve() : null
				if (istype(H) && "\ref[H]" == value)
					C.divine_invite_follower(H)
					return
		if ("act")
			C.divine_domain_act(claim, value)
		if ("rite")
			C.divine_rite_work(claim, value)
		if ("dream")
			// The button carries the body's ref: an account must not reach a God-role player's window.
			for (var/mob/living/human/H in god_window_followers(claim))
				if ("\ref[H]" == value)
					C.divine_dream_menu(claim, "[H.magic_key()]|[H.real_name]")
					return
			C.divine_dream_menu(claim, null)
		if ("omen")
			C.divine_omen_menu(claim, value)
		if ("prophecy")
			C.divine_prophecy_menu(claim)
		if ("fulfil")
			C.divine_prophecy_fulfil_menu(claim, value)
		if ("relic")
			C.divine_relic_menu(claim)
		if ("unrelic")
			C.divine_relic_release_menu(claim, value)
		if ("pledge")
			C.divine_pledge_menu(claim, value)
		if ("joint")
			C.divine_joint_menu(claim, value)
		if ("joint_yes", "joint_no")
			C.divine_joint_answer_menu(claim, value, action == "joint_yes")
		if ("joinwar")
			C.divine_war_join_menu(claim, value)
		if ("council")
			C.divine_council_menu(claim)
		if ("council_yes", "council_no")
			var/list/council = divine_council_open()
			if (!council || council["id"] != value || !divine_council_vote(claim, copytext(action, 9), C.ckey))
				to_chat(C, SPAN_NOTICE("That council is over."))
		if ("ledger")
			C.god_ledger_open(claim)
		if ("stand_allied", "stand_neutral", "stand_rival", "stand_feud")
			var/want = copytext(action, 7)
			if (!(value in pantheon_all_gods()) || value == claim)
				return
			var/now = pantheon_want_relation(claim, value, want, C.ckey)
			if (now)
				to_chat(C, SPAN_NOTICE(now == want ? "You are now [want] with [divine_label_for(value)]." : "You asked to be [want] with [divine_label_for(value)]. You stay [now] until it agrees."))

#undef GOD_WINDOW_PRAYERS
#undef GOD_WINDOW_FOLLOWERS
