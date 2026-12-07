// Attack styles (Val 2026-12-06, armour matchups plan). A weapon that can
// strike more than one way lets its wielder pick the blow that suits the
// armour in front of them: swing (cut), thrust (pierce) or bash (blunt).
// - Swords cycle slash, stab and bash in hand (swords.dm); bayonets slash and
//   stab; halberds and naginatas switch with "Change attack style".
// - A thrust costs 15% of the blow's force and a bash 30%, so the swing stays
//   the right choice against light armour.
// - The Measured combat stance picks the style for you from the armour on the
//   zone it aims at (combat_stance.dm); Manual always keeps your choice.

#define STYLE_THRUST_FORCE 0.85
#define STYLE_BASH_FORCE 0.7

/// The styles this weapon can strike with, or null when it has only one.
/obj/proc/attack_style_options()
	return null

/// The style this weapon is set to, or null.
/obj/proc/current_attack_style()
	if (!attack_style_options())
		return null
	return ("atk_mode" in vars) ? vars["atk_mode"] : null

/// The hit kind the chosen style forces, or null to use the weapon's own.
/obj/proc/attack_style_hit_kind()
	switch (current_attack_style())
		if (STAB)
			return HIT_PIERCE
		if (BASH)
			return HIT_BLUNT
	return null

/// The share of a blow's force this style keeps.
/obj/item/proc/attack_style_force_factor()
	switch (current_attack_style())
		if (STAB)
			return STYLE_THRUST_FORCE
		if (BASH)
			return STYLE_BASH_FORCE
	return 1

/proc/attack_style_name(style)
	switch (style)
		if (SLASH)
			return "swing"
		if (STAB)
			return "thrust"
		if (BASH)
			return "bash"
	return "strike"

/// Sets the style and the flags, verbs and sound that go with it.
/obj/item/proc/apply_attack_style(style, mob/user)
	if (!(style in attack_style_options()) || !("atk_mode" in vars))
		return FALSE
	vars["atk_mode"] = style
	switch (style)
		if (SLASH)
			edge = TRUE
			sharp = TRUE
			attack_verb = list("slashed", "hacked")
			hitsound = "slash_sound"
		if (STAB)
			edge = FALSE
			sharp = TRUE
			attack_verb = list("stabbed", "thrust at")
			hitsound = "stab_sound"
		if (BASH)
			edge = FALSE
			sharp = FALSE
			attack_verb = list("bashed", "smacked")
			hitsound = "swing_hit"
	if (user)
		to_chat(user, SPAN_NOTICE("You will now [attack_style_name(style)]."))
	return TRUE

/// Measured stance: pick the style that gets the most force past the armour on zone.
/obj/item/proc/measured_attack_style(mob/user, mob/living/human/target, zone)
	var/list/options = attack_style_options()
	if (!options || !istype(target))
		return FALSE
	var/current = current_attack_style()
	var/best = current
	var/best_score = -1
	for (var/style in options)
		var/kind = style == STAB ? HIT_PIERCE : (style == BASH ? HIT_BLUNT : HIT_CUT)
		var/factor = style == STAB ? STYLE_THRUST_FORCE : (style == BASH ? STYLE_BASH_FORCE : 1)
		var/armour = target.getarmor(zone, kind)
		var/score = factor * max(0, 100 - armour)
		// Ties keep the current style, so the stance does not flicker.
		if (score > best_score || (score == best_score && style == current))
			best = style
			best_score = score
	if (best == current)
		return FALSE
	apply_attack_style(best, null)
	if (user)
		to_chat(user, SPAN_NOTICE("Against [target]'s armour you shift to a [attack_style_name(best)]."))
	return TRUE

/// Examine: which styles a weapon has and the one it is set to.
/obj/item/proc/attack_style_examine(mob/user)
	var/list/options = attack_style_options()
	if (!options)
		return
	var/list/names = list()
	for (var/style in options)
		names += attack_style_name(style)
	to_chat(user, SPAN_NOTICE("Attack styles: [english_list(names)]. Set to [attack_style_name(current_attack_style())]. A thrust pierces for 15% less force, a bash bludgeons for 30% less."))

/obj/item/weapon/material/sword/attack_style_options()
	return list(SLASH, STAB, BASH)
/obj/item/weapon/attachment/bayonet/attack_style_options()
	return list(SLASH, STAB)
/obj/item/weapon/attachment/bayonet/flag/attack_style_options()
	return null

// Polearms with a blade and a point: swing, thrust or bash with the haft.
/obj/item/weapon/material/spear/halberd
	var/atk_mode = SLASH
/obj/item/weapon/material/spear/halberd/attack_style_options()
	return list(SLASH, STAB, BASH)
/obj/item/weapon/material/spear/naginata
	var/atk_mode = SLASH
/obj/item/weapon/material/spear/naginata/attack_style_options()
	return list(SLASH, STAB, BASH)

/// Moves to the next style this weapon has.
/obj/item/proc/cycle_attack_style(mob/user)
	var/list/options = attack_style_options()
	if (!options || !user || user.stat || user.restrained())
		return FALSE
	var/index = options.Find(current_attack_style())
	return apply_attack_style(options[(index % options.len) + 1], user)

/obj/item/weapon/material/spear/halberd/verb/change_attack_style()
	set name = "Change attack style"
	set category = null
	set src in usr
	cycle_attack_style(usr)
/obj/item/weapon/material/spear/naginata/verb/change_attack_style()
	set name = "Change attack style"
	set category = null
	set src in usr
	cycle_attack_style(usr)

#undef STYLE_THRUST_FORCE
#undef STYLE_BASH_FORCE
