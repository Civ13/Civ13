/*
 * The browser page's side tabs (core/tools/discord_activity/public/frame.js), as Civ13 fills them in.
 *
 * page_frame() names the tabs, page_panel() says what stands in the open one, page_act() does what was chosen there.
 * The page draws the blocks and has tabs of its own for what lies nearby, every command and its settings.
 */

#define PAGE_ANYWHERE "random"

/datum/discord_watch/civ13
	/// The part of the body the Body tab tells about.
	var/page_part = "chest"

/datum/discord_watch/civ13/open_side_tab(id)
	var/was_plain = isnull(panel)
	..()
	if (was_plain && !isnull(panel))
		masks_due = TRUE

/// Parts of the page's body figure that belong to each part of the body.
/proc/discord_page_figure(zone)
	var/static/list/parts = null
	if (!parts)
		parts = list("head" = "head", "eyes" = "eyes", "mouth" = "mouth", "chest" = "chest", "groin" = "groin",
			"r_arm" = "right arm", "r_hand" = "right hand", "l_arm" = "left arm", "l_hand" = "left hand",
			"r_leg" = "right leg", "r_foot" = "right foot", "l_leg" = "left leg", "l_foot" = "left foot")
	return zone ? parts[zone] : parts

/// Where each worn thing hangs around the figure: slot, name, place on a sheet 300 wide and 290 high, and what it covers.
/proc/discord_page_slots()
	var/static/list/slots = null
	if (!slots)
		slots = list(
			list(slot_r_ear, "Right ear", list(32, 2), null),
			list(slot_eyes, "Eyes", list(81, 2), null),
			list(slot_head, "Head", list(130, 2), list("head")),
			list(slot_wear_mask, "Mask", list(179, 2), list("head")),
			list(slot_l_ear, "Left ear", list(228, 2), null),
			list(slot_gloves, "Gloves", list(4, 58), list("right hand", "left hand")),
			list(slot_shoulder, "Shoulder", list(64, 58), null),
			list(slot_back, "Back", list(196, 58), null),
			list(slot_w_uniform, "Clothing", list(196, 148), list("chest", "groin", "right arm", "left arm")),
			list(slot_wear_suit, "Over it", list(256, 58), list("chest", "groin", "right arm", "left arm", "right leg", "left leg")),
			list(slot_r_hand, "Right hand", list(4, 148), null),
			list(slot_belt, "Belt", list(64, 148), null),
			list(slot_l_hand, "Left hand", list(256, 148), null),
			list(slot_r_store, "Right pocket", list(64, 196), null),
			list(slot_l_store, "Left pocket", list(196, 196), null),
			list(slot_shoes, "Shoes", list(64, 244), list("right foot", "left foot")),
			list(slot_wear_id, "Hip", list(196, 244), null),
		)
	return slots

/// Whether the held thing I goes into H's empty slot. Only asks mob_can_equip() where the thing could go at all, since some things act on being asked.
/proc/discord_page_fits(obj/item/I, mob/living/human/H, slot)
	var/needed = slot_flags_enumeration["[slot]"]
	if (needed && !(needed & I.slot_flags))
		return FALSE
	if ((slot == slot_l_store || slot == slot_r_store) && istype(I, /obj/item/weapon/gun))
		var/obj/item/weapon/gun/G = I
		if (G.silencer || !G.pocket)
			return FALSE
	return I.mob_can_equip(H, slot, TRUE) ? TRUE : FALSE

/datum/discord_activity/civ13/page_frame(datum/discord_watch/W, mob/M)
	if (!ishuman(M) || M.stat == DEAD || !discord_play_session(M))
		return null
	var/static/list/frame = null
	if (!frame)
		frame = list(
			"tabs" = list(
				list("id" = "bag", "name" = "Bag"),
				list("id" = "worn", "name" = "Worn"),
				list("id" = "fight", "name" = "Fight"),
				list("id" = "body", "name" = "Body"),
				list("id" = "moves", "name" = "Moves"),
				list("id" = "work", "name" = "Work"),
				list("id" = "people", "name" = "People"),
				list("id" = "rest", "name" = "Rest"),
			),
		)
	return frame

/datum/discord_activity/civ13/page_panel(datum/discord_watch/W, mob/M, panel)
	var/mob/living/human/H = M
	if (!page_frame(W, M))
		return null
	switch (panel)
		if ("bag")
			return page_bag(W, H)
		if ("worn")
			return list(list("kind" = "doll", "use" = "worn", "slots" = page_worn(W, H)), list("kind" = "note", "text" = "Click a thing to use what you hold on it. With an empty hand, the click opens it or takes it off. Click a slot marked Here to put on what you hold."))
		if ("fight")
			return page_fight(H)
		if ("body")
			return page_body(W, H)
		if ("moves")
			return page_moves(H)
		if ("work")
			return page_work(H)
		if ("people")
			return page_people(H)
		if ("rest")
			return page_rest(W, H)
	return null

/// Whether the side tabs do what this part of the HUD does.
/proc/discord_page_shows(name)
	var/static/list/shown = null
	if (!shown)
		shown = list()
		for (var/part in list("intent", "help", "disarm", "grab", "harm", "m_intent", "stance", "secondary attack", "mode", "tactic", "combat stance", "equip", "swap hand",
			"damage zone", "random damage zone", "drop", "throw", "resist", "pull", "toggle inventory", "health", "nutrition"))
			shown[part] = TRUE
	return shown[name]

/// A thing as the page's boxes take it.
/datum/discord_activity/civ13/proc/page_thing(datum/discord_watch/W, obj/item/I, held = FALSE)
	var/obj/item/stack/stack = I
	return list(W.menu_id(I), W.dump.app_index(I, I.appearance), "[I.name]", istype(stack) ? stack.amount : 1, held ? 1 : 0)

/// The numbers of those of slots that H has empty, so that a thing can be dragged onto their empty places.
/datum/discord_activity/civ13/proc/page_free(datum/discord_watch/W, mob/living/human/H, list/slots)
	. = list()
	for (var/slot in slots)
		if (H.get_equipped_item(slot))
			continue
		for (var/obj/screen/inventory/box in H.HUDinventory)
			if (box.slot_id == slot)
				. += W.menu_id(box)
				break

/datum/discord_activity/civ13/proc/page_bag(datum/discord_watch/W, mob/living/human/H)
	. = list()
	var/obj/item/active = H.get_active_hand()
	var/list/hands = list()
	for (var/obj/item/I in list(H.r_hand, H.l_hand))
		hands += list(page_thing(W, I, I == active))
	. += list(list("kind" = "bag", "title" = "Hands", "items" = hands, "places" = 2, "free" = page_free(W, H, list(slot_r_hand, slot_l_hand))))
	var/list/pockets = list()
	for (var/obj/item/I in list(H.r_store, H.l_store))
		pockets += list(page_thing(W, I))
	var/list/free = page_free(W, H, list(slot_r_store, slot_l_store))
	if (pockets.len || (H.w_uniform && free.len))
		. += list(list("kind" = "bag", "title" = "Pockets", "items" = pockets, "places" = 2, "free" = free))
	for (var/obj/item/weapon/storage/bag as anything in storage_window_carried_holders(H))
		if (!bag.storage_contents_accessible())
			continue
		var/list/items = list()
		for (var/obj/item/I in bag)
			items += list(page_thing(W, I))
		. += list(list("kind" = "bag", "title" = "[bag.name]", "items" = items, "places" = bag.storage_slots, "id" = W.menu_id(bag)))
		if (active && active != bag && active.loc == H && !(bag in active) && bag.can_be_inserted(active, TRUE))
			. += list(list("kind" = "act", "text" = "Put [active.name] in", "part" = "stow", "value" = W.menu_id(bag)))
	. += list(list("kind" = "presses", "title" = "With your hands", "groups" = list("Hands")))

/datum/discord_activity/civ13/page_carried(datum/discord_watch/W, mob/M)
	var/mob/living/human/H = M
	if (!istype(H))
		return null
	var/list/things = list()
	var/obj/item/active = H.get_active_hand()
	var/obj/item/other = H.get_inactive_hand()
	for (var/obj/item/I in list(active, other))
		things += list(list(W.menu_id(I), "[I.name]", "hand"))
	for (var/obj/item/I in list(H.r_store, H.l_store))
		things += list(list(W.menu_id(I), "[I.name]", "bag"))
	for (var/obj/item/weapon/storage/bag as anything in storage_window_carried_holders(H))
		if (!bag.storage_contents_accessible())
			continue
		for (var/obj/item/I in bag)
			things += list(list(W.menu_id(I), "[I.name]", "bag"))
	for (var/list/row as anything in discord_page_slots())
		var/slot = row[1]
		var/obj/item/I = H.get_equipped_item(slot)
		if (I && I != active && I != other && I != H.r_store && I != H.l_store)
			things += list(list(W.menu_id(I), "[I.name]", "worn"))
	return list("hands" = list(active ? W.menu_id(active) : 0, other ? W.menu_id(other) : 0), "things" = things)

/datum/discord_activity/civ13/proc/page_worn(datum/discord_watch/W, mob/living/human/H)
	. = list()
	var/obj/item/active = H.get_active_hand()
	var/list/has = H.species?.hud?.equip_slots
	var/list/boxes = list()
	for (var/obj/screen/inventory/box in H.HUDinventory)
		boxes["[box.slot_id]"] = box
	for (var/list/row as anything in discord_page_slots())
		var/slot = row[1]
		if (has && !(slot in has))
			continue
		var/obj/item/I = H.get_equipped_item(slot)
		var/hand = 0 // 1 for a hand, 2 for the one in use
		if (slot == slot_r_hand || slot == slot_l_hand)
			hand = (slot == slot_l_hand) == (H.hand ? TRUE : FALSE) ? 2 : 1
		var/obj/screen/inventory/box = boxes["[slot]"]
		. += list(list(slot, row[2], row[3], row[4], I ? page_thing(W, I, hand && I == active) : null, (!I && !hand && active && discord_page_fits(active, H, slot)) ? 1 : 0, hand, box ? W.menu_id(box) : 0))

/datum/discord_activity/civ13/proc/page_fight(mob/living/human/H)
	var/static/list/intents = list(
		list("help", "Help", "Touch, use and help without harm"),
		list("disarm", "Disarm", "Shove people, or knock things from their hands"),
		list("grab", "Grab", "Take hold of people"),
		list("harm", "Harm", "Strike to hurt"),
	)
	var/static/list/guards = list(
		list(I_DODGE, "Dodge", "Step out of the way of blows"),
		list(I_PARRY, "Parry", "Turn blows aside with what you hold"),
	)
	var/static/list/tactics = list(
		list("charge", "Charge", "Your blows land harder"),
		list("aim", "Focus", "Your blows land more often"),
		list("rush", "Rush", "You strike again sooner"),
		list("defend", "Defend", "You dodge and parry more often"),
	)
	var/static/list/seconds = list(
		list("kick", "Kick", "Middle click kicks"),
		list("jump", "Jump", "Middle click jumps"),
		list("bite", "Bite", "Middle click bites"),
	)
	var/list/zones = list()
	for (var/zone in discord_page_figure())
		zones += list(list(zone, discord_page_figure(zone), list(discord_page_figure(zone))))
	var/list/stances = list()
	for (var/stance in list(COMBAT_STANCE_MANUAL) + combat_stance_order)
		stances += list(list(stance, combat_stance_names[stance], combat_stance_blurbs[stance]))
	var/manual = H.combat_stance == COMBAT_STANCE_MANUAL
	return list(
		list("kind" = "beside", "blocks" = list(
			list(
				list("kind" = "title", "text" = "Aim for"),
				list("kind" = "doll", "use" = "aim", "zones" = zones, "on" = manual ? H.targeted_organ : null, "any" = PAGE_ANYWHERE),
				list("kind" = "set", "title" = "Intent", "part" = "intent", "options" = intents, "on" = H.a_intent),
			),
			list(
				list("kind" = "set", "title" = "Stance", "part" = "stance", "options" = stances, "on" = H.combat_stance),
				list("kind" = "note", "text" = combat_stance_blurbs[H.combat_stance]),
			),
		)),
		list("kind" = "set", "title" = "When somebody strikes at you", "part" = "guard", "options" = guards, "on" = H.defense_intent),
		list("kind" = "set", "title" = "Tactic", "part" = "tactic", "options" = tactics, "on" = H.tactic),
		list("kind" = "set", "title" = "Second attack", "part" = "second", "options" = seconds, "on" = H.middle_click_intent),
		list("kind" = "presses", "title" = "Now", "ids" = list("attack", "throw", "resist", "aim", "sights", "holster", "face")),
		list("kind" = "commands", "topics" = list("Fighting")),
	)

/// How the two readings of the toilet are worded by excrement_stage_of().
/datum/discord_activity/civ13/proc/page_toilet(stage)
	switch (stage)
		if (1)
			return "You could go"
		if (2)
			return "You need to go"
		if (3)
			return "You must go now"
	return "No need"

/datum/discord_activity/civ13/proc/page_body(datum/discord_watch/civ13/W, mob/living/human/H)
	var/list/health = H.mfd_health()
	var/list/zones = list()
	var/list/looked = null
	for (var/list/limb as anything in health["limbs"])
		var/part = limb["part"]
		var/drawn = discord_page_figure(part)
		if (!drawn)
			continue
		var/list/marks = limb["marks"]
		var/list/wrong = list()
		if (limb["missing"])
			wrong += "missing"
		else
			switch (limb["grade"])
				if (1)
					wrong += "lightly hurt"
				if (2)
					wrong += "hurt"
				if (3)
					wrong += "badly hurt"
				if (4)
					wrong += "ruined"
			wrong += marks - "bandaged"
		var/hurt = limb["missing"] ? 100 : limb["grade"] * 25
		if (!hurt && length(marks & list("bleeding", "broken", "dislocated", "necrotic", "useless")))
			hurt = 25
		zones += list(list(part, drawn, list(drawn), hurt, wrong.Join(", "), (marks && ("bandaged" in marks)) ? 1 : 0))
		if (part == W.page_part)
			looked = limb
			looked["wrong"] = wrong
	var/list/told = list(list("kind" = "title", "text" = discord_page_figure(W.page_part)))
	if (!looked || looked["missing"])
		told += list(list("kind" = "text", "text" = "Missing."))
	else
		var/list/wrong = looked["wrong"]
		var/list/marks = looked["marks"]
		told += list(list("kind" = "text", "text" = wrong.len ? "[capitalize(wrong.Join(", "))]." : "Unhurt."))
		if (looked["pain"])
			told += list(list("kind" = "note", "text" = "Feels: [looked["pain"]]."))
		if ("bandaged" in marks)
			told += list(list("kind" = "note", "text" = "Bandaged."))
		var/obj/item/active = H.get_active_hand()
		if (istype(active, /obj/item/stack/medical) || istype(active, /obj/item/weapon/surgery) || istype(active, /obj/item/weapon/reagent_containers))
			told += list(list("kind" = "act", "text" = "Use [active.name] here", "part" = "treat", "value" = W.page_part))
	told += list(list("kind" = "act", "text" = "Look yourself over", "part" = "look over", "value" = 1))
	. = list(list("kind" = "beside", "blocks" = list(list(list("kind" = "doll", "use" = "body", "zones" = zones, "on" = W.page_part)), told)))
	var/list/rows = list(
		list("Pain", health["pain"] == "pain" ? "Moderate" : capitalize(replacetext(health["pain"], " pain", ""))),
		list("Blood", capitalize(health["blood"])),
		list("Breath", capitalize(health["breath"])),
		list("Warmth", capitalize(health["temp_word"])),
		list("Wetness", H.get_wetness_description()),
	)
	if (health["sick"] != "fine")
		rows += list(list("Sickness", capitalize(health["sick"])))
	if (H.death_weakness_left > 0)
		rows += list(list("Shaken by death", "Half damage to people for [max(1, round(H.death_weakness_left / 60))] more minutes"))
	. += list(list("kind" = "facts", "title" = "How you are", "rows" = rows))
	if (!H.needs_active())
		. += list(list("kind" = "commands", "topics" = list("Body and rest")))
		return
	var/list/needs = H.mfd_needs()
	rows = list(
		list("Mood", capitalize(needs["mood_word"])),
		list("Focus", capitalize(needs["focus_word"])),
		list("Energy stored", capitalize(needs["calories_word"])),
		list("Stomach", "[needs["stomach"]]% full"),
		list("Diet", "+[round(H.diet_capacity_bonus() * 100)]% stamina"),
		list("Bladder", page_toilet(H.excrement_stage_of("bladder"))),
		list("Bowels", page_toilet(H.excrement_stage_of("bowels"))),
		list("Cleanliness", capitalize(needs["hygiene_word"])),
	)
	if (needs["malnourish_word"])
		rows += list(list("Nourishment", capitalize(needs["malnourish_word"])))
	if (needs["scurvy"])
		rows += list(list("Scurvy", needs["scurvy"]))
	. += list(list("kind" = "facts", "title" = "What your body needs", "rows" = rows))
	rows = list()
	for (var/id in personality_needs())
		var/datum/personality_need/N = personality_need(id)
		rows += list(list(capitalize(N.met_word), need_value_word(H.get_need(id))))
	if (rows.len)
		. += list(list("kind" = "facts", "title" = "What you long for", "rows" = rows))
	. += list(list("kind" = "commands", "topics" = list("Body and rest")))

/// What the Emotes window lists besides dancing and resting on the ground, as options of a "set" block.
/datum/discord_activity/civ13/proc/page_gestures()
	var/static/list/options = null
	if (!options)
		options = list()
		var/static/list/names = list("eyebrow" = "raise an eyebrow", "handsup" = "hands up", "look" = "look at", "raise" = "raise a hand", "charge" = "call a charge", "medic" = "call for a medic")
		for (var/act in emote_panel_acts() - ground_rest_emotes() - list("dance", "getup"))
			options += list(list(act, capitalize(names[act] || act), ""))
	return options

/datum/discord_activity/civ13/proc/page_moves(mob/living/human/H)
	var/static/list/stances = list(list("stand", "Stand", ""), list("crouch", "Crouch", "Walk quietly"), list("prone", "Lie flat", "Crawl"))
	var/static/list/speeds = list(list("walk", "Walk", ""), list("run", "Run", ""), list("sprint", "Sprint", "Until you are out of breath"))
	var/static/list/rests = null
	if (!rests)
		rests = list()
		var/list/ways = ground_rest_emotes()
		for (var/act in ways)
			rests += list(list(act, capitalize(ways[act]), ""))
		rests += list(list("getup", "Get up", ""))
	return list(
		list("kind" = "dances", "on" = H.dancing() ? H.dance_rig.dance : null),
		list("kind" = "set", "title" = "Posture", "part" = "posture", "options" = stances, "on" = H.current_stance()),
		list("kind" = "set", "title" = "Speed", "part" = "speed", "options" = speeds, "on" = H.current_speed()),
		list("kind" = "set", "title" = "Sit and lie on the ground", "part" = "emote", "options" = rests),
		list("kind" = "presses", "ids" = list("buckle", "unpull", "face")),
		list("kind" = "set", "title" = "Gestures", "part" = "emote", "options" = page_gestures()),
		list("kind" = "commands", "topics" = list("Moving")),
	)

/// The rows of a status tab as the page takes them, without their markup.
/datum/discord_activity/civ13/proc/page_rows(list/told)
	. = list()
	var/static/regex/markup = regex("<\[^>\]*>", "g")
	for (var/list/row as anything in told)
		if (!length("[row[2]]"))
			continue // a heading
		var/name = trim(markup.Replace("[row[1]]", ""))
		if (copytext(name, -1) == ":")
			name = copytext(name, 1, -1)
		. += list(list(name, markup.Replace("[row[2]]", "")))

/datum/discord_activity/civ13/proc/page_work(mob/living/human/H)
	. = list()
	var/list/rows = list()
	for (var/name in H.stats)
		if (name != "stamina" && name != "magic")
			rows += list(list(capitalize(name), "[stat_coeff_text(H.getStatCoeff(name))]x average"))
	. += list(list("kind" = "facts", "title" = "Skills", "rows" = rows))
	. += list(list("kind" = "commands", "topics" = list("Hands and work", "Learning and trade")))
	if (map?.book_research_enabled())
		. += list(list("kind" = "facts", "title" = "Scholarship", "rows" = page_rows(H.scholarship_panel_rows())))

/datum/discord_activity/civ13/proc/page_people(mob/living/human/H)
	. = list()
	var/list/rows = list()
	if (H.civilization)
		rows += list(list("Faction", H.civilization == "none" ? "None" : "[H.civilization]"))
	if (H.religion)
		rows += list(list("Religion", H.religion == "none" ? "None" : "[H.religion]"))
	if (map?.age)
		rows += list(list("Age", "[map.age]"))
	if (H.original_job_title == "Nomad" && H.civilization && H.civilization != "none")
		var/list/research = map.custom_civs?[H.civilization]
		if (length(research) >= 3)
			rows += list(list("Industrial research", "[research[1]] / [civmax_research[1]]"), list("Military research", "[research[2]] / [civmax_research[2]]"), list("Health research", "[research[3]] / [civmax_research[3]]"))
	if (rows.len)
		. += list(list("kind" = "facts", "title" = "Who you belong to", "rows" = rows))
	var/static/regex/markup = regex("<\[^>\]*>", "g")
	rows = list()
	if (H.relationships_active())
		for (var/line in H.relationships_report())
			var/cut = findtext(line, ": ")
			if (cut)
				rows += list(list(html_decode(markup.Replace(copytext(line, 1, cut), "")), capitalize(copytext(line, cut + 2))))
	if (rows.len)
		. += list(list("kind" = "facts", "title" = "People you know", "rows" = rows))
	. += list(list("kind" = "commands", "topics" = list("Talk and people", "Faction")))

/datum/discord_activity/civ13/can_act(datum/discord_watch/W, mob/M)
	. = ..()
	var/datum/agent_character/discord/play = . ? discord_play_session(M) : null
	if (!play)
		return
	var/why = play.held_still()
	if (why)
		to_chat(M, SPAN_WARNING(why))
		return FALSE
	if (travel_hold_input(M))
		return FALSE

/datum/discord_activity/civ13/page_act(datum/discord_watch/civ13/W, mob/M, part, value)
	set waitfor = FALSE
	var/mob/living/human/H = M
	if (!istype(W) || !page_frame(W, M))
		return FALSE
	switch (part)
		if ("aim")
			if (value != PAGE_ANYWHERE && !discord_page_figure(value))
				return FALSE
			H.page_aim(value)
			return TRUE
		if ("intent")
			if (!(value in list("help", "disarm", "grab", "harm")))
				return FALSE
			H.set_action_intent(value)
			return TRUE
		if ("stance")
			return H.set_combat_stance(value)
		if ("guard")
			return (value in list(I_DODGE, I_PARRY)) && page_turn(H, "mode", "defense_intent", value)
		if ("tactic")
			return (value in list("charge", "aim", "rush", "defend")) && page_turn(H, "tactic", "tactic", value)
		if ("second")
			return (value in list("kick", "jump", "bite")) && page_turn(H, "secondary attack", "middle_click_intent", value)
		if ("posture")
			return H.set_stance(value)
		if ("speed")
			return H.set_speed(value)
		if ("wear")
			return page_wear(H, value)
		if ("stow")
			var/obj/item/held = H.get_active_hand()
			var/obj/item/weapon/storage/bag = W.resolve_thing(value)
			if (!held || !(bag in storage_window_carried_holders(H)))
				return FALSE
			. = TRUE
			held.inventory_drag_transfer(bag, H)
		if ("check")
			if (!discord_page_figure(value))
				return FALSE
			W.page_part = value
			return TRUE
		if ("treat")
			if (!H.get_active_hand() || !H.organs_by_name[value])
				return FALSE
			. = TRUE
			page_treat(H, value)
		if ("look over")
			. = TRUE
			H.exam_self()
		if ("sleep")
			. = TRUE
			var/datum/agent_character/discord/play = discord_play_session(H)
			play?.discord_sleep()
		if ("emote")
			if (H.stat != CONSCIOUS || !(value in emote_panel_acts()))
				return FALSE
			. = TRUE
			H.emote(value)
		if ("dance")
			if (!istext(value))
				return FALSE
			return page_dance(H, lowertext(value))
	return .

/// Turns a button of the HUD with several states until varname is value, as clicks on it would, and says it once.
/datum/discord_activity/civ13/proc/page_turn(mob/living/human/H, key, varname, value)
	var/obj/screen/button = H.HUDneed[key]
	if (!button)
		return FALSE
	for (var/i in 1 to 4)
		if (H.vars[varname] == value)
			return TRUE
		button.Click(null, "mapwindow.map", "left=1")
	return H.vars[varname] == value

/// Takes off what is worn at slot, or puts what is in hand there. For a hand: takes that hand into use.
/datum/discord_activity/civ13/proc/page_wear(mob/living/human/H, slot)
	set waitfor = FALSE
	. = FALSE
	var/obj/screen/inventory/place = null
	for (var/obj/screen/inventory/box in H.HUDinventory)
		if (box.slot_id == slot)
			place = box
			break
	if (!place)
		return
	if (slot == slot_r_hand || slot == slot_l_hand)
		if ((slot == slot_l_hand) != (H.hand ? TRUE : FALSE))
			H.swap_hand()
		return TRUE
	var/obj/item/held = H.get_active_hand()
	var/obj/item/worn = H.get_equipped_item(slot)
	if (!worn)
		return held ? held.inventory_drag_transfer(place, H) : FALSE
	if (held)
		if (H.get_inactive_hand())
			to_chat(H, SPAN_WARNING("Your hands are full."))
			return
		H.swap_hand()
	var/free = H.hand ? slot_l_hand : slot_r_hand
	for (var/obj/screen/inventory/box in H.HUDinventory)
		if (box.slot_id == free)
			. = TRUE
			worn.inventory_drag_transfer(box, H)
			return

/// Uses what H holds on a part of their own body. With help intent nobody strikes themselves from here.
/datum/discord_activity/civ13/proc/page_treat(mob/living/human/H, part)
	set waitfor = FALSE
	var/aimed = H.targeted_organ
	var/meant = H.a_intent
	H.targeted_organ = part
	if (meant != "help")
		H.set_action_intent("help")
	H.ClickOn(H, "left=1")
	if (QDELETED(H))
		return
	if (H.targeted_organ == part)
		H.targeted_organ = aimed
	if (meant != "help" && H.a_intent == "help")
		H.set_action_intent(meant)

/// Starts a dance by name, or stops the one going on for "".
/datum/discord_activity/civ13/proc/page_dance(mob/living/human/H, name)
	set waitfor = FALSE
	. = FALSE
	if (H.stat != CONSCIOUS)
		return
	if (!length(name))
		if (!H.dancing())
			return
		. = TRUE
		H.emote("dance")
		return
	if (!(name in dance_names()))
		to_chat(H, SPAN_WARNING("There is no dance called [html_encode(copytext_char(name, 1, 41))]."))
		return
	// Going from one dance to the next is not said again each time.
	if (H.dancing())
		return H.start_dance(name)
	. = TRUE
	H.emote("dance-[name]")

/// Aims at zone, as a click on the HUD's figure does.
/mob/living/human/proc/page_aim(zone)
	combat_stance_doll_clicked()
	targeted_organ = zone
	for (var/name in list("damage zone", "random damage zone"))
		var/obj/screen/doll = HUDneed[name]
		doll?.update_icon()

/// The dances by kind: list(name, note, dances). A dance that no kind lists goes under "Others".
/datum/discord_activity/civ13/proc/page_dance_groups()
	var/static/list/groups = null
	if (groups)
		return groups
	var/list/kinds = list(
		list("Party", "", list("sway", "two step", "bounce", "disco", "twist", "shuffle", "running man", "moonwalk", "floss", "arm wave", "hype", "raise the roof", "sprinkler", "hand jive", "shimmy", "hip roll", "snap", "headbang", "dougie", "soulja boy")),
		list("Folk and stage", "", list("jig", "squat kick", "can-can", "charleston", "heel tap", "hornpipe", "highland", "flamenco", "polka", "conga", "leap", "kick step", "high kick", "stomp", "stomp clap")),
		list("Two people", "Somebody beside you who does the same dance becomes your partner.", list("waltz", "tango", "swing", "high five")),
		list("Acrobatics", "", list("backflip", "cartwheel", "worm", "windmill", "headspin", "handstand", "six step", "spin kick", "star jump", "superman", "splits", "knee slide")),
		list("Playful", "", list("robot", "chicken", "lasso", "scythe", "tomb walk", "zombie", "puppet", "air guitar", "air drums", "conductor", "swim", "hitchhike", "money rain", "waddle", "crab walk", "weightless", "nervous step", "lantern", "guard crack", "big number")),
		list("Poses", "", list("check", "drop", "freeze", "clap", "strut", "stroll", "march", "swagger", "panic run", "cheer", "salute snap", "bow", "point", "point and shout", "give up", "stretch", "lean back", "shrug", "sip", "carry bop")),
		list("Sitting", "These also work on a seat or in the saddle. The last two need a hammock.", list("seat bop", "seat wave", "seat sway", "saddle bop", "saddle bounce", "row", "hammock swing", "hammock sip")),
		list("Concert", "To crowd surf, face people who dance crowd hands.", list("bass wave", "low drop", "call and response", "clap pass", "crowd hands", "crowd surf", "arm call", "glow stick sway", "drink bounce", "rail bounce", "dj decks", "engineer nod", "case push")),
		list("Letters and spins", "", list("letter i", "letter d", "letter g", "letter a", "letter f", "spin north", "spin east", "spin south", "spin west")),
	)
	var/list/left = dance_names()
	for (var/list/kind as anything in kinds)
		kind[3] = kind[3] & left
		left -= kind[3]
	if (left.len)
		kinds += list(list("Others", "", left))
	groups = kinds
	return groups

/datum/discord_activity/civ13/page_dances(datum/discord_watch/W, mob/M, name)
	var/mob/living/human/H = M
	if (!page_frame(W, M) || !core_hooks().limb_mask_icon(H))
		return null
	if (isnull(name))
		var/datum/limb_joints/joints = core_hooks().limb_joints(H)
		return joints ? list("groups" = page_dance_groups(), "joints" = joints.for_page(), "beat" = 400) : null
	if (!(name in dance_names()))
		return null
	// A rig for a turned view: it leaves the character's own alone, who may be dancing now.
	var/obj/effect/dance_rig/R = new(null, H, null, 45)
	R.home = SOUTH
	R.facing = SOUTH
	R.dance = name
	. = list("steps" = dance_steps(name, R))
	qdel(R)

#undef PAGE_ANYWHERE
