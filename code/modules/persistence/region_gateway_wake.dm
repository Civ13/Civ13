// The cartographer's room's wake panel: what a player in the gateway lobby
// sees while their land is woken and they are sent on. It shows the state the
// doorman reports (shard_group.dm wake_peer, await_peer, ready_notice) and the
// gateway's own sending and giving up (region_gateway.dm), never a guessed
// progress. phase is "waking", "ready", "sending" or "failed"; only a failed
// wake offers a retry, and closing the panel does not stop a start the
// doorman has already accepted.

#define GATEWAY_WAKE_WINDOW "gateway_wake"

/proc/region_gateway_wake_panel(mob/new_player/lobby, land, phase, line)
	if(!istype(lobby) || !lobby.client)
		return
	if(istext(land) && length(land))
		lobby.gateway_wake_land = land
	land = lobby.gateway_wake_land
	var/retry = phase == "failed" ? "byond://?gateway_retry=1" : null
	show_browse(lobby, region_gateway_wake_page(html_encode(land ? land : "Your land"), phase, html_encode(line), retry), "window=[GATEWAY_WAKE_WINDOW];size=440x300;can_resize=0")

/proc/region_gateway_wake_close(mob/new_player/lobby)
	if(istype(lobby) && lobby.client)
		show_browse(lobby, null, "window=[GATEWAY_WAKE_WINDOW]")

/mob/new_player
	// The land the wake panel is about, so a later line keeps its name.
	var/tmp/gateway_wake_land = null

#undef GATEWAY_WAKE_WINDOW

// The page (layout by Fable). land and line are html-safe; retry_href is
// empty unless the wake failed. The step row names the phase the server last
// reported and nothing else: no bar, no percentage, no step ticked off as
// measured progress. A failed wake marks no step, shows the reason and offers
// the retry; no state offers a cancel, as closing the window only hides it.
/proc/region_gateway_wake_page(land, phase, line, retry_href)
	var/step = 0
	var/state = "Waiting for word"
	var/tone = ""
	var/note = "You can close this window; you are sent on when your land is ready."
	switch(phase)
		if("waking")
			step = 2
			state = "Waking up"
			tone = " gw-wake-info"
		if("ready")
			step = 3
			state = "Ready"
			tone = " gw-current"
			note = "You are sent on from here. You can close this window."
		if("sending")
			step = 4
			state = "On your way"
			tone = " gw-current"
			note = "You can close this window."
		if("failed")
			state = "Not ready yet"
			tone = " gw-wake-warn"
			note = "You stay in the cartographer's room and are not sent anywhere else. Closing this window only hides it."
	var/list/page = list({"<html><head><title>[land]</title>[region_gateway_style()]<style>
		.gw.gw-wake{padding:12px 16px 12px}
		.gw-wake h1{font-size:22px;overflow-wrap:anywhere;margin:2px 0 10px}
		.gw-steps{display:flex;gap:6px;margin:0 0 10px}
		.gw-step{flex:1 1 0;min-width:0;border-top:2px solid #54432f;padding-top:4px;font-size:10px;letter-spacing:.08em;text-transform:uppercase;white-space:nowrap;color:#8c7c66}
		.gw-step.gw-now{border-top-color:#ffd985;color:#ffd985;font-weight:bold}
		.gw-card.gw-wake-info{border-left-color:#6fb3e0}
		.gw-card.gw-wake-warn{border-color:#c77a39;border-left-color:#c77a39;background:#3d2a18}
		.gw-wake .gw-detail{color:#eee5d3;overflow-wrap:anywhere}
		.gw-wake .gw-note{margin-top:8px}
		</style></head><body><div class='gw gw-wake'><div class='gw-eyebrow'>The cartographer's room &middot; Wake up</div><h1>[land]</h1><div class='gw-steps'>"})
	var/n = 0
	for(var/label in list("Asleep", "Waking", "Ready", "On your way"))
		n++
		page += "<div class='gw-step[n == step ? " gw-now" : ""]'>[label]</div>"
	page += "</div><div class='gw-card[tone]'><div class='gw-who'><div class='gw-name'>[state]</div>"
	if(line)
		page += "<div class='gw-detail'>[line]</div>"
	page += "</div>[retry_href ? "<a class='gw-btn gw-main' href='[retry_href]'>Try again</a>" : ""]</div>"
	page += "<p class='gw-note'>[note]</p></div></body></html>"
	return jointext(page, "")
