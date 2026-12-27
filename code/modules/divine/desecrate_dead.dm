// ============================================================
// Desecrating the dead (clergy rebuild, PR 13). The taboo half is a hidden
// mechanic: keep "desecrated the dead" out of changelog lines, the wiki and the
// public Crafting Atlas.
// ------------------------------------------------------------
// Anyone may desecrate a corpse: 60 seconds of visible work, broken by moving
// or by being hit. The body can then never be revived (body_unrevivable(),
// death_burial.dm) except by staff, and never buried, so its death legacy
// gets no burial improvement. The dead player is told, but not by whom, and
// so is the god of their faith. It is always taboo: the "desecrate_dead" act
// of the grave path (taboo_core.dm), which counts only on a real player's
// corpse under the taboo rules. Butchering, burning and explosions are not
// desecration. It removes no one from the game: the player comes back as a
// new character.
// ============================================================

#define DESECRATE_STEPS 6     // 6 x 10 seconds

/mob/living/human/verb/desecrate_body()
	set name = "Desecrate the Body"
	set category = null
	set src in oview(1)
	var/mob/living/human/P = usr
	if (!istype(P) || P == src || P.stat != CONSCIOUS || P.incapacitated() || stat != DEAD || !isturf(loc) || body_desecrated)
		return
	P.desecrate_the_dead(src)

/mob/living/human/proc/desecrate_the_dead(mob/living/human/D)
	if (!istype(D) || D.stat != DEAD || D.body_desecrated || !isturf(D.loc) || !within_reach(src, D))
		return FALSE
	if (WWinput(src, "Desecrate [D.real_name]'s body? It can never be revived or buried afterwards.", "Desecrate the body", "No", list("Yes", "No")) != "Yes")
		return FALSE
	visible_message(SPAN_DANGER("[src] begins to desecrate [D]'s body!"), SPAN_DANGER("You begin to desecrate [D]'s body."))
	var/started = world.time
	for (var/i in 1 to DESECRATE_STEPS)
		if (!do_after(src, 100, D) || D.stat != DEAD || D.body_desecrated || !isturf(D.loc) || (round_fact_hit_time >= started))
			to_chat(src, SPAN_WARNING("You stop."))
			return FALSE
	D.desecrated_by(src)
	return TRUE

/mob/living/human/proc/desecrated_by(mob/living/human/P)
	body_desecrated = TRUE
	var/account = burial_account || revival_ckey || lastKnownCkey
	var/list/record = burial_account ? death_legacies[burial_account] : null
	if (islist(record) && islist(record["rites"]))
		record["rites"]["desecrated"] = 1 // no burial improvement
	death_legacy_upgrade(src, 4, "desecrated")
	P.visible_message(SPAN_DANGER("[P] desecrates [src]'s body."), SPAN_DANGER("You desecrate [src]'s body."))
	burial_tell(account, "Your last character's body has been desecrated. It can never be revived or buried.")
	if (revival_ckey && revival_ckey != account)
		for (var/client/C in clients)
			if (C.ckey == revival_ckey)
				to_chat(C, SPAN_NOTICE("Your last character's body has been desecrated. It can never be revived or buried."))
	var/god = istext(religion) && religion != "none" ? faith_god_of(religion) : null
	if (god)
		faith_god_tell(god, "The body of [real_name] of [religion] has been desecrated.") // faith_gods.dm
	taboo_record_act(P, "desecrate_dead", src, "desecrated [real_name]") // taboo_core.dm
	log_game("[key_name(P)] desecrated the body of [real_name] ([account]) at ([x],[y],[z]).")

#undef DESECRATE_STEPS
