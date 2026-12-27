// Divine Patron pages for grant permissions (code/modules/divine/divine_permissions.dm).
// Hidden mechanic: keep it out of changelog lines and the wiki.

/client/proc/divine_recent_uses_page(claim)
	var/list/lines = list()
	for (var/list/row in (islist(divine_recent_uses) ? divine_recent_uses[claim] : null))
		lines += row[divine_staff_client(src) ? "staff" : "god"] // divine_god_role.dm: no keys for God-role players
	to_chat(src, "<b>Recent free uses by followers of [divine_label_for(claim)] in this world:</b><br>[length(lines) ? jointext(lines, "<br>") : "none"]")

/client/proc/divine_follower_permissions(claim)
	var/mob/living/human/H = divine_pick_human("Change permissions for which follower of [divine_label_for(claim)]?", claim)
	if (!H || QDELETED(H) || divine_claim_of(src) != claim)
		return
	H.divine_policy_catch_up()
	while (TRUE)
		var/list/options = list()
		for (var/spell in H.divine_known)
			if (divine_invocation_names_get()[spell] && spell != "omen")
				options["[divine_invocation_names_get()[spell]]: [H.divine_ability_mode(spell) == "ask" ? "needs your approval" : "free to use"]"] = spell
		if (!options.len)
			to_chat(src, SPAN_WARNING("[H.real_name] knows nothing that can be made free. Omen always needs your words."))
			return
		var/picked = input(src, "[H.real_name]: pick an invocation to switch between free and needing approval. Teach and Take back grant and revoke.", "Permissions") as null|anything in options
		var/spell = options[picked]
		if (!spell || QDELETED(H) || divine_book_key(H.divine_patron) != claim || divine_claim_of(src) != claim)
			return
		var/mode = H.divine_ability_mode(spell) == "ask" ? "free" : "ask"
		H.divine_set_mode(spell, mode)
		to_chat(src, SPAN_NOTICE("[divine_invocation_names_get()[spell]] is now [mode == "ask" ? "asked of you each time" : "free"] for [H.real_name]."))
		log_admin("[key_name(src)] as [claim] set [spell] to [mode] for [key_name(H)].")

/client/proc/divine_edit_policy(claim)
	var/list/row = divine_policy_of(claim)
	var/list/old_modes = row ? row["modes"] : null
	var/list/modes = islist(old_modes) ? old_modes.Copy() : list()
	while (TRUE)
		var/list/options = list()
		for (var/spell in divine_invocation_names_get())
			if (magic_repo_rite_spell(spell) || spell == "omen")
				continue
			options["[divine_invocation_names_get()[spell]]: [modes[spell] == "ask" ? "needs approval" : "free"]"] = spell
		options["Save this policy"] = "save"
		var/picked = input(src, "Your policy: how each invocation starts when you teach it. Pick one to switch it, then save.", "Permission policy") as null|anything in options
		var/spell = options[picked]
		if (!spell || divine_claim_of(src) != claim)
			return
		if (spell == "save")
			break
		if (modes[spell] == "ask")
			modes -= spell
		else
			modes[spell] = "ask"
	var/list/scopes = list(
		"New grants only" = "grants",
		"New followers only" = "followers",
		"Every follower, including existing ones" = "existing",
	)
	var/scope_pick = input(src, "Who does this policy cover?", "Permission policy") as null|anything in scopes
	var/who = scopes[scope_pick]
	if (!who || divine_claim_of(src) != claim)
		return
	var/list/L = divine_permissions_load(TRUE)
	if (!islist(L[claim]))
		L[claim] = list()
	var/list/old = L[claim]["all"]
	L[claim]["all"] = list("modes" = modes, "who" = who, "since" = world.realtime, "version" = (islist(old) ? old["version"] : 0) + 1)
	divine_permissions_save()
	if (who == "existing")
		for (var/mob/living/human/H in human_mob_list)
			if (!QDELETED(H) && divine_book_key(H.divine_patron) == claim)
				H.divine_policy_catch_up()
	to_chat(src, SPAN_NOTICE("Policy saved for [divine_label_for(claim)] ([scope_pick])."))
	log_admin("[key_name(src)] as [claim] set the permission policy ([who]): [modes.len ? jointext(modes, ", ") : "everything free"].")
