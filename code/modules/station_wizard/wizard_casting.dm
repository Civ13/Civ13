// ============================================================
// Casting (Station Crew Wizard)
// ------------------------------------------------------------
// A spell is a datum the wizard's role holds, with an action button on the
// wizard's body. Pressing the button checks what the spell needs (robe and
// hat, words, free hands, its rest), then lets the spell find its way
// (prepare(), which may ask something), speaks the words and does the work
// (effect()). Aimed spells put something in the wizard's hand instead, thrown
// by clicking a target (wizard_effects.dm).
//
// A new spell is a subtype of /datum/wizard_spell with an id: the spellbook
// (wizard_spellbook.dm) lists every one by its chapter.
// ============================================================

#define WIZARD_SPELL_LEVELS 3 // times a spell can be learnt
#define WIZARD_LEVEL_CUT 0.25 // share of a spell's rest each further level takes off

/datum/wizard_spell
	var/id = null
	var/name = "Spell"
	var/desc = ""
	var/chapter = WIZARD_CHAPTER_HELP
	// Spellbook points, for each level.
	var/cost = 1
	var/icon_state = "blink"
	// Rest between two castings, in deciseconds, at the first level.
	var/rest = 10 SECONDS
	var/level = 1
	// Spoken aloud. A spell without words can be cast by someone who cannot speak.
	var/words = null
	// Both the wizard's robe and hat must be worn.
	var/needs_robe = TRUE
	var/sound = null
	var/datum/antagonist/wizard/wizard = null
	var/datum/action/wizard_spell/button = null
	var/tmp/ready_at = 0

/datum/wizard_spell/persistence_runtime_var(key)
	return key == "ready_at" || ..()

/datum/wizard_spell/Destroy()
	if (button)
		QDEL_NULL(button)
	wizard = null
	return ..()

/// The rest between two castings, at this spell's level unless another is given.
/datum/wizard_spell/proc/rest_time(at_level = level)
	return rest * (1 - WIZARD_LEVEL_CUT * (at_level - 1))

/// TRUE when the spell can be learnt once more.
/datum/wizard_spell/proc/can_learn_more()
	return level < WIZARD_SPELL_LEVELS

/// Seconds until the spell can be cast again.
/datum/wizard_spell/proc/seconds_left()
	return max(0, ceil((ready_at - world.time) / 10))

/// Why H cannot cast this spell now, or null.
/datum/wizard_spell/proc/refusal(mob/living/human/H)
	if (!istype(H) || H.stat || H.sleeping)
		return "You are in no state to cast."
	if (seconds_left())
		return "[name] needs [seconds_left()] more second\s of rest."
	if (!isturf(H.loc))
		return "You need room around you to cast."
	if (H.paralysis || H.stunned || H.weakened)
		return "You are too dazed to cast."
	if (H.restrained())
		return "You cannot make the signs with your hands bound."
	if (needs_robe && !wizard_robed(H))
		return "[name] needs your robe and hat."
	if (words && !wizard_can_speak(H))
		return "You cannot speak the words."
	return null

/// Finds what the spell needs before the words are spoken, and may ask the caster (so it may sleep). Returns TRUE to go on, FALSE to call it off with nothing spent.
/datum/wizard_spell/proc/prepare(mob/living/human/H)
	return TRUE

/// Does the spell's work.
/datum/wizard_spell/proc/effect(mob/living/human/H)
	return

/// Casts the spell for H: checks, prepares, speaks and does it. Returns TRUE when it was cast.
/datum/wizard_spell/proc/cast(mob/living/human/H)
	var/why = refusal(H)
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return FALSE
	if (!prepare(H) || QDELETED(src)) // they may give the spell back in the book while they choose
		return FALSE
	// The caster may have been caught, or have cast it, while they chose.
	why = refusal(H)
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return FALSE
	spend(H)
	effect(H)
	return TRUE

/// Speaks the words, plays the sound and starts the rest.
/datum/wizard_spell/proc/spend(mob/living/human/H)
	ready_at = world.time + rest_time()
	if (words)
		H.say(words)
	if (sound)
		playsound(get_turf(H), sound, 60, TRUE)
	log_game("[key_name(H)] cast [name] at ([H.x],[H.y],[H.z]) storey [storey_of(H)].")
	wizard?.spell_cast(src)

// ---------------------------------------------------------------- what spells need

/// TRUE when H wears a wizard's robe and hat.
/proc/wizard_robed(mob/living/human/H)
	return istype(H) && istype(H.wear_suit, /obj/item/clothing/suit/wizard_robe) && istype(H.head, /obj/item/clothing/head/wizard_hat)

/// TRUE when H can speak a spell's words: not gagged, choked or mute.
/proc/wizard_can_speak(mob/living/human/H)
	if (istype(H.wear_mask, /obj/item/clothing/mask/muzzle) || H.is_muzzled())
		return FALSE
	return !H.choked_by && !H.silent && !(H.sdisabilities & MUTE) && !H.find_trait("Mute")

// ---------------------------------------------------------------- buttons

/datum/action/wizard_spell
	name = "Spell"
	action_type = AB_SPELL
	button_icon = 'icons/mob/wizard_spells.dmi'
	background_icon_state = "bg"
	var/datum/wizard_spell/spell = null

/datum/action/wizard_spell/New(datum/wizard_spell/S)
	..()
	target = null
	qdel(button)
	button = new /obj/screen/movable/action_button/wizard_spell
	spell = S
	name = S?.name
	button.name = name
	button_icon_state = S?.icon_state

/datum/action/wizard_spell/Destroy()
	if (spell?.button == src)
		spell.button = null
	spell = null
	. = ..()
	button = null

/datum/action/wizard_spell/IsAvailable()
	return owner && spell && !spell.refusal(owner)

/datum/action/wizard_spell/Trigger()
	return spell?.cast(owner) // says why not

/datum/action/wizard_spell/UpdateName()
	var/seconds = spell ? spell.seconds_left() : 0
	return seconds ? "[name] ([seconds] s)" : name

/obj/screen/movable/action_button/wizard_spell
	maptext_width = 32
	maptext_height = 14
	maptext_y = 2

// Resting: greyed with the seconds left. Out of reach for now (no robe, no words): darkened.
/obj/screen/movable/action_button/wizard_spell/UpdateIcon()
	..()
	var/datum/action/wizard_spell/A = owner
	var/seconds = istype(A) && A.spell ? A.spell.seconds_left() : 0
	maptext = seconds ? "<span style='font-size:7pt;font-family:Arial;font-weight:bold;color:#ffffff;text-align:center;-dm-text-outline:1px #000000'>[seconds]</span>" : null
	if (seconds)
		color = list(0.3,0.3,0.3,0, 0.3,0.3,0.3,0, 0.3,0.3,0.3,0, 0,0,0,1)
	else if (A && !A.IsAvailable())
		color = "#6a6a7a"
	else
		color = null

#undef WIZARD_SPELL_LEVELS
#undef WIZARD_LEVEL_CUT
