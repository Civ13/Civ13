// Faction recruitment stations and the recruitment panel (#4237 stage 3).
//
// A station is a buildable stall a faction leader designates for their
// faction. It is only an entry point: the policy, applications and offers live
// in map.faction_recruitment (faction_recruitment.dm), so destroying, moving or
// stealing a station never loses or hands over a queue. Applicants act only
// while standing next to a designated station; leaders and recruiters can also
// open the review panel from the Faction tab anywhere.

/obj/structure/recruitment_station
	name = "recruitment station"
	desc = "A stall where people can apply to join a faction. Its faction's leader designates it."
	icon = 'icons/obj/vending.dmi'
	icon_state = "recruitment_stall"
	density = TRUE
	anchored = TRUE
	flammable = TRUE
	// The faction this station recruits for, by name. faction_rename.dm
	// rewrites vars called "faction", so a rename keeps the binding.
	var/faction = null

/obj/structure/recruitment_station/New()
	..()
	recruitment_stations |= src
	update_icon()

/obj/structure/recruitment_station/Destroy()
	recruitment_stations -= src
	return ..()

/obj/structure/recruitment_station/update_icon()
	overlays.Cut()
	name = faction ? "[faction] recruitment station" : initial(name)
	if (!faction || !map)
		return
	var/list/civ_data = map.custom_civs[faction]
	if (!islist(civ_data) || civ_data.len < 8)
		return
	var/image/primary = image(icon = icon, icon_state = "[icon_state]_overlay_primary")
	primary.color = civ_data[7]
	var/image/secondary = image(icon = icon, icon_state = "[icon_state]_overlay_secondary")
	secondary.color = civ_data[8]
	overlays += primary
	overlays += secondary

/obj/structure/recruitment_station/examine(mob/user)
	..()
	if (!faction)
		to_chat(user, "It has not been designated for a faction yet.")
		var/mob/living/human/H = user
		if (istype(H) && H.civilization && H.civilization != "none" && map && map.is_faction_leader(H, H.civilization))
			to_chat(user, "[H.civilization] has [recruitment_station_count(H.civilization)] of the [recruitment_station_limit()] recruitment stations a faction may have.")
	else if (!map || !map.recruitment_supported(faction))
		to_chat(user, "It is marked for [faction], which is not recruiting here.")
	else if (province_station_problem(src))
		to_chat(user, "It is marked for [faction], but stands idle: [province_station_problem(src)].")
	else
		to_chat(user, "It recruits for [faction]: [recruitment_policy_summary(map.recruitment_policy(faction))].")

// Valid for recruiting: designated for a faction that can recruit here.
/// Returns TRUE when this station belongs to a faction that can recruit here and is placed validly.
/obj/structure/recruitment_station/proc/valid_for_recruitment()
	return faction && map && map.recruitment_supported(faction) && isturf(loc) && !province_station_problem(src)

/obj/structure/recruitment_station/attack_hand(mob/living/human/user)
	if (!ishuman(user))
		return
	user.open_recruitment_panel(src)

// --- Station limit -----------------------------------------------------------
// Val, 2026-11-22: "There should be a limit to how many faction recruiting
// stations can exist for any single faction" (3 by default). Anyone may build
// the stall; the limit applies when a leader designates one. Stations already
// designated over a lowered limit keep working, but the faction cannot
// designate another until it releases or loses enough to be under the limit.
// Counted in this world: each region's factions and stations are its own.

/// Returns the maximum number of recruitment stations per faction.
/proc/recruitment_station_limit()
	return config && isnum(config.recruitment_station_limit) ? config.recruitment_station_limit : 3

/// Returns the number of recruitment stations faction has.
/proc/recruitment_station_count(faction)
	. = 0
	if (!faction)
		return
	for (var/obj/structure/recruitment_station/S in recruitment_stations)
		if (S.faction == faction && !QDELETED(S))
			.++

// Why faction cannot designate another station, or null.
/// Returns a message when faction has reached the station limit, else null.
/proc/recruitment_station_limit_problem(faction)
	var/limit = recruitment_station_limit()
	var/count = recruitment_station_count(faction)
	if (count < limit)
		return null
	return "[faction] already has [count] recruitment station[count == 1 ? "" : "s"], and a faction may have at most [limit]. Release one of them (open it and choose Release this station) before designating this one."

/// Admin verb to set the maximum number of recruitment stations per faction.
/client/proc/set_recruitment_station_limit()
	set category = "Special"
	set name = "Set Recruitment Station Limit"
	if (!check_rights(R_SERVER) || !config)
		return
	var/current = recruitment_station_limit()
	var/value = player_input(src, "The most recruitment stations one faction may have designated in this world (1-50). Factions already over a lower limit keep their stations but cannot designate more. This lasts until the next restart; set RECRUITMENT_STATION_LIMIT in the host settings to keep it.", "Recruitment Station Limit", current, "num", null, TRUE)
	if (!isnum(value))
		return
	value = min(50, max(1, round(value)))
	if (value == current)
		return
	config.recruitment_station_limit = value
	log_admin("[key_name(src)] set the recruitment station limit from [current] to [value].")
	message_admins("[key_name_admin(src)] set the recruitment station limit from [current] to [value].", key_name(src))

// --- Panel -----------------------------------------------------------------

/datum/recruitment_panel
	var/mob/living/human/viewer // holder
	// null: the remote review panel from the Faction tab.
	var/obj/structure/recruitment_station/station

/datum/recruitment_panel/New(mob/living/human/H, obj/structure/recruitment_station/S)
	viewer = H
	station = S

/mob/living/human/var/tmp/datum/recruitment_panel/recruitment_panel = null

/// Opens the recruitment panel for this human, optionally at station S.
/mob/living/human/proc/open_recruitment_panel(obj/structure/recruitment_station/S = null)
	if (!nano_viewer_present(src) || !map)
		return
	if (S && !Adjacent(S))
		return
	if (recruitment_panel && recruitment_panel.station != S)
		GLOB.nanomanager.close_uis(recruitment_panel)
		recruitment_panel = null
	if (!recruitment_panel)
		recruitment_panel = new /datum/recruitment_panel(src, S)
	recruitment_panel.ui_interact(src)

/// Verb to review your faction's recruitment applications and rules.
/mob/living/human/proc/recruitment_applications()
	set name = "Recruitment Applications"
	set category = "Faction"
	set desc = "Review your faction's recruitment applications and rules."
	if (!map || !map.allows_custom_factions())
		return
	if (!civilization || civilization == "none" || !map.can_recruit_for_faction(src, civilization))
		to_chat(src, SPAN_WARNING("Only your faction's leader and members with the Recruitment permission can review applications."))
		return
	open_recruitment_panel(null)

/datum/topic_state/recruitment_panel/can_use_topic(var/datum/recruitment_panel/P, var/mob/user)
	if (!istype(P) || !user || user != P.viewer || !nano_viewer_present(user) || !map)
		return STATUS_CLOSE
	var/mob/living/human/H = user
	if (H.stat || H.restrained())
		return STATUS_DISABLED
	if (P.station)
		// Station panels need the viewer next to the station, every time.
		if (QDELETED(P.station) || !isturf(P.station.loc) || !H.Adjacent(P.station))
			return STATUS_CLOSE
		return STATUS_INTERACTIVE
	// The remote panel is only for current reviewers of their own faction.
	if (!H.civilization || H.civilization == "none" || !map.can_recruit_for_faction(H, H.civilization))
		return STATUS_CLOSE
	return STATUS_INTERACTIVE

/// Returns the faction this panel shows.
/datum/recruitment_panel/proc/panel_faction()
	if (station)
		return station.faction
	return viewer.civilization

/datum/recruitment_panel/ui_actions(ui_key)
	return list("designate", "unbind", "apply", "withdraw", "confirm", "approve", "reject", "revoke", "set_mode", "set_open", "set_language", "set_skill", "set_nonmatch", "refresh")

/datum/recruitment_panel/ui_interact(mob/user, ui_key = "main", var/datum/nanoui/ui = null, var/force_open = TRUE, var/datum/nanoui/master_ui = null, var/datum/topic_state/state = null)
	if (user != viewer)
		return
	var/list/data = build_data()
	open_tgui(user, ui_key, "recruitment_station.tmpl", station ? "Recruitment Station" : "Recruitment Applications", 520, 640, data, ui, force_open, /datum/topic_state/recruitment_panel)

/// Returns deciseconds as readable text such as minutes or hours.
/proc/recruitment_time_text(deciseconds)
	if (deciseconds <= 0)
		return "now"
	var/minutes = round(deciseconds / 600)
	if (minutes < 60)
		return "[max(1, minutes)] minute\s"
	var/hours = round(minutes / 60)
	if (hours < 48)
		return "[hours] hour\s"
	return "[round(hours / 24)] day\s"

/// Returns the readable status of application A.
/proc/recruitment_status_text(list/A)
	switch (A["status"])
		if (RECRUIT_PENDING)
			return "Waiting for review"
		if (RECRUIT_APPROVED)
			return "Approved: confirm at a station to join"
		if (RECRUIT_REJECTED)
			return "Turned down"
		if (RECRUIT_WITHDRAWN)
			return "Withdrawn"
		if (RECRUIT_EXPIRED)
			return "Expired"
		if (RECRUIT_INVALIDATED)
			return "No longer valid"
		if (RECRUIT_REVOKED)
			return "Offer withdrawn"
		if (RECRUIT_ENROLLED)
			return "Joined"
	return "Unknown"

/// Returns list L with each entry HTML encoded.
/proc/recruitment_encoded_list(list/L)
	var/list/result = list()
	for (var/text in L)
		result += html_encode("[text]")
	return result

/// Builds the data the recruitment panel displays.
/datum/recruitment_panel/proc/build_data()
	map.recruitment_expire()
	var/faction = panel_faction()
	var/now = recruitment_now()
	var/list/data = list("station" = station ? 1 : 0, "faction" = faction ? html_encode(faction) : "", "bound" = 0, "supported" = 0)
	// Unbound station: only a leader can designate it, for their own faction.
	if (station && !faction)
		var/own = viewer.civilization
		data["can_designate"] = (own && own != "none" && map.is_faction_leader(viewer, own) && map.recruitment_supported(own)) ? 1 : 0
		data["designate_faction"] = data["can_designate"] ? html_encode(own) : ""
		return data
	data["bound"] = 1
	data["supported"] = map.recruitment_supported(faction) ? 1 : 0
	var/list/P = map.recruitment_policy(faction)
	data["summary"] = html_encode(recruitment_policy_summary(P))
	data["motto"] = map.faction_motto[faction] ? map.faction_motto[faction] : ""
	data["expiry_days"] = config && isnum(config.recruitment_expiry_days) ? config.recruitment_expiry_days : 7
	var/is_member = viewer.civilization == faction
	var/is_leader = is_member && map.is_faction_leader(viewer, faction)
	var/can_review = is_member && map.can_recruit_for_faction(viewer, faction)
	data["is_leader"] = is_leader ? 1 : 0
	data["can_review"] = can_review ? 1 : 0
	data["can_unbind"] = (station && is_leader) ? 1 : 0

	// Applicant view: only at a station, only for non-members.
	if (station && !is_member)
		var/list/applicant = list("results" = list(), "action" = "", "application" = null)
		var/blocked = map.recruitment_mandatory_block(viewer, faction)
		var/list/A = map.recruitment_active_for(viewer, faction)
		if (A)
			applicant["application"] = list("id" = A["id"], "status" = A["status"], "status_text" = recruitment_status_text(A), "reason" = html_encode(A["reason"]), "expires" = recruitment_time_text(A["expires"] - now))
			applicant["text"] = A["status"] == RECRUIT_APPROVED ? "You have an approved offer from [html_encode(faction)]." : "Your application is waiting for review. You can leave; come back to any [html_encode(faction)] station."
			if (A["status"] == RECRUIT_APPROVED && !A["seen"])
				A["seen"] = 1
		else if (blocked)
			applicant["text"] = html_encode(blocked)
		else if (!P || P["mode"] == RECRUIT_MODE_CLOSED)
			applicant["text"] = "[html_encode(faction)] is not taking applications right now."
		else
			var/list/evaluation = recruitment_evaluate(viewer, P)
			applicant["results"] = recruitment_encoded_list(evaluation["results"])
			if (P["mode"] == RECRUIT_MODE_AUTO && evaluation["match"])
				applicant["action"] = "join"
				applicant["text"] = "You meet the requirements and can join right away."
			else if (!evaluation["match"] && P["nonmatch"] == RECRUIT_NONMATCH_REFUSE && length(evaluation["results"]))
				applicant["text"] = "You do not meet the requirements, and [html_encode(faction)] does not review other applicants."
			else
				applicant["action"] = "apply"
				applicant["text"] = "Your application will be reviewed by the leader or a recruiter. You don't need to wait here."
		if (!A)
			var/list/outcome = map.recruitment_outcome_for(viewer, faction)
			if (outcome)
				// Expired and otherwise closed offers can still hold an old approval reason.
				var/status = outcome["status"]
				var/reason = (status in list(RECRUIT_REJECTED, RECRUIT_REVOKED, RECRUIT_INVALIDATED)) ? html_encode(outcome["reason"]) : ""
				applicant["outcome"] = list("status_text" = recruitment_status_text(outcome), "reason" = reason)
		data["applicant"] = applicant

	if (can_review)
		var/list/queue = list()
		for (var/list/A in map.recruitment_queue(faction, list(RECRUIT_PENDING, RECRUIT_APPROVED)))
			queue += list(list("id" = A["id"], "name" = html_encode(A["name"]), "status" = A["status"], "status_text" = recruitment_status_text(A), "submitted" = recruitment_time_text(now - A["submitted"]), "expires" = recruitment_time_text(A["expires"] - now), "intro" = html_encode(A["intro"]), "results" = recruitment_encoded_list(A["results"]), "match" = A["match"], "exception" = A["exception"], "reviewer" = html_encode(A["reviewer"])))
		data["queue"] = queue
	if (is_leader)
		var/list/policy = list("mode" = P ? P["mode"] : "", "open" = P ? P["open"] : 0, "language" = P ? html_encode(P["language"]) : "", "nonmatch" = P ? P["nonmatch"] : RECRUIT_NONMATCH_REVIEW)
		var/list/skills = list()
		for (var/skill in recruitment_skill_labels)
			var/list/levels = P ? P["skills"] : null
			skills += list(list("key" = skill, "label" = recruitment_skill_labels[skill], "level" = (levels && levels[skill]) ? levels[skill] : 0))
		policy["skills"] = skills
		data["policy"] = policy
		var/list/audit = list()
		var/list/S = map.recruitment_state()
		var/list/entries = S["audit"][faction]
		if (islist(entries))
			for (var/i = entries.len, i >= 1 && audit.len < 10, i--)
				var/list/entry = entries[i]
				if (islist(entry) && entry.len >= 2)
					audit += html_encode("[recruitment_time_text(now - entry[1])] ago: [entry[2]]")
		data["audit"] = audit
	return data

// Every action rechecks who is acting and where, after any prompt too.
/// Returns TRUE when H may still use this panel.
/datum/recruitment_panel/proc/still_valid(mob/living/human/H)
	if (H != viewer || QDELETED(H) || H.stat || H.restrained() || !nano_viewer_present(H))
		return FALSE
	if (station && (QDELETED(station) || !isturf(station.loc) || !H.Adjacent(station)))
		return FALSE
	return TRUE

/datum/recruitment_panel/Topic(href, href_list, state)
	var/mob/living/human/H = usr
	if (!istype(H) || !still_valid(H))
		return FALSE
	var/faction = panel_faction()
	var/message = null
	if (href_list["designate"])
		if (!station || station.faction)
			return FALSE
		var/own = H.civilization
		if (!own || own == "none" || !map.is_faction_leader(H, own) || !map.recruitment_supported(own))
			message = "Only a faction's leader can designate a station for it."
		else if (recruitment_station_limit_problem(own))
			message = recruitment_station_limit_problem(own)
		else if (province_station_problem(station, own))
			message = "This station cannot recruit for [own] here: [province_station_problem(station, own)]. See Faction > Province Holdings."
		else
			station.faction = own
			map.recruitment_ensure_policy(own)
			map.recruitment_audit(own, "[H.real_name] designated a recruitment station.", H.persistence_owner_ckey || "")
			station.update_icon()
			message = "This station now recruits for [own]. New stations start with every application reviewed."
	else if (href_list["unbind"])
		if (!station || !faction || H.civilization != faction || !map.is_faction_leader(H, faction))
			return FALSE
		station.faction = null
		station.update_icon()
		map.recruitment_audit(faction, "[H.real_name] released a recruitment station.", H.persistence_owner_ckey || "")
		message = "The station no longer recruits for [faction]. Applications are kept."
	else if (href_list["apply"])
		if (!station || !station.valid_for_recruitment() || H.civilization == faction)
			return FALSE
		var/list/P = map.recruitment_policy(faction)
		var/intro = ""
		var/list/evaluation = P ? recruitment_evaluate(H, P) : null
		var/needs_review = P && !(P["mode"] == RECRUIT_MODE_AUTO && evaluation["match"])
		var/confirm = WWinput(H, needs_review ? "Apply to join [faction]? A leader or recruiter will review it." : "Join [faction] now? You will become an ordinary member.", "Recruitment", "Cancel", list(needs_review ? "Apply" : "Join", "Cancel"))
		if (confirm != "Apply" && confirm != "Join")
			return TRUE
		if (needs_review)
			var/written = player_input(H, "Optional: a short introduction for [faction] (up to [RECRUITMENT_INTRO_MAX] characters).", "Recruitment", null, "text", null, TRUE)
			intro = istext(written) ? written : ""
		if (!still_valid(H) || !station.valid_for_recruitment() || station.faction != faction)
			return TRUE
		var/list/result = map.recruitment_submit(H, faction, intro)
		message = result["text"]
	else if (href_list["withdraw"])
		if (!station)
			return FALSE
		message = map.recruitment_withdraw(H, href_list["withdraw"]) || "You withdrew your application."
	else if (href_list["confirm"])
		if (!station || !station.valid_for_recruitment())
			return FALSE
		var/list/A = map.recruitment_app(href_list["confirm"])
		if (!A || A["faction"] != faction)
			return FALSE
		if (WWinput(H, "Join [faction] now? You will become an ordinary member.", "Recruitment", "Cancel", list("Join", "Cancel")) != "Join")
			return TRUE
		if (!still_valid(H) || !station.valid_for_recruitment() || station.faction != faction)
			return TRUE
		message = map.recruitment_confirm(H, href_list["confirm"]) || "You are now part of [faction]."
	else if (href_list["approve"] || href_list["reject"] || href_list["revoke"])
		var/decision = href_list["approve"] ? "approve" : href_list["reject"] ? "reject" : "revoke"
		var/id = href_list[decision]
		var/list/A = map.recruitment_app(id)
		if (!A || A["faction"] != faction || !map.can_recruit_for_faction(H, faction))
			return FALSE
		var/written = player_input(H, "Optional: a short reason the applicant will see (up to [RECRUITMENT_REASON_MAX] characters).", "Recruitment", null, "text", null, TRUE)
		if (!still_valid(H))
			return TRUE
		message = map.recruitment_decide(H, id, decision, istext(written) ? written : "") || "Done."
	else if (href_list["set_mode"] || href_list["set_open"] || href_list["set_nonmatch"])
		var/list/changes = list()
		if (href_list["set_mode"])
			changes["mode"] = href_list["set_mode"]
		if (href_list["set_open"])
			changes["open"] = text2num(href_list["set_open"]) ? 1 : 0
		if (href_list["set_nonmatch"])
			changes["nonmatch"] = href_list["set_nonmatch"]
		message = map.recruitment_set_policy(H, faction, changes) || "Recruitment rules updated."
	else if (href_list["set_language"])
		var/list/choices = list("No language rule")
		for (var/name in all_languages)
			choices += name
		var/choice = WWinput(H, "Which language must applicants know?", "Recruitment", "No language rule", choices)
		if (!choice || !still_valid(H))
			return TRUE
		message = map.recruitment_set_policy(H, faction, list("language" = choice == "No language rule" ? "" : choice)) || "Recruitment rules updated."
	else if (href_list["set_skill"])
		var/skill = href_list["set_skill"]
		if (!(skill in recruitment_skill_labels))
			return FALSE
		var/list/levels = list()
		for (var/i = 0, i <= RECRUITMENT_SKILL_LEVEL_MAX, i++)
			levels += "[i]"
		var/choice = WWinput(H, "Minimum [recruitment_skill_labels[skill]] level (0-[RECRUITMENT_SKILL_LEVEL_MAX], as shown by Skill Progress). 0 removes the rule.", "Recruitment", "0", levels)
		if (!choice || !still_valid(H))
			return TRUE
		message = map.recruitment_set_policy(H, faction, list("skill" = list(skill, text2num(choice)))) || "Recruitment rules updated."
	else if (!href_list["refresh"])
		return FALSE
	if (message)
		to_chat(H, html_encode(message))
	return TRUE
