// In-game Voice Chat Controls panel (issue #5122 Phase 5).
// Uses a per-client datum for Topic handling so only the owning client can
// change speak mode, self-mute, self-deafen, or in-game voice volume.

/client/var/tmp/datum/voice_panel/voice_panel_ui = null

/datum/voice_panel
	var/client/owner = null

/datum/voice_panel/New(client/C)
	owner = C

/datum/voice_panel/proc/show()
	if(!owner)
		return
	var/datum/discord_voice/civ13/V = discord_voice()
	var/key = V.key_of(owner)
	var/connected = key ? TRUE : FALSE
	var/mode = V.mode_of(key)
	var/muted = V.is_self_muted(key)
	var/deaf = V.is_self_deafened(key)
	var/vol = V.volume_of(key)
	var/team = owner.mob ? voice_team(owner.mob) : null
	var/obj/radio = owner.mob ? voice_active_radio(owner.mob, FALSE) : null
	if(!radio && owner.mob)
		radio = voice_active_radio(owner.mob, TRUE)
	var/freq_text = radio ? radio_freq_text(radio_set_freq(radio)) : "None"
	var/status_text = connected ? "Connected" : "Disconnected"
	if(connected && !V.voice_id(owner))
		status_text = "Waiting for voice roster"

	var/list/html = list()
	html += "<html><head><title>Voice Chat Controls</title>"
	html += "<style>"
	html += "body{font-family:sans-serif;background:#1b1d21;color:#e6e8ec;margin:12px;font-size:13px;}"
	html += "h2{margin:0 0 8px 0;font-size:15px;color:#fff;}"
	html += ".row{margin:8px 0;padding:8px;background:#25282e;border:1px solid #353a42;border-radius:4px;}"
	html += "a.btn{display:inline-block;padding:4px 9px;margin:2px 4px 2px 0;background:#3a414c;color:#fff;text-decoration:none;border-radius:3px;}"
	html += "a.btn.active{background:#2d7d46;font-weight:bold;}"
	html += ".label{color:#a8b0bc;font-size:12px;margin-bottom:4px;}"
	html += "</style></head><body>"
	html += "<h2>Voice Chat Controls</h2>"
	html += "<div class='row'><div class='label'>Status</div><b>[html_encode(status_text)]</b></div>"
	html += "<div class='row'><div class='label'>Speak range</div>"
	html += "<a class='btn[mode == "whisper" ? " active" : ""]' href='?src=\ref[src];mode=whisper'>Whisper (3)</a>"
	html += "<a class='btn[mode == "normal" ? " active" : ""]' href='?src=\ref[src];mode=normal'>Normal (10)</a>"
	html += "<a class='btn[mode == "shout" ? " active" : ""]' href='?src=\ref[src];mode=shout'>Shout (18)</a>"
	html += "</div>"
	html += "<div class='row'><div class='label'>Audio</div>"
	html += "<a class='btn[muted ? " active" : ""]' href='?src=\ref[src];toggle=mute'>[muted ? "Unmute mic" : "Mute mic"]</a>"
	html += "<a class='btn[deaf ? " active" : ""]' href='?src=\ref[src];toggle=deaf'>[deaf ? "Undeafen" : "Deafen"]</a>"
	html += "</div>"
	html += "<div class='row'><div class='label'>Incoming volume: <b>[vol]%</b></div>"
	for(var/step in list(0, 25, 50, 75, 100, 125, 150, 200))
		html += "<a class='btn[vol == step ? " active" : ""]' href='?src=\ref[src];vol=[step]'>[step]%</a>"
	html += "</div>"
	html += "<div class='row'><div class='label'>Channels</div>"
	html += "Active radio: <b>[html_encode(freq_text)]</b><br>"
	html += "Team channel: <b>[html_encode(team ? team : "None")]</b>"
	html += "</div>"
	html += "<div class='row'><div class='label'>Default keys (rebind in OOC &gt; Keybindings)</div>"
	html += "F5 Proximity talk &nbsp;|&nbsp; F6 Team radio &nbsp;|&nbsp; F4 Handheld/station radio"
	html += "</div>"
	html += "</body></html>"
	show_browse(owner, jointext(html, ""), "window=voice_panel;size=400x360")

/datum/voice_panel/Topic(href, href_list)
	if(!usr || usr.client != owner)
		return
	var/datum/discord_voice/civ13/V = discord_voice()
	var/key = V.key_of(owner)
	if(!key)
		show()
		return
	if(href_list["mode"])
		V.set_mode(key, href_list["mode"])
	else if(href_list["toggle"] == "mute")
		V.set_self_mute(key, !V.is_self_muted(key))
	else if(href_list["toggle"] == "deaf")
		V.set_self_deaf(key, !V.is_self_deafened(key))
	else if(href_list["vol"])
		var/parsed = text2num(href_list["vol"])
		if(isnum(parsed))
			V.set_in_game_volume(key, parsed)
	show()

/// Opens the Voice Chat Controls window.
/client/verb/voice_panel()
	set name = "Voice Chat Controls"
	set category = "OOC"
	if(!voice_panel_ui)
		voice_panel_ui = new /datum/voice_panel(src)
	voice_panel_ui.show()
