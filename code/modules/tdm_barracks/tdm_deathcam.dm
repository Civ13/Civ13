// TDM Overwatch-style deathcam UI, clip saving, and cheat reporting.
//
// Backed by civ13-core's gameplay_recorder() rolling ring buffer.
// - Discord-linked players who save a clip receive it in a private #mail thread pinging them.
// - Unlinked players view and save clips using in-game DreamSeeker/web viewer features only.
// - Reporting a suspicious kill attaches the tamper-evident clip directly to a Discord ticket.

var/global/datum/civ13_deathcam_ui/civ13_deathcam_ui_instance = null

/// Returns the shared TDM deathcam UI controller, made on first use.
/proc/civ13_deathcam_ui()
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/civ13_deathcam_ui
#endif
	if (!civ13_deathcam_ui_instance)
		civ13_deathcam_ui_instance = new
	return civ13_deathcam_ui_instance

/// Starts a rolling ring buffer on mob M when TDM deathcams are enabled.
/proc/civ13_deathcam_start_ring(mob/M)
	if (!ismob(M) || !M.ckey)
		return null
	if (!core_hooks().recording_deathcam_enabled(M, null))
		return null
	var/datum/gameplay_recorder/rec = gameplay_recorder()
	var/key = ckey(M.ckey)
	var/datum/recording_session/existing = rec.ring_by_ckey ? rec.ring_by_ckey[key] : null
	if (existing && existing.active && existing.resolve_center() != M)
		rec.stop(existing.id, "tdm_deathcam", "respawn")
	var/seconds = max(20, core_hooks().recording_deathcam_seconds(M, null) * 3)
	return rec.start_ring(M, seconds, "tdm_deathcam")

/mob/living/human/Login()
	. = ..()
	civ13_deathcam_start_ring(src)

/// Triggers a deathcam clip when victim dies in a TDM round with deathcams enabled.
/proc/civ13_deathcam_on_death(mob/living/human/victim, mob/killer = null)
	if (!istype(victim) || !victim.ckey)
		return null
	if (!core_hooks().recording_deathcam_enabled(victim, killer))
		return null
	return gameplay_recorder().trigger_deathcam(victim, killer)

/datum/civ13_deathcam_ui

/// Offers the victim an in-game deathcam panel with View, Save, and Report controls.
/datum/civ13_deathcam_ui/proc/offer_clip(victim_ckey, list/manifest)
	var/client/C = directory[ckey(victim_ckey)]
	if (!C || !islist(manifest))
		return
	var/clip_id = manifest["id"]
	if (!istext(clip_id) || !length(clip_id))
		return
	to_chat(C, "<span class='notice'><b>Deathcam ready</b> ([manifest["lookback_seconds"]]s): <a href='?src=\ref[src];deathcam=view;id=[url_encode(clip_id)]'>View</a> | <a href='?src=\ref[src];deathcam=save;id=[url_encode(clip_id)]'>Save clip</a> | <a href='?src=\ref[src];deathcam=report;id=[url_encode(clip_id)]'>Report suspicious kill</a></span>")

/// Displays an in-game deathcam viewer window for the clip owner.
/datum/civ13_deathcam_ui/proc/show_viewer(client/C, clip_id)
	if (!C || !istext(clip_id))
		return
	var/list/manifest = gameplay_recorder().get_manifest(clip_id)
	if (!islist(manifest) || manifest["victim_ckey"] != C.ckey)
		to_chat(C, "<span class='warning'>That deathcam clip is no longer available.</span>")
		return
	var/viewer_url = core_hooks().recording_viewer_url(clip_id)
	var/linked = discord_link().linked_id(C.ckey) ? TRUE : FALSE
	var/list/H = list("<html><head><title>Deathcam</title></head><body style='background:#10141c;color:#e6edf7;font-family:sans-serif;padding:12px'>")
	H += "<h3>Deathcam Clip</h3>"
	H += "<p>Lookback: <b>[manifest["lookback_seconds"]]s</b> | POV: <b>[html_encode(manifest["pov"] ? manifest["pov"] : "victim")]</b> | Frames: <b>[manifest["frame_count"]]</b> | Events: <b>[manifest["event_count"]]</b></p>"
	if (viewer_url)
		H += "<p><a href='[html_encode(viewer_url)]' style='color:#58a6ff'>Open in Web Replay Viewer</a></p>"
	H += "<p>"
	H += "<a href='?src=\ref[src];deathcam=save;id=[url_encode(clip_id)]' style='color:#3fb950'>[linked ? "Save clip to Discord #mail" : "Save clip in game"]</a> | "
	H += "<a href='?src=\ref[src];deathcam=report;id=[url_encode(clip_id)]' style='color:#f85149'>Report suspicious kill</a>"
	H += "</p>"
	if (!linked)
		H += "<p><small>Link your Discord account to receive saved clips in a private Discord #mail thread.</small></p>"
	H += "</body></html>"
	show_browse(C, jointext(H, ""), "window=tdm_deathcam;size=460x260")

/// Notifies the player how their saved deathcam clip was delivered.
/datum/civ13_deathcam_ui/proc/notify_saved(victim_ckey, list/result)
	var/client/C = directory[ckey(victim_ckey)]
	if (!C || !islist(result))
		return
	if (result["delivery"] == "discord_mail")
		to_chat(C, "<span class='notice'>Deathcam clip saved and sent to your private #mail thread on Discord.</span>")
	else
		var/viewer_url = result["viewer_url"]
		to_chat(C, "<span class='notice'>Deathcam clip saved in game.[viewer_url ? " <a href='[html_encode(viewer_url)]'>Open web viewer</a>" : ""]</span>")

/datum/civ13_deathcam_ui/Topic(href, href_list)
	var/action = href_list["deathcam"]
	var/clip_id = href_list["id"]
	if (!action || !istext(clip_id) || !usr || !usr.client)
		return
	var/client/C = usr.client
	switch (action)
		if ("view")
			show_viewer(C, clip_id)
		if ("save")
			var/list/res = gameplay_recorder().save_deathcam(C.ckey, clip_id)
			if (!islist(res))
				to_chat(C, "<span class='warning'>That deathcam clip could not be saved.</span>")
		if ("report")
			var/reason = player_input(C, "Why does this kill look suspicious?", "Report suspicious kill", null, "text", null, TRUE)
			if (isnull(reason) || !length(trim(reason)))
				return
			if (gameplay_recorder().report_deathcam(C.ckey, clip_id, reason))
				to_chat(C, "<span class='notice'>Your report and deathcam clip have been sent to staff.</span>")
			else
				to_chat(C, "<span class='warning'>That deathcam clip could not be reported.</span>")
