// Choosing a martial school in Character Setup (martial arts plan, Val
// 2026-11-21). A new character can be born already following one school, as
// a Novice with no points, so they start training it from their first day.
// It is the same as picking the school in play except that it needs no
// research: the character learned the basics before they arrived. It gives
// nothing a Novice of that school does not have, so it is open to everyone.
//
// A school only opens in its own era or later. A school above the land's era
// when the character is born is not taken; they start with none. Nothing is
// locked: the new character can leave the school at once, but picking another
// in play needs its research as usual (martial_schools.dm).

// Not saved: the school picked in Character Setup, used once at birth.
/mob/living/human/var/tmp/martial_school_wish = null

/// Returns the era number a martial school becomes known in, or null for an unknown school_id.
/proc/martial_school_era(school_id)
	var/list/S = martial_schools[school_id]
	return islist(S) ? S[2] : null

// The era a new character is born into here.
/// Returns the current map's ordinal age, or 0 when there is no map.
/proc/martial_setup_era()
	return map ? map.ordinal_age : 0

/// Returns TRUE when the school is already known in the current era, so a new character may start in it.
/proc/martial_school_open_at_birth(school_id)
	var/era = martial_school_era(school_id)
	return isnum(era) && era <= martial_setup_era()

// Called once for a new body (new_player.dm). A character restored from a
// save, or one that already has a school, keeps what it has.
/// Applies the martial school chosen in setup to a new character. Returns FALSE when nothing was applied.
/mob/living/human/proc/apply_martial_school_wish()
	var/wish = martial_school_wish
	martial_school_wish = null
	if (!wish || persistence_restored || martial_school || (islist(martial_progress) && martial_progress.len))
		return FALSE
	if (!(wish in martial_schools))
		return FALSE
	if (!martial_school_open_at_birth(wish))
		add_note("Martial school", "[martial_school_name(wish)] is not yet known in the [ordinal_age_name(martial_setup_era())], so you were born following no school.")
		return FALSE
	set_martial_school(wish)
	// A new character can change their mind straight away.
	martial_school_lock = 0
	add_note("Martial school", "You follow <b>[martial_school_name(wish)]</b> as a Novice. Train with Practise martial forms, the school's gear and by fighting.")
	return TRUE

// "none" or a school id.
/// Returns TRUE when value is "none" or the id of a known martial school.
/proc/martial_setup_choice_valid(value)
	return value == "none" || (istext(value) && (value in martial_schools))

/// Stores the chosen martial school in the preferences if the value is valid.
/datum/preferences/proc/setup_martial_school(value)
	if (!martial_setup_choice_valid(value))
		return
	martial_school = value

/// Builds the list of data shown in the martial school setup window for user.
/datum/preferences/proc/martial_setup_data(mob/user)
	var/list/data = list()
	data["choice"] = martial_setup_choice_valid(martial_school) ? martial_school : "none"
	var/era = martial_setup_era()
	data["era"] = ordinal_age_name(era)
	var/mob/living/human/H = user
	if (istype(H) && H.stat != DEAD && H.martial_school)
		data["current"] = H.martial_school
		data["current_text"] = H.martial_status_text()
	var/list/schools = list()
	for (var/school_id in martial_schools)
		var/list/S = martial_schools[school_id]
		var/list/moves = martial_school_moves(school_id)
		var/style = "Striking and grappling"
		var/family = martial_school_weapon(school_id)
		if (family)
			style = "Weapon: [martial_weapon_family_name(family)]"
		else if (islist(moves))
			if (moves[1] >= 0.75 && moves[2] < 0.5)
				style = "Striking"
			else if (moves[2] >= 0.75 && moves[1] < 0.5)
				style = "Grappling"
		schools += list(list("id" = school_id, "name" = S[1], "era" = ordinal_age_name(S[2]), "open" = S[2] <= era ? 1 : 0, "style" = style, "desc" = S[4]))
	data["schools"] = schools
	return data
