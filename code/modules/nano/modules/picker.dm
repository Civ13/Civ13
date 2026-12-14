// Icon picker: the modern replacement for an input() list of choices. Every
// option is a row with a picture, a description and short detail chips, and a
// long list can be searched. pick_option() sleeps its caller like input() does
// but never holds the player's client in a Dream Seeker modal. A browser that
// cannot run the modern frontend, and an agent-controlled character, get the
// classic list through WWinput(). Never saved: a picker only lives for one call.

// How many new pictures one snapshot may send; the window asks for the rest.
#define PICKER_IMAGE_BATCH 48
#define PICKER_ROW_HEIGHT 84
#define PICKER_MAX_HEIGHT 680
// A picker with a side pane opens wide enough for the list and the pane.
#define PICKER_DETAIL_WIDTH 860
#define PICKER_DETAIL_HEIGHT 720

// Picture file names already sent to this client, by icon file and state.
/client/var/tmp/list/pick_icon_cache
// This client's open pickers by title, so asking again replaces the old window.
/client/var/tmp/list/open_pickers

// icon_source is a type path, an atom, list(icon file, icon state) or a
// picker_layers() stack. details is a list of short texts (time, cost, risk).
// disabled is the reason the option cannot be picked now, or null. value is
// returned instead of name when given. swatches is a list of "#rrggbb" colours.
/// Returns one option row for pick_option().
/proc/picker_option(name, desc, icon_source, list/details, disabled, value, list/swatches)
	return list("name" = "[name]", "desc" = desc, "icon" = icon_source, "details" = details, "disabled" = disabled, "value" = value, "swatches" = swatches)

// A picture drawn in the window from plain sprites stacked bottom to top, each
// list(icon file, icon state, "#rrggbb" tint or null). No icon is built here.
/// Returns a layered picture source for picker_option().
/proc/picker_layers(list/layers)
	return list("layers" = layers)

// A side pane for a picker whose choices need more than a row: clicking a row
// shows what detail_for() returns for it, and a button in the pane answers.
// detail_for() returns a list with any of: "views" (list of list("label",
// "sprites"), the sprites stacked bottom first, each list(icon, icon state,
// dir, "#rrggbb" tint or null, pixel x, pixel y)), "notes" and "chips" (lists of text),
// "groups" (list of list("title", "items"), each item list("name", "count",
// "icon" = list(icon file, icon state, "#rrggbb" tint or null))) and "confirm"
// (the button's text). Text is shown as text.
/datum/picker_details

/// Returns the side pane's contents for option as shown to user, or null.
/datum/picker_details/proc/detail_for(mob/user, list/option)
	return null

/// Returns TRUE when value is a plain "#rrggbb" colour.
/proc/picker_swatch_valid(value)
	if (!istext(value) || length(value) != 7 || copytext(value, 1, 2) != "#")
		return FALSE
	for (var/i in 2 to 7)
		if (!findtext("0123456789abcdef", lowertext(copytext(value, i, i + 1))))
			return FALSE
	return TRUE

// The option's own description, or the described type's or atom's.
/// Returns the description text shown for option O.
/proc/picker_option_desc(list/O)
	if (istext(O["desc"]))
		return O["desc"]
	var/source = O["icon"]
	if (ispath(source, /atom))
		var/atom/prototype = source
		return "[initial(prototype.desc)]"
	if (isatom(source))
		var/atom/A = source
		return "[A.desc]"
	return ""

// Sends the picture once per client. budget is list(pictures left, more waiting).
/// Returns the picture file name for source as sent to C, or "" when there is none.
/proc/picker_image(client/C, source, list/budget)
	if (!C || !source)
		return ""
	var/icon_file
	var/state
	if (ispath(source, /atom))
		var/atom/prototype = source
		icon_file = initial(prototype.icon)
		state = initial(prototype.icon_state)
	else if (isatom(source))
		var/atom/A = source
		icon_file = A.icon
		state = A.icon_state
	else if (islist(source) && length(source) >= 2)
		icon_file = source[1]
		state = source[2]
	var/key = "[icon_file]|[state]"
	// A picture built at run time has no file name to remember it by.
	if (!icon_file || !istext(state) || !length(state) || !length("[icon_file]"))
		return ""
	if (!islist(C.pick_icon_cache))
		C.pick_icon_cache = list()
	var/known = C.pick_icon_cache[key]
	if (known)
		return known
	if (budget[1] <= 0)
		budget[2] = TRUE
		return ""
	budget[1]--
	var/filename = "pick_[md5(key)].png"
	C << browse_rsc(icon(icon_file, state, SOUTH, 1), filename)
	C.pick_icon_cache[key] = filename
	return filename

// One facing of a sprite for a side pane's figure. An icon built at run time
// has no file name, so it is known by its contents.
/// Returns the picture file name for one facing of an icon state as sent to C, or "".
/proc/picker_facing_image(client/C, icon_file, state, dir, list/budget)
	if (!C || !icon_file || !istext(state))
		return ""
	var/named = "[icon_file]"
	var/key = "[length(named) ? named : md5(icon_file)]|[state]|[dir]"
	if (!islist(C.pick_icon_cache))
		C.pick_icon_cache = list()
	var/known = C.pick_icon_cache[key]
	if (known)
		return known
	if (budget[1] <= 0)
		budget[2] = TRUE
		return ""
	budget[1]--
	var/filename = "pick_[md5(key)].png"
	C << browse_rsc(icon(icon_file, state, dir, 1), filename)
	C.pick_icon_cache[key] = filename
	return filename

/// Returns TRUE when source is a picker_layers() stack.
/proc/picker_is_layered(source)
	return islist(source) && islist(source["layers"])

// Each layer's sprite goes through picker_image(), so it is sent once per client.
/// Returns the window's rows for a layered source: picture file name and tint.
/proc/picker_layer_rows(client/C, source, list/budget)
	var/list/rows = list()
	if (!picker_is_layered(source))
		return rows
	for (var/list/layer in source["layers"])
		if (length(layer) < 2)
			continue
		var/tint = length(layer) >= 3 ? layer[3] : null
		rows += list(list(
			"image" = picker_image(C, list(layer[1], layer[2]), budget),
			"tint" = picker_swatch_valid(tint) ? lowertext(tint) : ""))
	return rows

/datum/nano_module/prompt/picker
	name = "Picker"
	var/list/options
	// 1-based index of the option marked as the usual choice, or 0.
	var/default_index = 0
	// The side pane's source, or null for a plain picker, and the row it shows.
	var/datum/picker_details/details
	var/shown_index = 0

/datum/nano_module/prompt/picker/New(mob/_owner, _message, _title, list/_options, _default, datum/picker_details/_details)
	..(_owner, _message, _title, null)
	options = islist(_options) ? _options : list()
	details = _details
	for (var/i in 1 to length(options))
		var/list/O = options[i]
		if (!isnull(_default) && (O["name"] == _default || O["value"] == _default))
			default_index = i
			break
	if (details)
		shown_index = default_index
		// Without a usual choice the pane starts on the first row that can be picked.
		for (var/i in 1 to length(options))
			if (shown_index)
				break
			var/list/O = options[i]
			if (!O["disabled"])
				shown_index = i
		if (!shown_index && length(options))
			shown_index = 1

/datum/nano_module/prompt/picker/Destroy()
	. = ..()
	options = null
	details = null

// Item pictures go through picker_image(), so each is sent once per client.
/// Returns the side pane's data for the shown row, or null when there is no pane.
/datum/nano_module/prompt/picker/proc/detail_data(client/C, list/budget)
	if (!details || shown_index < 1 || shown_index > length(options))
		return null
	var/list/found = details.detail_for(owner, options[shown_index])
	if (!islist(found))
		found = list()
	var/list/views = list()
	for (var/list/view in found["views"])
		var/list/layers = list()
		for (var/list/sprite in view["sprites"])
			if (length(sprite) < 6)
				continue
			layers += list(list(
				"image" = picker_facing_image(C, sprite[1], sprite[2], sprite[3], budget),
				"tint" = picker_swatch_valid(sprite[4]) ? lowertext(sprite[4]) : "",
				"x" = isnum(sprite[5]) ? sprite[5] : 0,
				"y" = isnum(sprite[6]) ? sprite[6] : 0))
		views += list(list("label" = html_encode("[view["label"]]"), "layers" = layers))
	var/list/notes = list()
	for (var/note in found["notes"])
		notes += html_encode("[note]")
	var/list/chips = list()
	for (var/chip in found["chips"])
		chips += html_encode("[chip]")
	var/list/groups = list()
	for (var/list/group in found["groups"])
		var/list/items = list()
		for (var/list/item in group["items"])
			var/list/source = item["icon"]
			var/tint = islist(source) && length(source) >= 3 ? source[3] : null
			var/tinted = picker_swatch_valid(tint) && lowertext(tint) != "#ffffff"
			items += list(list(
				"name" = html_encode("[item["name"]]"),
				"count" = isnum(item["count"]) ? item["count"] : 1,
				"image" = tinted ? "" : picker_image(C, source, budget),
				"layers" = tinted ? picker_layer_rows(C, picker_layers(list(source)), budget) : list()))
		groups += list(list("title" = html_encode("[group["title"]]"), "items" = items))
	return list("id" = shown_index, "views" = views, "notes" = notes, "chips" = chips, "groups" = groups,
		"confirm" = html_encode(found["confirm"] ? "[found["confirm"]]" : "Choose"))

/// Shows the row at index in the side pane. Returns TRUE if valid.
/datum/nano_module/prompt/picker/proc/show_detail(index)
	if (finished || !details || !isnum(index) || index != round(index) || index < 1 || index > length(options))
		return FALSE
	shown_index = index
	return TRUE

/datum/nano_module/prompt/picker/prompt_data()
	var/list/rows = list()
	var/list/budget = list(PICKER_IMAGE_BATCH, FALSE)
	var/client/C = owner ? owner.client : null
	for (var/i in 1 to length(options))
		var/list/O = options[i]
		var/list/details = list()
		for (var/detail in O["details"])
			details += html_encode("[detail]")
		var/list/swatches = list()
		for (var/swatch in O["swatches"])
			if (picker_swatch_valid(swatch))
				swatches += lowertext(swatch)
		rows += list(list(
			"id" = i,
			"name" = html_encode(O["name"]),
			"desc" = html_encode(picker_option_desc(O)),
			"details" = details,
			"why" = html_encode(O["disabled"] ? "[O["disabled"]]" : ""),
			"swatches" = swatches,
			"image" = picker_is_layered(O["icon"]) ? "" : picker_image(C, O["icon"], budget),
			"layers" = picker_layer_rows(C, O["icon"], budget)))
	var/list/detail = detail_data(C, budget)
	return list("message" = html_encode(message), "options" = rows, "usual" = default_index, "detail" = detail, "more_images" = budget[2] ? 1 : 0)

/datum/nano_module/prompt/picker/open()
	if (finished || !owner || !owner.client)
		return FALSE
	var/height = min(PICKER_MAX_HEIGHT, 130 + PICKER_ROW_HEIGHT * max(2, length(options)))
	ui = new /datum/nanoui/tgui/prompt/picker(owner, src, "picker", "picker.tmpl", title, details ? PICKER_DETAIL_WIDTH : 470, details ? PICKER_DETAIL_HEIGHT : height, _state = prompt_state)
	ui.prompt = src
	ui.set_initial_data(prompt_data())
	ui.set_auto_update(FALSE)
	ui.use_on_close_logic(FALSE)
	ui.open()
	return TRUE

// The answer is the option's index; 0 is the window's own Cancel button.
/datum/nano_module/prompt/picker/choose(index)
	if (finished || !isnum(index) || index != round(index) || index < 0 || index > length(options))
		return FALSE
	if (index == 0)
		finish(null)
		return TRUE
	var/list/O = options[index]
	if (O["disabled"])
		return FALSE
	finish(index)
	return TRUE

/datum/nanoui/tgui/prompt/picker

/datum/nanoui/tgui/prompt/picker/allowed_actions()
	return list("answer", "images", "detail")

// The parent Topic has already checked owner, window, generation, status and
// the allowed action. "images" sends the next batch of pictures; "detail"
// shows another row in the side pane.
/datum/nanoui/tgui/prompt/picker/consume_topic(href, list/href_list)
	if (href_list["images"] || href_list["detail"])
		if (prompt && !prompt.finished && !plain_page && frontend_ready && frontend_acknowledged && status == STATUS_INTERACTIVE && usr == user)
			var/datum/nano_module/prompt/picker/picker = prompt
			if (href_list["images"] || (istype(picker) && picker.show_detail(text2num(href_list["detail"]))))
				update()
		return TRUE
	return ..()

// Blocks like input(). options are picker_option() rows; default names the usual
// choice. The result is the option's value (its name when it has none), or null
// when the player cancels, closes the window, leaves, or does not answer.
// classic_message can supply details that the browser shows in the rows.
// details adds a side pane: a row is then shown there first and picked with the pane's button.
/// Asks user to pick one of options in an icon picker window. Returns the picked value, or null.
/proc/pick_option(mob/user, message, title, list/options, default, classic_message, datum/picker_details/details)
	if (!ismob(user) || !length(options))
		return null
	if (!title)
		title = "Civilization 13"
	var/client/C = user.client
	if (C && !C.modern_ui_failed)
		if (!islist(C.open_pickers))
			C.open_pickers = list()
		var/datum/nano_module/prompt/picker/old = C.open_pickers[title]
		if (old)
			old.finish(null)
		var/datum/nano_module/prompt/picker/picker = new(user, message, title, options, default, details)
		C.open_pickers[title] = picker
		picker.open()
		var/index = picker.wait()
		var/fell_back = picker.fell_back
		if (C && islist(C.open_pickers) && C.open_pickers[title] == picker)
			C.open_pickers -= title
		qdel(picker)
		if (!fell_back)
			if (!isnum(index) || index < 1 || index > length(options))
				return null
			var/list/picked = options[index]
			return isnull(picked["value"]) ? picked["name"] : picked["value"]
	// The classic list: options that cannot be picked now are left out.
	var/list/names = list()
	var/list/by_name = list()
	var/default_name = "Cancel"
	for (var/list/O in options)
		if (O["disabled"])
			continue
		names += O["name"]
		by_name[O["name"]] = O
		if (!isnull(default) && (O["name"] == default || O["value"] == default))
			default_name = O["name"]
	if (!length(names))
		return null
	names += "Cancel"
	var/choice = WWinput(user, isnull(classic_message) ? message : classic_message, title, default_name, names)
	var/list/chosen = istext(choice) ? by_name[choice] : null
	if (!chosen)
		return null
	return isnull(chosen["value"]) ? chosen["name"] : chosen["value"]

#undef PICKER_IMAGE_BATCH
#undef PICKER_ROW_HEIGHT
#undef PICKER_MAX_HEIGHT
#undef PICKER_DETAIL_WIDTH
#undef PICKER_DETAIL_HEIGHT
