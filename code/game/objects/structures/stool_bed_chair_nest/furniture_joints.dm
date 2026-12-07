// Furniture joints: pegged furniture wears at its joints, not as one block.
//
// A bed, chair or table made by joinery (config/crafting/furniture_joinery.json,
// any entry whose component is a dowel set) holds together with wooden pegs.
// Use works them loose: lying down, sitting, climbing onto a table, being
// shoved onto one, a nearby blast. Worn-out joints give way at the part that
// was added last, and the rest stays:
//  - a chair built on a stool (spec "base_type") loses its back and is a stool again;
//  - a table's top comes off its frame, which can take a new top;
//  - a bed is too loose to lie on until it is re-pegged.
// A dowel set used on the piece re-pegs it: one set, a few seconds, the joints
// are sound again, and a skilled joiner's pegs last longer
// (crafting_skill_factor, crafting_quality.dm). Furniture that was never
// re-pegged or worn counts as standard sound joints (joint_condition null).

#define FURNITURE_SIT_WEAR 0.002
#define FURNITURE_CLIMB_WEAR 0.02
#define FURNITURE_SHOVE_WEAR 0.02
#define FURNITURE_REPEG_TIME 30

/obj/structure/var/joint_condition // null = sound, standard joints; otherwise 0..1
/obj/structure/var/joint_life // null = 1; how long its pegs last (joiner's skill)

/// Every joinery spec, keyed by recipe title (furniture_joinery.dm loads it).
/proc/furniture_joinery_all_specs()
	if (!furniture_joinery_specs)
		furniture_joinery_specs = fexists("config/crafting/furniture_joinery.json") ? json_decode(file2text("config/crafting/furniture_joinery.json")) : null
	return furniture_joinery_specs

/// The pegged joinery spec that builds exactly this type, or null.
/proc/furniture_joint_spec(path)
	var/list/specs = furniture_joinery_all_specs()
	if (!islist(specs))
		return null
	var/key = "[path]"
	for (var/title in specs)
		var/list/spec = specs[title]
		if (islist(spec) && spec["result_type"] == key && spec["component_type"] == "/obj/item/stack/wooden_dowels")
			return spec
	return null

/// TRUE when S is a bed, chair or table held together by pegs.
/proc/furniture_has_joints(obj/structure/S)
	if (!istype(S) || !(istype(S, /obj/structure/bed) || istype(S, /obj/structure/table)))
		return FALSE
	return furniture_joint_spec(S.type) ? TRUE : FALSE

/// How sound S's joints are, 0..1.
/proc/furniture_joints(obj/structure/S)
	return isnull(S.joint_condition) ? 1 : S.joint_condition

/// Works S's joints looser by amount, less for a skilled joiner's pegs.
/proc/furniture_joint_wear(obj/structure/S, amount)
	if (!istype(S) || !furniture_has_joints(S) || amount <= 0)
		return
	var/life = isnum(S.joint_life) && S.joint_life > 0 ? S.joint_life : 1
	S.joint_condition = max(0, round(furniture_joints(S) - amount / life, 0.0001))

/// Hook from /obj/proc/user_buckle_mob: someone sat or lay down on S.
/proc/furniture_sat_on(obj/O)
	furniture_joint_wear(O, FURNITURE_SIT_WEAR)

/// Hook from /obj/structure/table/do_climb: someone climbed onto T.
/proc/furniture_climbed(obj/structure/table/T)
	furniture_joint_wear(T, FURNITURE_CLIMB_WEAR)

/// Hook from /obj/structure/table/tablepush: someone was shoved onto T.
/proc/furniture_shoved(obj/structure/table/T)
	furniture_joint_wear(T, FURNITURE_SHOVE_WEAR)

/// TRUE when S's joints have worked loose.
/proc/furniture_joints_failed(obj/structure/S)
	return furniture_has_joints(S) && furniture_joints(S) <= 0

/// Hook from stack crafting and the joiner's bench: H pegged S together.
/proc/furniture_joints_crafted(mob/living/human/H, obj/structure/S)
	if (!istype(H) || !furniture_has_joints(S))
		return
	S.joint_condition = null
	S.joint_life = crafting_skill_factor(H)

/// Puts back the piece a furniture spec was built on (the stool under a chair)
/// at S's tile. Returns it, or null when S was not built on one.
/proc/furniture_drop_base(obj/structure/S)
	var/list/spec = furniture_joint_spec(S.type)
	var/base_path = spec ? text2path(spec["base_type"]) : null
	if (!base_path)
		return null
	if (ispath(base_path, /obj/item))
		return new base_path(get_turf(S), "wood")
	return new base_path(get_turf(S))

/// The last-added part of S gives way. A chair built on a stool drops its back
/// and leaves the stool; a table's top comes off its frame. Returns TRUE when S
/// came apart this way (S is deleted), FALSE when nothing gives but the whole.
/proc/furniture_shed_part(obj/structure/S)
	if (!furniture_has_joints(S))
		return FALSE
	var/turf/T = get_turf(S)
	if (istype(S, /obj/structure/table))
		var/obj/structure/table/table = S
		if (!table.frame)
			return FALSE
		S.visible_message(SPAN_WARNING("The top of \the [S] comes away from its frame."))
		new table.frame(T)
		if (table.buildstack)
			for (var/i = 1, i <= table.buildstackamount, i++)
				new table.buildstack(T)
		qdel(S)
		return TRUE
	var/obj/base = furniture_drop_base(S)
	if (!base)
		return FALSE
	S.visible_message(SPAN_WARNING("The back of \the [S] breaks away, leaving \a [base]."))
	S.unbuckle_mob()
	qdel(S)
	return TRUE

/// Hook from /obj/proc/user_buckle_mob before M is buckled in: worn-out joints
/// give way. Returns TRUE when M should not be buckled.
/proc/furniture_joint_buckle_refusal(obj/O, mob/user)
	var/obj/structure/S = O
	if (!istype(S) || !furniture_joints_failed(S))
		return FALSE
	if (furniture_shed_part(S))
		return TRUE
	to_chat(user, SPAN_WARNING("\The [S] creaks and sags: its joints have worked loose. Re-peg it with a dowel set."))
	return TRUE

/// Hook from /obj/structure/table/do_climb: a table whose joints have worked
/// loose sheds its top under the climber. Returns TRUE when the climb is over.
/proc/furniture_joint_climb_refusal(obj/structure/table/T, mob/living/user)
	if (!furniture_joints_failed(T))
		return FALSE
	if (furniture_shed_part(T) && istype(user))
		user.Weaken(2)
	return TRUE

/// Hook from /obj/structure/bed/ex_act where a blast would destroy B: a chair
/// built on a stool loses only its back. Returns TRUE when B came apart that way.
/proc/furniture_blast_shed(obj/structure/bed/B)
	return furniture_shed_part(B)

/// Click hook (machine_click_maintain): a dowel set used on pegged furniture
/// with loose joints re-pegs it. Returns TRUE when the click was used.
/proc/furniture_repeg(obj/item/stack/wooden_dowels/D, obj/structure/S, mob/living/human/H)
	if (!istype(D) || !istype(H) || !furniture_has_joints(S) || H.a_intent == I_HARM)
		return FALSE
	if (furniture_joints(S) >= 1)
		to_chat(H, SPAN_NOTICE("\The [S]'s joints are sound."))
		return TRUE
	to_chat(H, SPAN_NOTICE("You knock fresh pegs into \the [S]'s joints."))
	if (!do_after(H, FURNITURE_REPEG_TIME, S) || QDELETED(S) || QDELETED(D) || !D.can_use(1) || !H.item_is_in_hands(D))
		return TRUE
	D.use(1)
	S.joint_condition = null
	S.joint_life = crafting_skill_factor(H)
	to_chat(H, SPAN_NOTICE("\The [S] is solid again."))
	return TRUE

/// Examine line for pegged furniture whose joints have started to give.
/proc/furniture_examine_joints(obj/structure/S, mob/user)
	if (!istype(S) || isnull(S.joint_condition) || !furniture_has_joints(S))
		return
	var/joints = furniture_joints(S)
	if (joints <= 0)
		to_chat(user, SPAN_WARNING("Its joints have worked loose. A dowel set would re-peg them."))
	else if (joints < 0.25)
		to_chat(user, SPAN_WARNING("Its joints are loose and creak ([round(joints * 100)]%)."))
	else if (joints < 1)
		to_chat(user, SPAN_NOTICE("Its joints: [round(joints * 100)]%."))

#undef FURNITURE_SIT_WEAR
#undef FURNITURE_CLIMB_WEAR
#undef FURNITURE_SHOVE_WEAR
#undef FURNITURE_REPEG_TIME
