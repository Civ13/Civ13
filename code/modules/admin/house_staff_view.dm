// Houses panel layout (house_staff.dm): one row per house in a four-column
// table - house, faction and standing, characters, rejoin cooldowns - under a
// one-line summary. Every player-supplied string is html_encode()d here.
// Inline CSS only; the window is 860x520 (datum/browser dark theme).

#define HOUSE_STAFF_HOUR 36000
#define HOUSE_STAFF_DAY 864000
// Ages past this many days are shown as a date instead.
#define HOUSE_STAFF_AGE_DAYS 60

/// Returns the style block used by the house staff panel.
/proc/house_staff_style()
	var/list/css = list(
		"<style>",
		"p.hsum{margin:0 0 6px 0;color:#aaa;font-size:13px}",
		"p.hsum b{color:#fff}",
		"p.hsum span.sep{color:#555;padding:0 7px}",
		"p.hnone{color:#aaa}",
		"table.houses{border-collapse:collapse;width:100%;table-layout:fixed;font-size:13px;line-height:1.4}",
		"table.houses th,table.houses td{padding:6px 8px;text-align:left;vertical-align:top;border-bottom:1px solid #444;word-wrap:break-word;overflow-wrap:break-word}",
		"table.houses th{padding:3px 8px;color:#98b0c3;font-size:11px;font-weight:normal;text-transform:uppercase;letter-spacing:1px;border-bottom:2px solid #40628a}",
		"table.houses tr.lone td{background:#2c2c2c}",
		"table.houses .hname{font-weight:bold;font-size:14px}",
		"table.houses .hkey,table.houses .hage{color:#8a8a8a;font-size:11px}",
		"table.houses .hkey{font-family:Consolas,monospace}",
		"table.houses .fname{font-weight:bold;margin-right:6px}",
		"table.houses .muted{color:#8a8a8a}",
		"table.houses .tag{display:inline-block;max-width:100%;box-sizing:border-box;margin:0 5px 2px 0;padding:0 5px;border:1px solid #40628a;color:#b9cde0;font-size:11px;line-height:14px;vertical-align:1px}",
		"table.houses .tag.lead{border-color:#b8923a;background:#b8923a;color:#1b1b1b;font-weight:bold}",
		"table.houses .tag.warn{border-color:#c96;color:#e0a878}",
		"table.houses .tag.cool{margin-bottom:3px;border-color:#c96;color:#e0a878}",
		"table.houses .tag.cool b{color:#fff}",
		"table.houses .ch{padding-left:16px}",
		"table.houses .ch .tag{margin:0 0 0 6px}",
		"table.houses .dot{display:inline-block;width:7px;height:7px;margin:0 7px 1px -16px;border:1px solid #777;border-radius:50%}",
		"table.houses .ch.on .dot{border-color:#3fb950;background:#3fb950}",
		"table.houses .ch.off{color:#b0b0b0}",
		"table.houses .live{margin-left:6px;color:#3fb950;font-size:11px}",
		"</style>")
	return jointext(css, "")

// "3d ago" for a world.realtime stamp, a date once it is old, "-" for none.
/// Returns a short text for how long ago the time when was, such as 5m ago or 3d ago.
/proc/house_staff_age(when)
	if (!isnum(when) || when <= 0)
		return "-"
	var/gone = world.realtime - when
	if (gone < 600)
		return "just now"
	if (gone < HOUSE_STAFF_HOUR)
		return "[round(gone / 600)]m ago"
	if (gone < 2 * HOUSE_STAFF_DAY)
		return "[round(gone / HOUSE_STAFF_HOUR)]h ago"
	if (gone < HOUSE_STAFF_AGE_DAYS * HOUSE_STAFF_DAY)
		return "[round(gone / HOUSE_STAFF_DAY)]d ago"
	return time2text(when, "DD MMM YYYY")

// "18h" or "3d 4h" for a cooldown's hours left.
/// Returns hours formatted as hours, or days and hours once it reaches 48.
/proc/house_staff_hours(hours)
	if (!isnum(hours) || hours < 48)
		return "[isnum(hours) ? hours : 0]h"
	var/rest = hours % 24
	return "[round(hours / 24)]d[rest ? " [rest]h" : ""]"

/// Returns the HTML for the house staff panel built from rows, with summary counts.
/proc/house_staff_html(list/rows)
	if (!length(rows))
		return "<p class='hnone'>No player houses in this land yet.</p>"
	var/pledged = 0
	var/cooling = 0
	var/list/body = list()
	for (var/list/R in rows)
		var/faction = R["faction"]
		if (faction)
			pledged++
		var/list/cooldowns = R["cooldowns"]
		if (length(cooldowns))
			cooling++

		// Faction and standing
		var/standing
		if (faction)
			standing = "<span class='fname'>[html_encode(faction)]</span>"
			if (R["leader"])
				standing += "<span class='tag lead'>Leader</span>"
			for (var/office in R["offices"])
				standing += "<span class='tag'>[html_encode(office)]</span>"
			standing += "<div class='hage'>joined [house_staff_age(R["joined"])] - seen [house_staff_age(R["seen"])]</div>"
		else
			standing = "<span class='muted'>no faction</span>"

		// Characters, one per line; a tag marks one outside the house's faction
		var/list/kin = list()
		for (var/list/C in R["characters"])
			var/line = "<div class='ch [C[2] ? "on" : "off"]'><span class='dot'></span>[html_encode(C[1])]"
			if (C[2])
				line += "<span class='live'>online</span>"
			if (C[3] != faction)
				line += "<span class='tag warn'>[C[3] ? "in [html_encode(C[3])]" : "no faction"]</span>"
			kin += line + "</div>"
		if (!kin.len)
			kin += "<span class='muted'>none in this land</span>"

		var/list/cool = list()
		for (var/f in cooldowns)
			cool += "<span class='tag cool'>[html_encode(f)] <b>[house_staff_hours(cooldowns[f])]</b></span>"
		if (!cool.len)
			cool += "<span class='muted'>-</span>"

		body += "<tr[faction ? "" : " class='lone'"]><td><div class='hname'>[html_encode(R["name"])]</div><div class='hkey'>[html_encode(R["house"])]</div></td><td>[standing]</td><td>[jointext(kin, "")]</td><td>[jointext(cool, "")]</td></tr>"

	var/list/lines = list("<p class='hsum'><b>[rows.len]</b> [rows.len == 1 ? "house" : "houses"]<span class='sep'>|</span><b>[pledged]</b> in a faction<span class='sep'>|</span><b>[rows.len - pledged]</b> without<span class='sep'>|</span><b>[cooling]</b> with a rejoin cooldown</p>")
	lines += "<table class='houses'><tr><th style='width:23%'>House</th><th style='width:31%'>Faction</th><th style='width:28%'>Characters</th><th style='width:18%'>Rejoin cooldown</th></tr>"
	lines += body
	lines += "</table>"
	return jointext(lines, "")

#undef HOUSE_STAFF_HOUR
#undef HOUSE_STAFF_DAY
#undef HOUSE_STAFF_AGE_DAYS
