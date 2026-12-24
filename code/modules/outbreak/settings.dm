// What the host may choose about an Outbreak world. Kept in the world's record
// and changed in play from Admin > Outbreak Settings.

/datum/outbreak_settings
	should_save = FALSE
	/// How fast the dead come: "shamblers", "fast shamblers", "sprinters" or "mixed" (shamblers of both kinds).
	var/speed = "mixed"
	/// How hard they hit people and doors: "weak", "normal" or "superhuman".
	var/strength = "normal"
	/// What it takes to put one down: "fragile", "normal" or "tough".
	var/toughness = "normal"
	/// How long they look for someone they lost sight of: "none", "short", "normal" or "long".
	var/memory = "normal"
	/// How far they see: "poor", "normal" or "eagle".
	var/sight = "normal"
	/// How well they hear: "poor", "normal" or "pinpoint".
	var/hearing = "normal"
	/// What infects: "bites and wounds", "bites only", "everyone" (all who die rise) or "nothing".
	var/infection = "bites and wounds"
	/// Game days from an infected wound to death, or 0 for never.
	var/infection_days = 3
	/// How many of the dead there are, as a share of the usual.
	var/numbers = 1
	/// How much is left to find, as a share of the usual.
	var/loot = 1
	/// When power and water stop: "usual", "early", "off" from the start or "lasting".
	var/mains = "usual"
	/// How many times as many of the dead there are after four weeks.
	var/growth = 1.5
	/// Share of the dead who were killed that wander back in a game day where nobody goes.
	var/returning = 0.1
	/// Whether aircraft, shots and screams stir up the county: "yes" or "no".
	var/events = "yes"
	/// Whether people grow tired and have to sleep: "yes" or "no".
	var/sleep = "yes"
	/// Whether survivors can hurt each other: "yes" or "no".
	var/fighting = "yes"
	/// Whether the people of one safehouse can declare a fight for another: "yes" or "no".
	var/wars = "no"
	/// Whether music follows the danger: "yes" or "no".
	var/music = "yes"

/// Returns every setting a host may change as name -> list(what it is called, choices); choices is null for a number.
/datum/outbreak_settings/proc/choices()
	return list(
		"speed" = list("Speed of the dead", list("shamblers", "fast shamblers", "mixed", "sprinters")),
		"strength" = list("Strength of the dead", list("weak", "normal", "superhuman")),
		"toughness" = list("Toughness of the dead", list("fragile", "normal", "tough")),
		"memory" = list("How long the dead remember", list("none", "short", "normal", "long")),
		"sight" = list("Sight of the dead", list("poor", "normal", "eagle")),
		"hearing" = list("Hearing of the dead", list("poor", "normal", "pinpoint")),
		"infection" = list("What infects", list("bites and wounds", "bites only", "everyone", "nothing")),
		"infection_days" = list("Game days an infection takes to kill (0 for never)", null, 0, 30),
		"numbers" = list("How many dead (1 is the usual)", null, 0, 5),
		"growth" = list("How many times as many dead after 28 game days", null, 0, 5),
		"returning" = list("Share of the killed who are replaced each game day where nobody goes (0 for never)", null, 0, 1),
		"mains" = list("When power and water stop", list("usual", "early", "off", "lasting")),
		"events" = list("Aircraft and far noises stir up the dead", list("yes", "no")),
		"loot" = list("How much is left to find (1 is the usual)", null, 0.1, 4),
		"sleep" = list("People need sleep", list("yes", "no")),
		"fighting" = list("Survivors can hurt each other", list("yes", "no")),
		"wars" = list("Safehouses can be fought over", list("no", "yes")),
		"music" = list("Music follows the danger", list("yes", "no")))

/// Sets name to value when that is one of its choices. Returns TRUE when it was set.
/datum/outbreak_settings/proc/set_to(name, value)
	var/list/choice = choices()[name]
	if (!choice)
		return FALSE
	if (choice[2])
		if (!(value in choice[2]))
			return FALSE
	else if (!isnum(value) || value < choice[3] || value > choice[4])
		return FALSE
	vars[name] = value
	return TRUE

/// Returns the settings as name -> value, for the world's record.
/datum/outbreak_settings/proc/record()
	. = list()
	for (var/name in choices())
		.[name] = vars[name]

/// Takes the settings of a record. Whatever it does not hold, or holds wrongly, stays as it is.
/datum/outbreak_settings/proc/read(list/record)
	for (var/name in record)
		set_to(name, record[name])

/client/proc/outbreak_settings()
	set name = "Outbreak Settings"
	set category = "Admin"
	set desc = "Change the rules of this Outbreak world."

	if (!check_rights(R_ADMIN))
		return
	var/datum/outbreak/O = outbreak()
	if (!O)
		to_chat(src, SPAN_WARNING("This is not an Outbreak world."))
		return
	var/list/names = list("Start from a set of rules: [O.settings.preset() || "own rules"]" = "preset")
	var/list/choices = O.settings.choices()
	for (var/name in choices)
		names["[choices[name][1]]: [O.settings.vars[name]]"] = name
	var/picked = player_input(src, "Which setting do you want to change?", "Outbreak Settings", null, "anything", names, TRUE)
	var/name = names[picked]
	if (!name)
		return
	if (name == "preset")
		var/list/sets = list()
		for (var/set_name in outbreak_presets())
			sets["[set_name]: [outbreak_presets()[set_name][1]]"] = set_name
		var/chosen = sets[player_input(src, "Which rules? They replace every setting.", "Outbreak Settings", null, "anything", sets, TRUE)]
		if (!chosen || !O.settings.use_preset(chosen))
			return
		O.write_world()
		log_admin("[key_name(src)] set the Outbreak rules to [chosen].")
		message_admins("[key_name_admin(src)] set the Outbreak rules to \"[chosen]\".")
		return
	var/list/choice = choices[name]
	var/value
	if (choice[2])
		value = player_input(src, choice[1], "Outbreak Settings", O.settings.vars[name], "anything", choice[2], TRUE)
	else
		value = player_input(src, choice[1], "Outbreak Settings", O.settings.vars[name], "num", null, TRUE)
	if (isnull(value) || !O.settings.set_to(name, value))
		return
	O.write_world()
	log_admin("[key_name(src)] set the Outbreak setting [name] to [value].")
	message_admins("[key_name_admin(src)] set the Outbreak setting \"[choice[1]]\" to [value].")
