// Sets of rules a host can start from, and the page that tells whoever joins
// which rules this world has.

/// Returns the sets of rules: name -> list(words, settings that differ from the usual).
/proc/outbreak_presets()
	var/static/list/presets = list(
		"The usual" = list("Slow and fast dead, scarce goods, and mains that fail within weeks.", list()),
		"First week" = list("Fewer dead, more to find, and power and water that last. For learning the ropes.", list(
			"speed" = "shamblers", "strength" = "weak", "numbers" = 0.4, "growth" = 1, "returning" = 0, "loot" = 2, "mains" = "lasting", "infection" = "bites only", "infection_days" = 5, "memory" = "short")),
		"Settlers" = list("Few of the dead, and none come back once they are put down. For building, farming and trade.", list(
			"speed" = "shamblers", "numbers" = 0.25, "growth" = 1, "returning" = 0, "infection" = "nothing", "events" = "no", "fighting" = "no")),
		"Lean years" = list("Little is left to find, the mains are off, and more of the dead come every week.", list(
			"loot" = 0.4, "mains" = "off", "numbers" = 1.3, "growth" = 2.5, "returning" = 0.2)),
		"Runners" = list("Fewer of the dead, but every one of them runs.", list(
			"speed" = "sprinters", "numbers" = 0.5, "toughness" = "fragile", "sight" = "poor")),
		"No hope" = list("Tough, sharp and many. Everyone who dies gets up again.", list(
			"speed" = "fast shamblers", "strength" = "superhuman", "toughness" = "tough", "sight" = "eagle", "hearing" = "pinpoint", "memory" = "long", "infection" = "everyone", "infection_days" = 2, "numbers" = 2, "growth" = 2, "loot" = 0.6, "mains" = "early")))
	return presets

/// Sets every setting to what preset name says, and the rest to the usual. Returns TRUE when there is such a set.
/datum/outbreak_settings/proc/use_preset(name)
	var/list/preset = outbreak_presets()[name]
	if (!preset)
		return FALSE
	for (var/setting in choices())
		set_to(setting, (setting in preset[2]) ? preset[2][setting] : initial(vars[setting]))
	return TRUE

/// Returns the name of the set of rules in force, or null when the host mixed their own.
/datum/outbreak_settings/proc/preset()
	for (var/name in outbreak_presets())
		var/list/changed = outbreak_presets()[name][2]
		. = name
		for (var/setting in choices())
			if (vars[setting] != ((setting in changed) ? changed[setting] : initial(vars[setting])))
				. = null
				break
		if (.)
			return

/// Returns the rules as rows for a panel, those that differ from the usual marked.
/datum/outbreak_settings/proc/rows()
	. = list()
	var/list/choices = choices()
	for (var/setting in choices)
		. += list(panel_row(choices[setting][1], "[vars[setting]]", vars[setting] == initial(vars[setting]) ? null : "progress"))

/// Returns the sections of the page about this world's rules.
/datum/outbreak/proc/rules_page()
	var/name = settings.preset()
	var/list/notes = list(name ? outbreak_presets()[name][1] : "The host has mixed their own rules.")
	notes += settings.fighting == "yes" ? "Survivors can hurt each other here." : "Survivors cannot hurt each other here."
	if (settings.fighting != "yes" && settings.wars == "yes")
		notes += "Only a declared fight over a safehouse is an exception."
	if (scenario)
		notes += "You have one life. [scenario.goal_words()]"
		return list(panel_section(scenario.name, notes, settings.rows()))
	notes += "The world goes on while you are away. Your character leaves a minute after you log out and comes back where you left them."
	return list(panel_section(name || "Own rules", notes, settings.rows()))
