// ============================================================
// The Wizard (Station Crew antagonist)
// ------------------------------------------------------------
// One wizard, sent alone by a federation of wizards to work against the
// station. They start in a hidden den (wizard_den.dm), spend points in their
// spellbook (wizard_spellbook.dm) and go aboard by magic. Their objectives
// come from the pool the traitors draw from (station_objectives.dm), and they
// are done when they die: the shift goes on.
//
// /tg/station's wizard is the reference for what the role does. Everything
// here, words and pictures included, is this mode's own, and it shares
// nothing with the magic of Civ13's other modes and worlds.
//
// Runs only where map.station_wizard_allowed(): the Station Crew map, not the
// Extended station.
// ============================================================

#define WIZARD_POOL_OBJECTIVES 2

/// TRUE when a wizard can come aboard on this map.
/obj/map_metadata/proc/station_wizard_allowed()
	return FALSE

/// The wizard role of M, or null.
/proc/wizard_role(mob/M)
	return M?.mind?.has_antag_datum(/datum/antagonist/wizard)

// ---------------------------------------------------------------- threat

// Rare: a wizard changes the whole shift. It needs seven aboard because the
// wizard may be drawn from them, which leaves the six a lone traitor is meant for.
/datum/station_threat/wizard
	name = "a wizard"
	weight = 1
	min_crew = 7

/datum/station_threat/wizard/can_run(crew)
	return ..() && map?.station_wizard_allowed()

/datum/station_threat/wizard/begin(crew)
	if (!station_wizard_den_spot()) // wizard_den.dm
		return FALSE
	var/list/volunteers = station_outsiders_ask(1, "Wizard", "A wizard is coming to work against the station, alone. You would start in a hidden den with a spellbook and choose your spells. Do you want to play them?")
	return volunteers.len ? arrive(volunteers[1]) : FALSE

/// Builds a den and puts the player of volunteer in it as a wizard. Returns TRUE when they are in it; otherwise nothing is left behind.
/datum/station_threat/wizard/proc/arrive(mob/volunteer)
	var/datum/station_wizard_den/den = station_wizard_den_build()
	if (!den)
		return FALSE
	var/mob/living/human/H = station_outsider_body(volunteer, den.centre)
	if (!H)
		qdel(den)
		return FALSE
	den.welcome(H)
	var/datum/antagonist/wizard/W = new
	W.den = den
	H.real_name = station_wizard_name(H.real_name)
	H.name = H.real_name
	H.mind.name = H.real_name
	wizard_equip(H)
	H.mind.assigned_role = "Wizard"
	return !!H.mind.add_antag_datum(W)

/// A wizard's name: the first word of their own, and what other wizards call them.
/proc/station_wizard_name(own_name)
	var/list/words = splittext("[own_name]", " ")
	return "[words[1]] the [pick("Ashen", "Moonlit", "Unshaven", "Quiet", "Improbable", "Lantern-Eyed", "Seventh", "Overdue", "Owl-Friend", "Star-Counter", "Damp", "Twice-Struck", "Bottle-Green", "Unlikely", "Long-Winded", "Barefoot")]"

/// Dresses H as a wizard and gives them their spellbook. What was in the way drops at their feet.
/proc/wizard_equip(mob/living/human/H)
	for (var/obj/item/I in list(H.wear_suit, H.head))
		H.drop_from_inventory(I)
	if (!H.w_uniform)
		H.equip_to_slot_or_del(new /obj/item/clothing/under/medieval/blue(H), slot_w_uniform)
	if (!H.shoes)
		H.equip_to_slot_or_del(new /obj/item/clothing/shoes/medieval(H), slot_shoes)
	if (!H.back)
		H.equip_to_slot_or_del(new /obj/item/weapon/storage/backpack/satchel(H), slot_back)
	H.equip_to_slot_or_del(new /obj/item/clothing/suit/wizard_robe(H), slot_wear_suit)
	H.equip_to_slot_or_del(new /obj/item/clothing/head/wizard_hat(H), slot_head)
	var/obj/item/weapon/wizard_spellbook/B = new(get_turf(H))
	if (!H.put_in_hands(B))
		B.loft_item_settle(H)

// ---------------------------------------------------------------- the role

/datum/antagonist/wizard
	name = "Wizard"
	roundend_category = "wizards"
	hud_label = "W"
	hud_colour = "#7a8cff"
	incompatible = list(/datum/antagonist)
	// The hidden room they started in, until it closes (wizard_den.dm).
	var/datum/station_wizard_den/den = null
	var/tmp/button_timer = null

/datum/antagonist/wizard/persistence_runtime_var(key)
	return key == "button_timer" || ..()

/datum/antagonist/wizard/can_be_owned(datum/mind/new_owner)
	return map?.station_wizard_allowed() && ..()

/datum/antagonist/wizard/Destroy()
	if (button_timer)
		deltimer(button_timer)
		button_timer = null
	for (var/id in spells)
		qdel(spells[id])
	spells.Cut()
	den = null
	return ..()

/datum/antagonist/wizard/on_gain()
	if (!objectives.len)
		forge_objectives()
	..()

/// Gives the wizard objectives from the station pool and one to stay alive.
/datum/antagonist/wizard/proc/forge_objectives()
	for (var/i in 1 to WIZARD_POOL_OBJECTIVES)
		add_objective(station_pool_objective(src), TRUE) // station_crew/station_objectives.dm
	var/datum/objective/survive/S = new
	S.owner = owner
	add_objective(S, TRUE)

/datum/antagonist/wizard/greet()
	var/mob/living/L = owner.current
	to_chat(L, SPAN_DANGER("<big>You are a wizard.</big>"))
	to_chat(L, SPAN_DANGER("The Wizards' Federation has sent you, alone, to work against the station."))
	to_chat(L, SPAN_NOTICE("Use your spellbook to spend [points] points on spells and goods. Each spell gets a button at the top of your screen. In this den you can still change your mind about what you chose."))
	to_chat(L, SPAN_NOTICE("Most spells need your robe and hat on, your hands free and your voice."))
	if (den)
		to_chat(L, SPAN_NOTICE("The circle on the floor takes you to a department of the station, once, and the den closes behind you. It closes in ten minutes either way."))

/datum/antagonist/wizard/apply_innate_effects(mob/living/body)
	for (var/id in spells)
		var/datum/wizard_spell/S = spells[id]
		S.button?.Grant(body)

/datum/antagonist/wizard/remove_innate_effects(mob/living/body)
	for (var/id in spells)
		var/datum/wizard_spell/S = spells[id]
		S.button?.Remove(body)

/// Called by each spell as it is cast: counts its rest down on the buttons.
/datum/antagonist/wizard/proc/spell_cast(datum/wizard_spell/S)
	if (!button_timer)
		button_timer = addtimer(CALLBACK(src, PROC_REF(refresh_buttons)), 1 SECOND, TIMER_STOPPABLE|TIMER_LOOP)
	refresh_buttons()

/// Redraws the spell buttons, until none is resting.
/datum/antagonist/wizard/proc/refresh_buttons()
	owner?.current?.update_action_buttons()
	for (var/id in spells)
		var/datum/wizard_spell/S = spells[id]
		if (S.seconds_left())
			return
	if (button_timer)
		deltimer(button_timer)
		button_timer = null

/// The spells learnt, as "Fireball II, Blink".
/datum/antagonist/wizard/proc/spells_text()
	var/list/names = list()
	for (var/id in spells)
		var/datum/wizard_spell/S = spells[id]
		names += S.level > 1 ? "[S.name] [roman_numeral(S.level)]" : S.name
	return names.len ? english_list(names) : "none"

/datum/antagonist/wizard/roundend_report()
	. = ..()
	. += "<br>Spells: [spells_text()]."
	if (goods.len)
		. += "<br>Goods: [english_list(goods)]."

/datum/antagonist/wizard/admin_panel_data()
	return "Spells: [spells_text()]. [points] point\s left.[den ? " Still in the den." : ""]"

// An admin's wizard gets the same start: the clothes, the book and the den.
/datum/antagonist/wizard/admin_add(datum/mind/new_owner, mob/admin)
	var/mob/living/human/H = new_owner.current
	if (istype(H) && can_be_owned(new_owner))
		den = station_wizard_den_build()
		if (den)
			den.welcome(H)
		else
			to_chat(admin, SPAN_WARNING("There is no room for a den outside the station. [H] stays where they are."))
		wizard_equip(H)
	return ..()

#undef WIZARD_POOL_OBJECTIVES
