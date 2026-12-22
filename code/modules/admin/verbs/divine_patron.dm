// Staff playing a god: speak as the god, initiate followers, teach and take
// back invocations, and answer pending prayers (code/modules/divine/covenant.dm).
// Hidden mechanic: keep it out of changelog lines and the wiki.
/client/proc/cmd_admin_divine_patron()
	set category = "Admin"
	set name = "Divine Patron"
	set desc = "Speak as a god: initiate followers, teach invocations and answer their prayers."
	if (!divine_rights())
		return
	var/claim = divine_claim_of(src)
	var/list/actions = list()
	if (claim)
		actions += list("Initiate a follower", "Teach an invocation", "Take back an invocation", "Release a follower", "Renounce a follower", "Permissions", "Permission policy", "Recent uses", "List followers", "List apostates", "Set customs", "Faiths", "Taboo stances", "Set rites", "List enchantments", "Strip enchantment", "Pending prayers", "Speak to the faithful", "Grant favour", "Send disfavour", "Lift a favour", "Divine reserve", "Rites", "Domain acts", "Trials", "Promote or demote", "Champion", "Saints", "Holy war", "Stop speaking as a god")
	else
		actions += "Speak as a god"
	var/staff = divine_staff_client(src) // divine_god_role.dm: God-role players get only their own god's tools
	if (staff)
		actions += "Set my divine name"
	actions += "Pantheon" // pantheon.dm, admin/verbs/pantheon.dm
	actions += "Pantheon channel" // divine_voice.dm
	if (staff)
		actions += "Tend repositories"
		actions += "List the stained"
		actions += "Heteromorph forms"
		actions += "Offerings of the self" // faith_offering.dm: list and kill switch
	var/label = divine_identity_label(divine_identity_of(ckey))
	var/action = input(usr, claim ? "You speak as [divine_label_for(claim)]." : "You are not speaking as any god.[label ? " Players see you as [label]." : (staff ? " Set your divine name first." : " Staff have not given you a god yet.")]", "Divine Patron") as null|anything in actions
	if (!action || !divine_rights())
		return
	claim = divine_claim_of(src)
	var/claim_label = divine_label_for(claim)
	if (claim)
		pantheon_touch(claim, ckey) // pantheon.dm: acting as the god keeps it awake
	switch (action)
		if ("Set my divine name")
			divine_edit_identity()
		if ("Pantheon")
			pantheon_menu() // admin/verbs/pantheon.dm
		if ("Pantheon channel")
			divine_pantheon_say() // divine_voice.dm
		if ("Speak to the faithful")
			divine_speak_faithful(claim) // divine_voice.dm
		if ("Grant favour")
			divine_favour_menu(claim, 1) // divine_favour.dm
		if ("Send disfavour")
			divine_favour_menu(claim, -1)
		if ("Lift a favour")
			divine_favour_lift_menu(claim)
		if ("Divine reserve")
			divine_reserve_page(claim)
		if ("Rites")
			divine_rites_menu(claim) // divine_rites.dm
		if ("Domain acts")
			divine_domains_menu(claim) // divine_domains.dm
		if ("Trials")
			divine_trials_menu(claim) // divine_trials.dm
		if ("Promote or demote")
			divine_promote_menu(claim)
		if ("Champion")
			divine_champion_menu(claim)
		if ("Saints")
			divine_saints_menu(claim) // divine_saints.dm
		if ("Holy war")
			divine_holy_war_menu(claim) // divine_holy_war.dm
		if ("List the stained")
			taboo_list_stained() // taboo_admin.dm
		if ("Taboo stances")
			if (claim)
				taboo_edit_stances(claim) // taboo_admin.dm
		if ("Tend repositories")
			divine_tend_repositories() // repository_nations.dm
		if ("Heteromorph forms")
			divine_heteromorph_menu() // heteromorph.dm
		if ("Offerings of the self")
			offering_admin_menu() // faith_offering.dm
		if ("Speak as a god")
			var/list/entry = divine_identity_of(ckey)
			if (!entry && !divine_staff_client(src))
				to_chat(usr, SPAN_WARNING("Staff have not given you a god yet."))
				return
			if (!entry)
				entry = divine_edit_identity()
			var/deity = entry ? entry["name"] : null
			var/key = divine_book_key(deity)
			if (!key || divine_claim_of(src))
				return
			if (pantheon_god_fallen(key)) // pantheon.dm
				to_chat(usr, SPAN_WARNING("[deity] has fallen. Restore it in Divine Patron > Pantheon first."))
				return
			pantheon_touch(key, ckey)
			if (!islist(divine_patron_claims[key]))
				divine_patron_claims[key] = list()
			divine_patron_claims[key] |= ckey
			to_chat(usr, SPAN_NOTICE("You now speak as [divine_identity_label(entry)]. Prayers from its followers come to you."))
			log_admin("[key_name(usr)] speaks as the god [deity].")
		if ("Stop speaking as a god")
			if (claim && islist(divine_patron_claims[claim]))
				divine_patron_claims[claim] -= ckey
				if (!length(divine_patron_claims[claim]))
					divine_patron_claims -= claim
			to_chat(usr, SPAN_NOTICE("You no longer speak as [claim_label]."))
			log_admin("[key_name(usr)] stopped speaking as the god [claim].")
		if ("Initiate a follower")
			var/mob/living/human/H = divine_pick_human("Initiate whom as a follower of [claim_label]?")
			if (!H || divine_claim_of(src) != claim || !magic_access_admit(H))
				return
			if (!H.arcane_apostate_may_join(claim)) // arcane_apostate.dm
				to_chat(usr, SPAN_WARNING("[H.real_name] renounced another god too recently. Only that god can take them in yet."))
				return
			if (H.divine_patron && divine_book_key(H.divine_patron) != claim)
				if (alert(usr, "[H.real_name] already follows [H.divine_patron]. Make them follow [claim_label] instead? They keep what they were taught.", "Divine Patron", "Yes", "No") != "Yes")
					return
			var/words = sanitize(input(usr, "What does [H.real_name] hear or see when you call them? Leave empty for nothing.", "Divine Patron") as message|null)
			if (QDELETED(H) || divine_claim_of(src) != claim)
				return
			var/list/own = divine_identity_of(ckey)
			H.divine_patron = (own && divine_book_key(own["name"]) == claim) ? own["name"] : claim
			if (!islist(H.divine_known))
				H.divine_known = list()
			H.arcane_apostate_return(claim) // arcane_apostate.dm
			H.divine_joined(claim) // divine_permissions.dm
			H.divine_refresh_verbs()
			if (words)
				to_chat(H, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>[words]</i></span>"))
			to_chat(usr, SPAN_NOTICE("[H.real_name] now follows [claim_label]. Teach them an invocation next."))
			log_admin("[key_name(usr)] initiated [key_name(H)] as a follower of [claim].")
		if ("Teach an invocation", "Take back an invocation")
			var/teaching = action == "Teach an invocation"
			var/mob/living/human/H = divine_pick_human("[teaching ? "Teach" : "Take back from"] which follower?", claim)
			if (!H || (teaching && !magic_access_admit(H)))
				return
			var/list/options = list()
			for (var/spell in divine_invocation_names)
				if (magic_repo_rite_spell(spell)) // repository_tiers.dm: they come with the grant
					continue
				if (teaching != (spell in H.divine_known))
					options[divine_invocation_names[spell]] = spell
			if (!options.len)
				to_chat(usr, SPAN_WARNING(teaching ? "[H.real_name] already knows every invocation." : "[H.real_name] knows no invocations."))
				return
			var/picked = input(usr, "Which invocation?", "Divine Patron") as null|anything in options
			var/spell = options[picked]
			if (!spell || QDELETED(H) || divine_book_key(H.divine_patron) != claim || divine_claim_of(src) != claim)
				return
			if (!islist(H.divine_known))
				H.divine_known = list()
			var/mode = "free"
			if (teaching && spell != "omen")
				var/default_mode = H.divine_default_mode(spell, claim) // divine_permissions.dm
				var/mode_pick = input(usr, "May [H.real_name] use [picked] freely, or must they ask you each time?", "Divine Patron", default_mode == "ask" ? "Needs my approval" : "Free to use") as null|anything in list("Free to use", "Needs my approval")
				if (!mode_pick || QDELETED(H) || divine_book_key(H.divine_patron) != claim || divine_claim_of(src) != claim)
					return
				mode = mode_pick == "Needs my approval" ? "ask" : "free"
			if (teaching)
				H.divine_known |= spell
				H.divine_set_mode(spell, mode)
				to_chat(H, CHAT_TYPED(CHAT_PRAYER, SPAN_NOTICE("You understand a new prayer: [picked]. Use Beseech, with your stick in hand and something in your pouch.[spell == "repository" ? " Hold something small of your own in your other hand when you ask." : ""][spell == "imbue" ? " Hold the thing in your other hand and keep what it needs in your pouch." : ""][spell == "bless" ? " Stand at an altar with the thing in your other hand and your sacrifice laid on the altar." : ""]")))
				if (spell == "repository")
					H.magic_grant_received() // repository.dm
			else
				H.divine_known -= spell
				H.divine_set_mode(spell, "free")
				if (H.divine_covenant)
					H.divine_break_covenant()
				if (spell == "repository")
					H.magic_repo_withdraw_all() // repository.dm
					H.divine_refresh_verbs()
				to_chat(H, CHAT_TYPED(CHAT_PRAYER, SPAN_NOTICE("The prayer of [picked] slips from your mind.")))
			to_chat(usr, SPAN_NOTICE("[teaching ? "Taught" : "Took back"] [picked] [teaching ? "to" : "from"] [H.real_name]."))
			log_admin("[key_name(usr)] as [claim] [teaching ? "taught" : "took back"] [spell] [teaching ? "to" : "from"] [key_name(H)][teaching ? " ([mode])" : ""].")
		if ("Release a follower")
			var/mob/living/human/H = divine_pick_human("Release which follower of [claim_label]?", claim)
			if (!H || divine_claim_of(src) != claim)
				return
			if (H.divine_covenant)
				H.divine_break_covenant()
			// They keep what they were taught; it lies dormant until a god takes them in.
			H.divine_patron = null
			H.divine_refresh_verbs()
			to_chat(usr, SPAN_NOTICE("[H.real_name] no longer follows [claim_label]. They keep what they were taught, unused until a god takes them in."))
			log_admin("[key_name(usr)] released [key_name(H)] from following [claim].")
		if ("Renounce a follower")
			taboo_renounce_follower(claim) // taboo_admin.dm
		if ("Permissions")
			divine_follower_permissions(claim) // divine_permissions.dm
		if ("Permission policy")
			divine_edit_policy(claim) // divine_permissions.dm
		if ("Recent uses")
			divine_recent_uses_page(claim) // divine_permissions.dm
		if ("List followers")
			var/list/lines = list()
			for (var/mob/living/human/H in human_mob_list)
				if (!QDELETED(H) && divine_book_key(H.divine_patron) == claim)
					var/list/known = list()
					for (var/spell in H.divine_known)
						known += "[divine_invocation_names[spell]][H.divine_ability_mode(spell) == "ask" ? " (asks)" : ""]"
					lines += "[divine_who(H)][H.stat == DEAD ? ", dead" : ""][H.magic_allowed() ? "" : ", SUSPENDED (Discord not verified)"]: [known.len ? english_list(known) : "nothing taught"][H.divine_slot_spent ? ", spent until rested" : ""][divine_karma_badge(karma_mob_ckey(H))]"
			to_chat(usr, "<b>Followers of [claim_label] in this world:</b><br>[lines.len ? jointext(lines, "<br>") : "none"]")
		if ("Set customs")
			arcane_edit_customs(claim) // arcane_devotion.dm
		if ("Faiths")
			faith_god_menu(claim) // faith_gods.dm
		if ("Set rites")
			arcane_edit_rites(claim) // arcane_rites.dm
		if ("List apostates")
			arcane_list_apostates(claim) // arcane_apostate.dm
		if ("List enchantments", "Strip enchantment") // arcane_enchant.dm
			var/mob/living/human/H = divine_pick_human("Whose enchantments?", claim)
			if (!H || !H.ckey)
				return
			var/list/found = list()
			for (var/obj/item/I in arcane_enchantments_of(H.ckey))
				found["[I.name] ([I.type]): [arcane_enchant_names[I.arcane_enchant]], [I.arcane_charges] left, at [arcane_enchant_place(I)]"] = I
			for (var/obj/O in arcane_wards_of(H.ckey)) // arcane_ward.dm
				var/list/owners = list()
				for (var/key in O.arcane_ward_owners)
					owners += "[O.arcane_ward_owners[key]][divine_staff_client(src) ? " ([key])" : ""]"
				found["[O.name] ([O.type]): Warding for [english_list(owners)], [O.arcane_ward_charges] left, at [arcane_enchant_place(O)]"] = O
			if (!found.len)
				to_chat(usr, SPAN_NOTICE("[H.real_name] has no enchantments in this world."))
				return
			if (action == "List enchantments")
				var/list/lines = list()
				for (var/line in found)
					lines += line
				to_chat(usr, "<b>Enchantments made by [divine_who(H)]:</b><br>[jointext(lines, "<br>")]")
				return
			var/picked = input(usr, "Strip which enchantment?", "Divine Patron") as null|anything in found
			var/obj/item/I = found[picked]
			if (I && !istype(I) && !QDELETED(I) && I.arcane_ward_live() && divine_claim_of(src) == claim)
				log_admin("[key_name(usr)] as [claim] stripped the ward made by [I.arcane_ward_by] from [I] ([I.type]).")
				I.arcane_ward_end()
				to_chat(usr, SPAN_NOTICE("Stripped the ward from [I]."))
				return
			if (!istype(I) || QDELETED(I) || !I.arcane_enchant_live() || divine_claim_of(src) != claim)
				return
			log_admin("[key_name(usr)] as [claim] stripped [I.arcane_enchant] made by [I.arcane_enchanter] from [I] ([I.type]).")
			I.arcane_enchant_end()
			to_chat(usr, SPAN_NOTICE("Stripped the enchantment from [I]."))
		if ("Pending prayers")
			var/found = FALSE
			for (var/datum/divine_use_request/R in divine_pending_requests)
				if (R.covenant && R.covenant.deity_id == claim && (ckey in R.covenant.operator_ckeys))
					found = TRUE
					if (R.state == "requested")
						divine_alert_operators(R)
					else
						to_chat(usr, SPAN_NOTICE("[R.covenant.caster.real_name]: [divine_invocation_names[R.spell_id]], already granted and under way."))
			if (!found)
				to_chat(usr, SPAN_NOTICE("No prayers are waiting for [claim_label]."))

// Give, take back or list heteromorph forms (code/modules/divine/heteromorph.dm).
// Only a god's own character or a staff-run event character may carry one.
/client/proc/divine_heteromorph_menu()
	if (!check_rights(R_ADMIN))
		return
	var/action = input(usr, "Heteromorph forms are played only by staff. Other staff see every grant and use.", "Divine Patron") as null|anything in list("Give a form", "Take back a form", "Bring back to human form", "List forms")
	if (!action || !check_rights(R_ADMIN))
		return
	switch (action)
		if ("Bring back to human form")
			var/list/forms = list()
			for (var/mob/living/simple_animal/heteromorph_form/F in heteromorph_forms_live)
				if (!QDELETED(F) && F.heteromorph_body)
					forms["[F.heteromorph_body.real_name] ([F.ckey ? F.ckey : "no player"]) at [F.x],[F.y],[F.z]"] = F
			if (!forms.len)
				to_chat(usr, SPAN_NOTICE("No one is in a true form right now."))
				return
			var/pick = input(usr, "Bring whom back to human form? They are not hurt.", "Divine Patron") as null|anything in sortList(forms)
			var/mob/living/simple_animal/heteromorph_form/F = pick ? forms[pick] : null
			if (!F || QDELETED(F) || !check_rights(R_ADMIN))
				return
			heteromorph_log("[key_name(usr)] brought [key_name(F)] back to human form.")
			F.heteromorph_return(FALSE, "You are drawn back into your human shape.")
		if ("List forms")
			var/list/lines = heteromorph_staff_lines()
			to_chat(usr, lines.len ? SPAN_NOTICE(jointext(lines, "<br>")) : SPAN_NOTICE("No one carries a heteromorph form here."))
		if ("Give a form")
			var/list/kinds = list()
			for (var/id in heteromorph_kinds())
				var/datum/heteromorph/K = heteromorph_kinds[id]
				kinds[K.name] = K
			var/kind_name = input(usr, "Which form?", "Divine Patron") as null|anything in kinds
			var/datum/heteromorph/K = kind_name ? kinds[kind_name] : null
			if (!K)
				return
			var/mob/living/human/H = divine_pick_human("Give the [K.name] form to whom? Only staff-run characters can carry it.")
			if (!H || !check_rights(R_ADMIN))
				return
			var/colour = K.default_colour()
			if (length(K.colours) > 1)
				var/list/by_label = list()
				for (var/c in K.colours)
					by_label[K.colours[c]] = c
				var/label = input(usr, "Which colour?", "Divine Patron") as null|anything in by_label
				if (!label)
					return
				colour = by_label[label]
			var/problem = H.heteromorph_grant(K, colour, ckey)
			if (problem)
				to_chat(usr, SPAN_WARNING(problem))
				return
			to_chat(usr, SPAN_NOTICE("[H.real_name] is now a [K.name]."))
			if (H != usr)
				to_chat(H, SPAN_NOTICE("<i>You remember what you truly are.</i>"))
		if ("Take back a form")
			var/list/choices = list()
			for (var/mob/living/human/H in human_mob_list)
				if (!QDELETED(H) && H.heteromorph_id)
					choices["[H.real_name] ([H.ckey ? H.ckey : "no player"])"] = H
			if (!choices.len)
				to_chat(usr, SPAN_NOTICE("No one carries a heteromorph form here."))
				return
			var/pick = input(usr, "Take the form back from whom?", "Divine Patron") as null|anything in sortList(choices)
			var/mob/living/human/H = pick ? choices[pick] : null
			if (!H || QDELETED(H) || !check_rights(R_ADMIN))
				return
			if (H.heteromorph_revoke(ckey))
				to_chat(usr, SPAN_NOTICE("[H.real_name] is only human now."))

/client/proc/divine_pick_human(question, follower_of = null)
	var/list/choices = list()
	for (var/mob/living/human/H in human_mob_list)
		if (QDELETED(H) || H.stat == DEAD || !get_turf(H))
			continue
		if (follower_of && divine_book_key(H.divine_patron) != follower_of)
			continue
		if (!follower_of && !H.client)
			continue
		var/label = "[divine_who(H)][H.magic_allowed() ? "" : " - Discord not verified"]"
		var/n = 1
		while (choices[n > 1 ? "[label] ([n])" : label])
			n++
		choices[n > 1 ? "[label] ([n])" : label] = H
	if (!choices.len)
		to_chat(usr, SPAN_WARNING(follower_of ? "No living followers are in this world." : "No one is playing a character here."))
		return null
	var/pick = input(usr, question, "Divine Patron") as null|anything in sortList(choices)
	return pick ? choices[pick] : null

// A god answers one of its own followers in words. Anyone else only gets a
// subtle message (SM): an answer needs a character who follows this god.
/client/proc/divine_answer_prayer(mob/M)
	if (!divine_rights())
		return
	var/list/entry = divine_identity_of(ckey)
	if (!entry)
		to_chat(src, SPAN_WARNING("Set your divine name first (Divine Patron > Set my divine name)."))
		return
	var/mob/living/human/H = M
	var/label = divine_identity_label(entry)
	if (!istype(H) || QDELETED(H) || divine_book_key(H.divine_patron) != divine_book_key(entry["name"]))
		to_chat(src, SPAN_WARNING("[M ? M.real_name : "They"] do not follow [label]. Use SM for a subtle message instead."))
		return
	if (karma_mob_ckey(H) && divine_staff_client(src))
		to_chat(src, SPAN_NOTICE("[H.real_name]'s hidden karma:[karma_staff_badge(karma_mob_ckey(H))]"))
	var/words = sanitize(input(src, "What does [label] say to [H.real_name]? Only they hear it.", "Answer a prayer") as message|null)
	if (!words || QDELETED(H) || !divine_rights() || divine_book_key(H.divine_patron) != divine_book_key(entry["name"]))
		return
	to_chat(H, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><b>[label]</b> answers: <i>[words]</i></span>"))
	var/note = "<span class='notice'><b><font color=purple>ANSWER from [label]</font> ([key]) to [key_name(H, TRUE)]:</b> [words]</span>"
	var/list/hearers = prayer_hearers()
	for (var/client/C in hearers)
		to_chat(C, CHAT_TYPED(CHAT_PRAYER, note))
	if (!(src in hearers))
		to_chat(src, CHAT_TYPED(CHAT_PRAYER, divine_staff_client(src) ? note : "<span class='notice'><b><font color=purple>ANSWER from [label]</font> to [H.real_name]:</b> [words]</span>"))
	log_admin("[key_name(src)] as [entry["name"]] answered [key_name(H)]: [words]")

// A god invites someone who prays without following any god (the Invite link
// on their prayer). The player chooses to follow or decline; nothing changes
// until they accept.
/client/proc/divine_invite_follower(mob/M)
	if (!divine_rights())
		return
	var/list/entry = divine_identity_of(ckey)
	if (!entry)
		to_chat(src, SPAN_WARNING("Set your divine name first (Divine Patron > Set my divine name)."))
		return
	var/deity = entry["name"]
	var/claim = divine_book_key(deity)
	var/label = divine_identity_label(entry)
	var/mob/living/human/H = M
	if (!claim || !istype(H) || QDELETED(H) || H.stat == DEAD)
		to_chat(src, SPAN_WARNING("[M ? M.real_name : "They"] can't be invited now."))
		return
	if (H.divine_patron)
		to_chat(src, SPAN_WARNING("[H.real_name] already follows [H.divine_patron]."))
		return
	if (H.divine_invite_from)
		to_chat(src, SPAN_WARNING("[H.real_name] is already weighing an invitation from [H.divine_invite_from]."))
		return
	if (!H.arcane_apostate_may_join(claim)) // arcane_apostate.dm
		to_chat(src, SPAN_WARNING("[H.real_name] renounced another god too recently. Only that god can take them in yet."))
		return
	if (!magic_access_admit(H))
		return
	var/raw = input(src, "What does [H.real_name] hear or see as [label] calls them? Leave empty to invite without words; Cancel to stop.", "Invite a follower") as message|null
	if (isnull(raw))
		return
	var/words = sanitize(raw)
	if (QDELETED(H) || H.divine_patron || H.divine_invite_from || !divine_rights())
		return
	to_chat(src, SPAN_NOTICE("You invite [H.real_name] to follow [label]. They are asked to accept or decline."))
	log_admin("[key_name(src)] as [deity] invited [key_name(H)] to follow them.")
	H.divine_invite_from = label
	spawn(0)
		H.divine_answer_invitation(deity, label, words, key)

// The invited player's answer. Their acceptance makes them a follower exactly
// as Divine Patron > Initiate would; a decline is passed back to the god.
/mob/living/human/proc/divine_answer_invitation(deity, label, words, god_key)
	var/claim = divine_book_key(deity)
	if (words)
		to_chat(src, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><b>[label]</b> calls to you: <i>[words]</i></span>"))
	var/answer = player_alert(src, "[label] invites you to become a follower. Will you follow [label]?", "A god calls to you", list("Follow", "Decline"))
	divine_invite_from = null
	if (QDELETED(src))
		return
	var/outcome
	if (answer != "Follow")
		outcome = "declined"
		to_chat(src, CHAT_TYPED(CHAT_PRAYER, SPAN_NOTICE("You turn away from [label]'s call.")))
	else if (divine_patron || stat == DEAD || !magic_allowed() || !arcane_apostate_may_join(claim))
		outcome = "could not accept"
		to_chat(src, CHAT_TYPED(CHAT_PRAYER, SPAN_WARNING("The call of [label] fades before you can answer.")))
	else
		outcome = "accepted"
		divine_patron = deity
		if (!islist(divine_known))
			divine_known = list()
		arcane_apostate_return(claim) // arcane_apostate.dm
		divine_joined(claim) // divine_permissions.dm
		divine_refresh_verbs()
		to_chat(src, CHAT_TYPED(CHAT_PRAYER, SPAN_NOTICE("You now follow [label].")))
	var/list/told = list() + divine_staff_for(deity)
	var/client/inviter = directory[god_key]
	if (inviter)
		told |= inviter
	for (var/client/C in told)
		to_chat(C, CHAT_TYPED(CHAT_PRAYER, SPAN_NOTICE("[divine_staff_client(C) ? key_name(src, TRUE) : real_name] [outcome] the invitation to follow [label].[outcome == "accepted" ? " Teach them an invocation next." : ""]")))
	log_admin("[key_name(src)] [outcome] the invitation to follow [deity].")

// Before staff initiate, invite or teach someone: magic needs a Discord-verified
// account (magic_access.dm). Staff can't grant it; the player verifies with the
// Verify Discord verb.
/client/proc/magic_access_admit(mob/living/human/H)
	if (!H || QDELETED(H))
		return FALSE
	if (H.magic_allowed())
		return TRUE
	var/key = H.magic_key()
	to_chat(usr, SPAN_WARNING("[H.real_name][divine_staff_client(src) ? " ([length(key) ? key : "no player"])" : ""] has not verified a Discord account, so they can't follow a god or learn magic yet. They can verify with the Verify Discord verb."))
	return FALSE
