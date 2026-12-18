// Bowyer's bench (Val 2026-12-01). Load a wood stave, a bowstring and, for a
// composite bow, bone and sinew, and make a bow whose draw comes from what it
// is made of: a hardwood stave and a sinew string pull harder than a sawn
// plank and hemp, and a bone-and-sinew backing pulls harder still. A harder
// draw adds arrow damage and takes longer to draw. The hand recipes stay and
// make the plain bows as before.
//
// A bow keeps its stave, string, backing and draw as text and numbers, and
// rebuilds the stats from them on load (after_load), so world saves and
// region travel carry it; nothing it keeps is a list.

#define BOWYER_MIN_DRAW 0.85
#define BOWYER_MAX_DRAW 1.4
#define BOWYER_BACKING_DRAW 1.15

// How hard a stave of this wood pulls against a plain log stave, or 0 when
// it cannot be a stave.
/// Returns the draw strength factor of a bow stave made of material_name.
/proc/bowyer_stave_factor(material_name)
	switch (material_name)
		if ("wood")
			return 1
		if ("hardwood")
			return 1.15
		if ("bamboo")
			return 1.05
		if ("woodplank") // sawn across the grain
			return 0.95
	return 0

// The bowstring this stack makes, or null.
/// Returns the kind of bowstring item I is, or null if it is not one.
/proc/bowyer_string_kind(obj/item/I)
	if (!I || QDELETED(I))
		return null
	switch (I.type)
		if (/obj/item/stack/sinew)
			return "sinew"
		if (/obj/item/stack/catgut)
			return "catgut"
		if (/obj/item/stack/rope_yarn/flax)
			return "flax"
		if (/obj/item/stack/rope_yarn/hemp)
			return "hemp"
	return null

/// Returns the draw strength factor of a bowstring of this kind.
/proc/bowyer_string_factor(kind)
	switch (kind)
		if ("sinew", "catgut")
			return 1.05
		if ("flax")
			return 1
		if ("hemp")
			return 0.95
	return 0

/// Returns the draw strength of a bow from its stave material, string kind and whether it is backed.
/proc/bowyer_draw(stave_material, string_kind, backed)
	var/draw = bowyer_stave_factor(stave_material) * bowyer_string_factor(string_kind) * (backed ? BOWYER_BACKING_DRAW : 1)
	return round(max(BOWYER_MIN_DRAW, min(BOWYER_MAX_DRAW, draw)), 0.01)

/// Returns a word such as heavy or medium describing a bow draw strength.
/proc/bowyer_draw_word(draw)
	if (draw >= 1.2)
		return "very heavy"
	if (draw >= 1.05)
		return "heavy"
	if (draw > 0.95)
		return "medium"
	return "light"

/obj/item/weapon/gun/projectile/bow
	var/bow_stave // stave material name, set by a bowyer's bench
	var/bow_string // "sinew", "catgut", "flax" or "hemp"
	var/bow_backed = 0
	var/bow_draw = 0 // 0 for a bow not made at a bowyer's bench

// Stats from the draw; the bow's own type sets everything else. A harder draw
// adds up to 8 arrow damage (an arrow does 40) and draws up to 12% slower.
/obj/item/weapon/gun/projectile/bow/proc/apply_bowyer_stats()
	if (!isnum(bow_draw) || bow_draw <= 0)
		return
	bow_draw = max(BOWYER_MIN_DRAW, min(BOWYER_MAX_DRAW, bow_draw))
	damage_modifier = round((bow_draw - 1) * 20, 1)
	load_delay = max(1, round(initial(load_delay) * (0.7 + 0.3 * bow_draw), 1))

/obj/item/weapon/gun/projectile/bow/after_load()
	..()
	apply_bowyer_stats()

/obj/item/weapon/gun/projectile/bow/proc/bowyer_summary()
	if (!bow_draw)
		return null
	var/material/M = get_material_by_name(bow_stave)
	var/stave_name = M ? M.display_name : bow_stave
	return "A bowyer made it from a [stave_name] stave with a [bow_string] string[bow_backed ? ", backed with bone and sinew" : ""]. It has a [bowyer_draw_word(bow_draw)] draw ([damage_modifier >= 0 ? "+" : ""][damage_modifier] arrow damage)."

// A short, strongly recurved bow of a wood core, bone belly and sinew back.
// Made only at a bowyer's bench.
/obj/item/weapon/gun/projectile/bow/composite
	name = "composite bow"
	desc = "A short, strongly recurved bow of a wood core with a bone belly and a sinew back. Small enough to shoot from the saddle, and it pulls hard for its size."
	icon_state = "compositebow0"
	item_state = "compositebow0"
	icotype = "compositebow"
	throw_range = 6
	throw_speed = 2
	force = 7
	throwforce = 6
	max_shells = 1
	slot_flags = SLOT_SHOULDER | SLOT_BELT
	caliber = "arrow"
	ammo_type = /obj/item/ammo_casing/arrow
	gun_type = GUN_TYPE_BOW
	attachment_slots = null
	stat = "bow"
	move_delay = 5
	fire_delay = 8
	muzzle_flash = FALSE
	value = 25
	flammable = TRUE
	load_delay = 9
	projtype = "arrow"
	w_class = ITEM_SIZE_NORMAL
	accuracy = 5

#define BOWYER_TICKS_PER_STAVE 15

/obj/structure/component_workbench/bowyer
	name = "bowyer's bench"
	desc = "Select a bow, load a wood stave, a bowstring of sinew, catgut, flax or hemp yarn and, for a composite bow, bone and sinew, then make the bow. The stave and string set how hard it draws. Finished bows are left beside the bench."
	icon_state = "bowyer_bench"
	selected_tool = "Shortbow"
	assembly_time = 100 // per bow, plus 15 per stave

// Stave units, bone and backing sinew per bow; every bow also takes one string.
/obj/structure/component_workbench/bowyer/proc/bowyer_recipes()
	return list(
		"Primitive bow" = list("result" = /obj/item/weapon/gun/projectile/bow, "stave" = 6, "bone" = 0, "sinew" = 0),
		"Shortbow" = list("result" = /obj/item/weapon/gun/projectile/bow/shortbow, "stave" = 6, "bone" = 0, "sinew" = 0),
		"Longbow" = list("result" = /obj/item/weapon/gun/projectile/bow/longbow, "stave" = 10, "bone" = 0, "sinew" = 0),
		"Composite bow" = list("result" = /obj/item/weapon/gun/projectile/bow/composite, "stave" = 4, "bone" = 2, "sinew" = 2))

/obj/structure/component_workbench/bowyer/tool_recipes()
	return bowyer_recipes()

/obj/structure/component_workbench/bowyer/recipe_picker_details(choice, product, list/recipe)
	var/list/details = list("[recipe["stave"]] stave", "1 bowstring")
	if (recipe["bone"])
		details += "[recipe["bone"]] bone"
	if (recipe["sinew"])
		details += "[recipe["sinew"]] backing sinew"
	return details

/obj/structure/component_workbench/bowyer/after_load()
	..()
	if (!(selected_tool in bowyer_recipes())) selected_tool = "Shortbow"

/obj/structure/component_workbench/bowyer/can_use(mob/living/human/H)
	return !QDELETED(src) && ..() && !QDELETED(H) && anchored && !persistence_save_in_progress && !persistence_active_operation && !persistence_load_recovery_required

// Exact whole stacks only: relabelled subtypes are refused.
/obj/structure/component_workbench/bowyer/proc/stave_material(obj/item/I)
	if (!I || QDELETED(I) || !(I.type in list(/obj/item/stack/material/wood, /obj/item/stack/material/woodplank, /obj/item/stack/material/bamboo))) return null
	var/obj/item/stack/material/S = I
	var/material/M = S.get_material()
	if (!M || !bowyer_stave_factor(M.name) || S.amount != round(S.amount) || S.amount <= 0) return null
	return M.name

/obj/structure/component_workbench/bowyer/proc/is_bone(obj/item/I)
	if (!I || QDELETED(I) || I.type != /obj/item/stack/material/bone) return FALSE
	var/obj/item/stack/material/S = I
	var/material/M = S.get_material()
	return M && M.name == "bone" && S.amount == round(S.amount) && S.amount > 0

/obj/structure/component_workbench/bowyer/proc/stored_stave()
	for (var/obj/item/stack/material/S in contents)
		if (stave_material(S)) return S

/obj/structure/component_workbench/bowyer/proc/stored_bone()
	for (var/obj/item/stack/material/S in contents)
		if (is_bone(S)) return S

/obj/structure/component_workbench/bowyer/proc/stored_sinew()
	for (var/obj/item/stack/sinew/S in contents)
		if (S.type == /obj/item/stack/sinew && S.amount > 0) return S

// The string the next bow takes: a loaded catgut or yarn, else sinew.
/obj/structure/component_workbench/bowyer/proc/stored_string()
	for (var/obj/item/stack/S in contents)
		var/kind = bowyer_string_kind(S)
		if (kind && kind != "sinew" && S.amount > 0) return S
	return stored_sinew()

// Sinew the selected bow needs in all: its backing, plus one if it is also the string.
/obj/structure/component_workbench/bowyer/proc/sinew_needed(choice)
	var/list/R = bowyer_recipes()[choice]
	if (!R) return 0
	var/obj/item/stack/string = stored_string()
	return R["sinew"] + (bowyer_string_kind(string) == "sinew" ? 1 : 0)

/obj/structure/component_workbench/bowyer/recipe_manual_hint(mob/living/human/H, choice)
	var/list/R = bowyer_recipes()[choice]
	return R ? crafting_recipe_manual_hint(H, "[R["result"]]") : null

/obj/structure/component_workbench/bowyer/proc/recipe_research_allowed(mob/living/human/H, choice)
	var/list/R = bowyer_recipes()[choice]
	return R && crafting_recipe_allowed(H, "[R["result"]]")

/obj/structure/component_workbench/bowyer/proc/ready(choice)
	var/list/R = bowyer_recipes()[choice]
	if (!R) return FALSE
	var/obj/item/stack/material/stave = stored_stave()
	var/obj/item/stack/string = stored_string()
	if (!stave || !string || stave.amount < R["stave"]) return FALSE
	if (R["bone"])
		var/obj/item/stack/material/bone = stored_bone()
		if (!bone || bone.amount < R["bone"]) return FALSE
	var/sinew = sinew_needed(choice)
	if (sinew)
		var/obj/item/stack/sinew/S = stored_sinew()
		if (!S || S.amount < sinew) return FALSE
	return TRUE

/obj/structure/component_workbench/bowyer/insert(obj/item/I, mob/living/human/H)
	if (busy || !can_use(H) || QDELETED(I) || I.loc != H || !H.item_is_in_hands(I)) return FALSE
	if (stave_material(I))
		if (stored_stave()) return FALSE
	else if (is_bone(I))
		if (stored_bone()) return FALSE
	else if (bowyer_string_kind(I))
		for (var/obj/item/stack/S in contents)
			if (S.type == I.type) return FALSE
		if (bowyer_string_kind(I) != "sinew" && bowyer_string_kind(stored_string()) != "sinew" && stored_string()) return FALSE
	else
		return FALSE
	// No floor staging: stack Crossed hooks could merge away a loaded stack.
	return H.transfer_held_item_to(I, src) && I.loc == src

/obj/structure/component_workbench/bowyer/attackby(obj/item/I, mob/living/human/H)
	if (insert(I, H)) to_chat(H, "You load [I] onto [src].")
	else to_chat(H, "Hold logs, planks or bamboo for the stave, sinew, catgut or flax or hemp yarn for the string, or bones for a composite bow. The bench takes one stack of each, and one string besides sinew.")

// Pays for and makes one bow. No sleeps from validation to output.
/obj/structure/component_workbench/bowyer/proc/commit_bow(mob/living/human/H, choice, turf/site, datum/epoch)
	if (!busy || cancelled || assembler != H || !can_use(H) || loc != site || selected_tool != choice || epoch != persistence_admission_identity || !recipe_research_allowed(H, choice) || !ready(choice)) return null
	var/list/R = bowyer_recipes()[choice]
	var/obj/item/stack/material/stave = stored_stave()
	var/obj/item/stack/string = stored_string()
	var/stave_name = stave_material(stave)
	var/string_kind = bowyer_string_kind(string)
	var/sinew = sinew_needed(choice)
	var/obj/item/stack/material/bone = R["bone"] ? stored_bone() : null
	var/obj/item/stack/sinew/backing = sinew ? stored_sinew() : null
	stave.use(R["stave"])
	if (string_kind != "sinew")
		string.use(1)
	if (bone)
		bone.use(R["bone"])
	if (backing)
		backing.use(sinew)
	var/result_type = R["result"]
	// A failed early attempt (subject_prototypes.dm) spends the materials.
	if (trial_craft_ruined(H, "[result_type]")) return null
	note_craft_practice(H, "[result_type]")
	var/obj/item/weapon/gun/projectile/bow/B = new result_type(get_turf(src))
	B.bow_stave = stave_name
	B.bow_string = string_kind
	B.bow_backed = R["bone"] ? 1 : 0
	B.bow_draw = bowyer_draw(stave_name, string_kind, B.bow_backed)
	B.apply_bowyer_stats()
	apply_maker_quality(H, B) // crafting_quality.dm
	H.need_note_crafting() // needs_focus.dm
	return B

/obj/structure/component_workbench/bowyer/assemble(mob/living/human/H)
	if (busy || !can_use(H) || !recipe_research_allowed(H, selected_tool) || !ready(selected_tool)) return null
	var/choice = selected_tool
	var/turf/site = loc
	var/datum/epoch = persistence_admission_identity
	var/list/R = bowyer_recipes()[choice]
	busy = TRUE
	cancelled = FALSE
	assembler = H
	var/obj/item/weapon/gun/projectile/bow/B
	if (do_after(H, reference_build_time(H, "[R["result"]]", assembly_time + BOWYER_TICKS_PER_STAVE * R["stave"]), src))
		B = commit_bow(H, choice, site, epoch)
	busy = FALSE
	assembler = null
	cancelled = FALSE
	if (B) to_chat(H, "You finish \a [B] with a [bowyer_draw_word(B.bow_draw)] draw. It is beside [src].")
	return B

/obj/structure/component_workbench/bowyer/proc/recipe_status()
	var/list/R = bowyer_recipes()[selected_tool]
	var/obj/item/stack/material/stave = stored_stave()
	var/obj/item/stack/string = stored_string()
	var/obj/item/stack/material/bone = stored_bone()
	var/obj/item/stack/sinew/sinew = stored_sinew()
	var/needs = "[R["stave"]] stave and 1 string[R["bone"] ? ", [R["bone"]] bone and [R["sinew"]] sinew for the backing" : ""]"
	var/loaded = "[stave ? "[stave.amount] [stave_material(stave)]" : "no stave"], [string ? "[bowyer_string_kind(string)] string" : "no string"][bone ? ", [bone.amount] bone" : ""][sinew ? ", [sinew.amount] sinew" : ""]"
	var/draw = (stave && string) ? " Draw: [bowyer_draw_word(bowyer_draw(stave_material(stave), bowyer_string_kind(string), R["bone"] > 0))]." : ""
	return "[selected_tool]: [needs]. Loaded: [loaded].[draw] [ready(selected_tool) ? "Ready" : "Not ready"]. [busy ? "Working" : "Idle"]. Retrieve returns stored items and cancels work."

/obj/structure/component_workbench/bowyer/attack_hand(mob/living/human/H)
	if (!can_use(H)) return
	var/list/options = list("Status", "Retrieve / cancel")
	if (!busy) options += "Select recipe"
	if (!busy && ready(selected_tool)) options += "Make bow"
	var/action = bench_action(H, recipe_status(), options)
	if (QDELETED(src) || QDELETED(H) || !can_use(H)) return
	switch (action)
		if ("Retrieve / cancel") retrieve(H)
		if ("Status") to_chat(H, recipe_status())
		if ("Select recipe") recipe_prompt(H)
		if ("Make bow") assemble(H)

#undef BOWYER_TICKS_PER_STAVE
#undef BOWYER_MIN_DRAW
#undef BOWYER_MAX_DRAW
#undef BOWYER_BACKING_DRAW
