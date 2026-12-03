// First-join choices (chat feedback, 2026-11-17): the first time an account
// plays a character it is asked three quick questions - how movement should
// feel, where the name under the mouse is shown, and which HUD style to use -
// before the tutorial starts. Players from before this see it once too, with
// their current choices preselected. Cancelling a question keeps the current
// choice. Everything asked here can be changed later in Settings.

/datum/preferences
	var/first_choices_done = FALSE

/client/var/tmp/first_choices_open = FALSE

var/global/list/first_choice_movement = list(
	"A quick tap moves one whole tile (recommended)" = TRUE,
	"I stop exactly where I let go of the key" = FALSE)

var/global/list/first_choice_hover = list(
	"Next to the mouse pointer" = 1,
	"In a line at the bottom of the screen" = 2,
	"Hidden" = 0)

// HUD style label => its all_ui_styles name.
var/global/list/first_choice_hud = list(
	"Console (the standard HUD)" = "ConsoleStyle",
	"1713 (the classic HUD)" = "1713Style",
	"New" = "NewStyle",
	"Lite Web" = "LiteWebStyle",
	"FoF" = "FoFStyle")

// The label in choices whose value is current, or the first label.
/// Returns the label in choices whose value equals current, or the first label.
/proc/first_choice_current(list/choices, current)
	for (var/label in choices)
		if (choices[label] == current)
			return label
	return choices[1]

/// Returns TRUE when this client should be asked the first-time choices for human H.
/client/proc/first_choices_due(mob/living/human/H)
	return prefs && !prefs.first_choices_done && !first_choices_open && istype(H) && !istype(H, /mob/living/human/practice)

/// Switches this client to the UI style. Returns TRUE when it changed.
/client/proc/set_ui_style(style)
	if (!prefs || !(style in all_ui_styles) || style == prefs.UI_style)
		return FALSE
	prefs.UI_style = style
	var/datum/hud/currhud = global.HUDdatums[style]
	if (currhud)
		prefs.UI_file = currhud.icon
	prefs.save_preferences()
	if (ishuman(mob))
		var/mob/living/human/H = mob
		H.regenerate_icons()
	return TRUE

/// Picks a preference label and marks the player's current value, or the specified default.
/proc/pick_preference_choice(mob/user, message, title, list/choices, current, default_label)
	var/list/rows = list()
	for (var/label in choices)
		rows += list(picker_option(label))
	var/marked = first_choice_current(choices, current)
	if (default_label && choices[marked] != current)
		marked = default_label
	return pick_option(user, message, title, rows, marked)

/// Checks whether a waiting preference choice still belongs to this character and account.
/client/proc/preference_choice_current(mob/user, datum/preferences/owner)
	return user && mob == user && user.client == src && prefs == owner

// Asks the three questions when they are due, then starts the tutorial.
/// Asks a new player the first-time choices on login, once.
/client/proc/first_choices_login(mob/living/human/H)
	set waitfor = FALSE
	if (first_choices_open)
		return
	if (first_choices_due(H))
		var/datum/preferences/owner = prefs
		first_choices_open = TRUE
		var/completed = ask_first_choices(H, owner)
		first_choices_open = FALSE
		if (completed && prefs == owner && mob == H && H?.client == src)
			owner.first_choices_done = TRUE
			owner.save_preferences()
			to_chat(src, SPAN_NOTICE("You can change these at any time in Settings, under Controls and HUD."))
	if (ishuman(mob))
		tutorial_login(mob)

/// Asks the three first-time questions and applies answers to the same character session.
/client/proc/ask_first_choices(mob/living/human/H, datum/preferences/owner)
	var/movement = owner.tap_step ? TRUE : FALSE
	var/pick = pick_preference_choice(H, "(1 of 3) How should movement feel?", "Movement", first_choice_movement, movement)
	if (mob != H || H?.client != src || prefs != owner)
		return FALSE
	if ((pick in first_choice_movement) && movement == (owner.tap_step ? TRUE : FALSE) && first_choice_movement[pick] != movement)
		set_tap_step(first_choice_movement[pick])

	var/hover = hover_text_mode()
	pick = pick_preference_choice(H, "(2 of 3) Where should the name of the thing under your mouse be shown?", "Hover text", first_choice_hover, hover)
	if (mob != H || H?.client != src || prefs != owner)
		return FALSE
	if ((pick in first_choice_hover) && hover == hover_text_mode() && first_choice_hover[pick] != hover)
		set_hover_text_mode(first_choice_hover[pick])

	var/style = owner.UI_style
	pick = pick_preference_choice(H, "(3 of 3) Which HUD style do you want?", "HUD style", first_choice_hud, style)
	if (mob != H || H?.client != src || prefs != owner)
		return FALSE
	if ((pick in first_choice_hud) && style == owner.UI_style)
		set_ui_style(first_choice_hud[pick])
	return TRUE
