// The generic panel window (tgui/src/interfaces/Panel.tsx): a simple machine or
// menu describes sections of notes, labelled rows, item lists and buttons, and
// needs no screen of its own. The owner still declares the actions its buttons
// may send in ui_actions() and handles them in ui_act() or its Topic().

// A button that sends action with value. A text value is an identifier and is
// sent back exactly as given.
/// Builds a panel button entry with a label, an action, an id value and optional disabled or selected flags.
/proc/panel_button(label, action, value = 1, disabled = FALSE, selected = FALSE)
	. = list("label" = "[label]", "action" = action, "id" = value)
	if (disabled)
		.["disabled"] = 1
	if (selected)
		.["selected"] = 1

// A labelled value. tone marks its meaning: good, warn, info, ready, progress or muted.
/// Builds a panel row with a label, a value, an optional tone and optional buttons.
/proc/panel_row(label, value, tone, list/buttons)
	. = list("label" = "[label]", "value" = value)
	if (tone)
		.["tone"] = tone
	if (buttons)
		.["buttons"] = buttons

// One line of an item list with its own buttons. image is the file name of a
// picture already sent to the viewer with browse_rsc.
/// Builds a panel item with a name, optional detail text, image and buttons.
/proc/panel_item(name, detail, list/buttons, image)
	. = list("name" = "[name]")
	if (image)
		.["image"] = "[image]"
	if (detail)
		.["detail"] = "[detail]"
	if (buttons)
		.["buttons"] = buttons

// A table cell that carries a tone as well as its text.
/// Builds a panel table cell holding text with an optional tone.
/proc/panel_cell(text, tone)
	. = list("text" = "[text]")
	if (tone)
		.["tone"] = tone

// A table: columns is a list of headings, rows a list of lists of cells. A cell
// is text, a number or a panel_cell().
/// Builds a panel table from a list of columns and a list of rows.
/proc/panel_table(list/columns, list/rows)
	return list("columns" = columns, "rows" = rows)

// One line of a chart: points are numbers, oldest first. tone colours it.
/// Builds one labelled chart series from a list of points, drawn in the given tone.
/proc/panel_series(label, tone, list/points)
	return list("label" = "[label]", "tone" = tone, "points" = points)

// A line chart of up to slots points per series, newest at the right edge.
// top labels the highest value, left and right the ends of the time axis.
/// Builds a panel chart from series, slot count and the top, left and right axis labels.
/proc/panel_chart(list/series, slots, top, left, right)
	return list("series" = series, "slots" = slots, "top" = "[top]", "left" = "[left]", "right" = "[right]")

// One box of a form. kind is "number" or "text"; options, a list of
// panel_option(), turns it into a choice. A field named "value" replaces the
// form's own value.
/// Builds a panel form field with a name, label, current value, kind and optional select options.
/proc/panel_field(name, label, value, kind = "number", list/options)
	. = list("name" = name, "label" = "[label]", "value" = value, "kind" = kind)
	if (options)
		.["options"] = options

/// Builds one selectable option for a panel form field from an id and a label.
/proc/panel_option(id, label)
	return list("id" = id, "label" = "[label]")

// A line of fields with one button. It sends action with value plus each field
// under its name; the owner names those fields in ui_action_fields() and must
// check every one, as with any button.
/// Builds a panel form: a labelled submit button for an action carrying the listed fields.
/proc/panel_form(label, action, value = 1, list/fields, button = "Confirm")
	return list("label" = "[label]", "action" = action, "id" = value, "fields" = fields, "button" = "[button]")

// empty is shown when the section has no rows, items or table rows.
/// Builds a panel section from a title and any of its notes, rows, items, buttons, table, chart and forms.
/proc/panel_section(title, list/notes, list/rows, list/items, list/buttons, empty, list/table, list/chart, list/forms)
	. = list()
	if (title)
		.["title"] = "[title]"
	if (notes)
		.["notes"] = notes
	if (rows)
		.["rows"] = rows
	if (items)
		.["items"] = items
	if (buttons)
		.["buttons"] = buttons
	if (empty)
		.["empty"] = "[empty]"
	if (table)
		.["table"] = table
	if (chart)
		.["chart"] = chart
	if (forms)
		.["forms"] = forms

// Opens or refreshes this owner's panel. sections is a list of panel_section().
/// Opens a generic sectioned panel window for user with the given title, size, sections and notes.
/datum/proc/open_panel(mob/user, title, width, height, list/sections, list/notes, ui_key = "main", datum/nanoui/ui, force_open = TRUE, state, auto_update = FALSE)
	var/list/data = list("sections" = sections)
	if (notes)
		data["notes"] = notes
	return open_tgui(user, ui_key, "panel.tmpl", title, width, height, data, ui, force_open, state, FALSE, auto_update)
