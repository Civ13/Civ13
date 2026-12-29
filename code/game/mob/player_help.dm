// Civ13's side of Ask for Help: the window, what the helper is told about the character, and the
// conversation each player keeps for the session. The shared core (core/core/modules/help/player_help.dm)
// owns the question queue, the limits, the spool files and the answers. The bridge
// (scripts/player_help_bridge.py) owns HTTP and model work.

/client
	// Session-only state. Never attached to a mob or passed to native persistence.
	var/tmp/list/player_help_turns = list()
	var/tmp/mob/player_help_body
	var/tmp/list/player_help_injuries = list()
	var/tmp/player_help_generation = 0
	var/tmp/player_help_touched = 0
	var/tmp/player_help_action_token
	var/tmp/player_help_acknowledged = FALSE
	/// What the help window shows besides the remembered turns.
	var/tmp/player_help_pending // the question waiting for its answer
	var/tmp/player_help_notice // one refusal or failure, shown once
	var/tmp/player_help_draft // a refused question, put back in the box once
	var/tmp/list/player_help_plain = list() // remembered turns whose answer is plain text
	var/tmp/list/player_help_standalone // one exchange from a worker without follow-up context: shown, never sent

/proc/civ13_player_help()
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/player_help/civ13
#endif
	return player_help()

/// The window is the whole interface: the conversation, the question box and
/// every refusal. Nothing is asked through a separate dialog or answered in chat.
/client/verb/ask_player_help()
	set name = "Ask for help"
	set category = "Help!"
	tutorial_event("help")
	civ13_player_help().open_window(src)

/datum/player_help/civ13
	elsewhere = "use the player wiki and the Crafting Atlas"
	// Clients with a conversation or a noted injury, oldest first; at most 128.
	var/tmp/list/conversation_clients = list()

/datum/player_help/civ13/New()
	..()
	configure("SQL/player-help/")

/// Clears the Help conversation history, pending question and draft stored for client C.
/datum/player_help/civ13/proc/reset_conversation(client/C)
	C.player_help_turns = list()
	C.player_help_injuries = list()
	C.player_help_generation++
	C.player_help_action_token = null
	C.player_help_acknowledged = FALSE
	C.player_help_pending = null
	C.player_help_notice = null
	C.player_help_draft = null
	C.player_help_plain = list()
	C.player_help_standalone = null
	conversation_clients -= C
	// A pending account reservation survives reset until response/timeout.

/// Login calls this even when a client briefly visits another body and returns.
/datum/player_help/civ13/proc/bind_body(client/C, mob/body)
	if (!C || C.player_help_body == body)
		return
	reset_conversation(C)
	C.player_help_body = body

/// Resets Help conversations of disconnected clients or ones idle for too long.
/datum/player_help/civ13/proc/expire_conversations()
	// At most 128 retained client sessions. Release disconnected client refs.
	for (var/client/C in conversation_clients.Copy())
		if (!(C in clients) || world.time - C.player_help_touched >= 9000)
			reset_conversation(C)
		else
			bind_body(C, C.mob)

/// Returns a new random token used to validate Help window actions.
/datum/player_help/civ13/proc/new_token()
	return md5("[world.realtime]-[rand(1, 1000000000)]-[++serial]")

/// Opens the Help window for client C.
/datum/player_help/civ13/proc/open_window(client/C)
	if (!C || !(C in clients))
		return
	expire_conversations()
	bind_body(C, C.mob)
	show_window(C)

/// Every change to the conversation redraws the window from the server's state.
/datum/player_help/civ13/proc/show_window(client/C)
	if (!C || !(C in clients))
		return
	if (!C.player_help_action_token)
		C.player_help_action_token = new_token()
	show_browse(C, render_window(C), "window=player_help;size=600x640")
	C.player_help_notice = null
	C.player_help_draft = null

/// A refusal or failure goes into the window, with the question back in the box.
/datum/player_help/civ13/proc/refuse(client/C, notice, question = null)
	if (!C || !(C in clients))
		return
	C.player_help_notice = notice
	C.player_help_draft = istext(question) ? question : null
	show_window(C)

/// Stores question and answer in client C's Help conversation history, trimming overly long answers. Plain marks answers shown without formatting.
/datum/player_help/civ13/proc/remember(client/C, question, answer, plain = FALSE)
	if (!(C in conversation_clients) && conversation_clients.len >= 128)
		reset_conversation(conversation_clients[1])
	// Trim on Unicode boundaries; length() is the native UTF-8 byte count.
	if (length(answer) > 3000)
		var/end = 1
		while (end <= length(answer))
			var/bytes = length(ascii2text(text2ascii(answer, end)))
			if (end + bytes - 1 > 3000)
				break
			end += bytes
		answer = copytext(answer, 1, end)
	var/list/newest = list("question" = question, "answer" = answer)
	C.player_help_turns += list(newest)
	if (plain)
		C.player_help_plain += list(newest)
	C.player_help_standalone = null
	var/size = 0
	for (var/list/pair in C.player_help_turns)
		size += length(pair["question"]) + length(pair["answer"])
	while (C.player_help_turns.len > 3 || size > 4096)
		var/list/oldest = C.player_help_turns[1]
		size -= length(oldest["question"]) + length(oldest["answer"])
		C.player_help_plain -= list(oldest)
		C.player_help_turns.Cut(1, 2)
	C.player_help_touched = world.time
	C.player_help_acknowledged = TRUE
	C.player_help_action_token = new_token()
	conversation_clients |= C

/datum/player_help/civ13/Topic(href, list/href_list)
	// The global service ref is public. The actor always comes from usr.client;
	// a copied URL cannot select another account, client or conversation.
	handle_action(usr ? usr.client : null, href_list)

/// Every refusal tells the player why, inside the window; a click that does nothing reads as broken.
/datum/player_help/civ13/proc/handle_action(client/C, list/href_list)
	if (!C || !islist(href_list))
		return
	expire_conversations()
	var/question = href_list["question"]
	question = istext(question) ? trim(question) : null
	if (!valid_action(C, href_list["token"]))
		// The window on screen belongs to a conversation that is gone. Replace it
		// with the current one and keep what the player typed.
		refuse(C, "That window was out of date: its conversation was cleared after a reconnect, a change of body, a new conversation or 15 minutes without questions. Nothing was sent.", question)
		return
	if (href_list["action"] == "reset")
		reset_conversation(C)
		show_window(C)
	else if (href_list["action"] == "open")
		// Guide links open in the player's own browser, so the conversation stays on screen.
		var/url = href_list["url"]
		if (markdown().safe_url(url) && length(url) <= 300 && findtext(url, "https://civ13.github.io/") == 1)
			C << link(url)
	else if (href_list["action"] == "ask")
		if (!length(question))
			refuse(C, "Type your question in the box first.")
			return
		var/list/pair
		var/raw_turn = href_list["turn"]
		if (!isnull(raw_turn))
			// One remembered exchange chosen as the only context for this question.
			var/turn = istext(raw_turn) ? text2num(raw_turn) : null
			if (!isnum(turn) || turn != round(turn) || turn < 1 || turn > C.player_help_turns.len || "[turn]" != raw_turn)
				refuse(C, "That exchange is no longer available. Ask about the whole conversation instead.", question)
				return
			pair = C.player_help_turns[turn]
		submit(C, question, pair)

/// Returns TRUE when token is the current valid Help action token for client C.
/datum/player_help/civ13/proc/valid_action(client/C, token)
	if (C && (C in clients))
		bind_body(C, C.mob)
	return C && (C in clients) && C.player_help_action_token && token == C.player_help_action_token

/// Traverse only carried equipment and storage, never implants or other mobs.
/// At most 24 items, 64 inspected entries and two container levels per question.
/datum/player_help/civ13/proc/inventory_context(mob/living/human/H)
	var/list/slots = list("left hand" = H.l_hand, "right hand" = H.r_hand, "back" = H.back, "mask" = H.wear_mask, "suit" = H.wear_suit, "uniform" = H.w_uniform, "shoes" = H.shoes, "belt" = H.belt, "gloves" = H.gloves, "head" = H.head, "left ear" = H.l_ear, "right ear" = H.r_ear, "hip" = H.wear_id, "left pocket" = H.l_store, "right pocket" = H.r_store)
	var/list/queue = list()
	for (var/slot in slots)
		var/obj/item/I = slots[slot]
		if (I && I.loc == H)
			queue += list(list("item" = I, "place" = slot, "depth" = 0))
	var/list/items = list()
	var/list/seen = list()
	var/inspected = 0
	var/children_inspected = 0
	var/truncated = FALSE
	for (var/index = 1, index <= queue.len, index++)
		if (items.len >= 24 || inspected + children_inspected >= 64)
			truncated = TRUE
			break
		var/list/entry = queue[index]
		var/obj/item/I = entry["item"]
		inspected++
		if (!I || (I in seen))
			continue
		seen += I
		var/quantity = 1
		if (istype(I, /obj/item/stack))
			var/obj/item/stack/S = I
			quantity = max(0, min(100000, S.amount))
		items += list(list("name" = copytext(html_decode("[I.name]"), 1, 81), "quantity" = quantity, "place" = copytext(entry["place"], 1, 81)))
		if (istype(I, /obj/item/weapon/storage))
			if (entry["depth"] >= 2)
				if (I.contents.len)
					truncated = TRUE
			else
				for (var/atom/child in I.contents)
					if (queue.len >= 64 || inspected + children_inspected >= 64)
						truncated = TRUE
						break
					children_inspected++
					if (istype(child, /obj/item))
						queue += list(list("item" = child, "place" = copytext(html_decode("[I.name]"), 1, 81), "depth" = entry["depth"] + 1))
	return list("items" = items, "truncated" = truncated)

/// Fixed server-controlled categories only; reported categories are invoked at
/// the corresponding direct victim message, never at a generic damage hook.
/datum/player_help/civ13/proc/record_observed_injury(client/C, mob/living/human/H, kind)
	if (!C || !(C in clients) || !H || C.mob != H || H.client != C || H.stat != CONSCIOUS || H.sleeping > 0)
		return
	if (!(kind in list("self_weapon_hit", "reported_projectile_hit", "reported_shrapnel_hit", "reported_hot_ground", "reported_freezing_feet")))
		return
	// Queued chat can be dropped before it becomes visible; do not record it.
	if (kind != "self_weapon_hit" && (!C.chat || !C.chat.is_ready || C.chat.client != C))
		return
	retain_injury(C, H, list("kind" = kind, "time" = world.time))

/// Called only after the animal attack confirms injury. Awareness is captured
/// before damage: the same hit may knock the victim unconscious. Never retain
/// attacker references, renamed labels, account names or raw admin attack logs.
/datum/player_help/civ13/proc/record_animal_injury(client/C, mob/living/human/H, mob/living/simple_animal/animal, limb, lost_limb)
	if (!C || !(C in clients) || !H || C.mob != H || H.client != C || !animal)
		return
	if ((lost_limb || !isnull(limb)) && !(limb in injury_body_parts()))
		return
	var/source = istype(animal, /mob/living/simple_animal/hostile/alligator) ? "alligator" : "animal"
	retain_injury(C, H, list("kind" = lost_limb ? "animal_limb_loss" : "animal_damage", "time" = world.time, "source" = source, "body_part" = limb))

/// Returns the list of body part names that Help injury notes can refer to.
/datum/player_help/civ13/proc/injury_body_parts()
	return list("chest", "groin", "head", "l_arm", "r_arm", "l_hand", "r_hand", "l_leg", "r_leg", "l_foot", "r_foot")

/// Records an injury event for human H in client C's Help context.
/datum/player_help/civ13/proc/retain_injury(client/C, mob/living/human/H, list/event)
	bind_body(C, H)
	if (!(C in conversation_clients))
		if (conversation_clients.len >= 128)
			reset_conversation(conversation_clients[1])
		// Track an injury-only session, without extending an existing conversation.
		C.player_help_touched = world.time
		conversation_clients |= C
	C.player_help_injuries += list(event)
	while (C.player_help_injuries.len > 6)
		C.player_help_injuries.Cut(1, 2)

/// Returns a list of recent injury events that Help may use as context for client C and human H.
/datum/player_help/civ13/proc/injury_context(client/C, mob/living/human/H)
	var/list/results = list()
	if (!C || !(C in clients) || !H || C.mob != H || H.client != C || C.player_help_body != H)
		return results
	var/now = world.time
	for (var/list/event in C.player_help_injuries)
		if (!(event["kind"] in list("self_weapon_hit", "reported_projectile_hit", "reported_shrapnel_hit", "reported_hot_ground", "reported_freezing_feet", "animal_damage", "animal_limb_loss")) || !isnum(event["time"]) || event["time"] > now || now - event["time"] >= 6000)
			continue
		var/list/row = list("kind" = event["kind"], "certainty" = "observed", "age_seconds" = round((now - event["time"]) / 10))
		if (event["kind"] in list("animal_damage", "animal_limb_loss"))
			if (!(event["source"] in list("alligator", "animal")) || ((event["kind"] == "animal_limb_loss" || !isnull(event["body_part"])) && !(event["body_part"] in injury_body_parts())))
				continue
			row["source"] = event["source"]
			if (!isnull(event["body_part"]))
				row["body_part"] = event["body_part"]
		results += list(row)
	return results

/// Fixed external body parts only, not a vars walk or internal organ diagnosis.
/datum/player_help/civ13/proc/body_damage_context(mob/living/human/H)
	var/list/results = list()
	for (var/part in injury_body_parts())
		var/obj/item/organ/external/O = H.get_organ(part)
		var/present = O && O.owner == H
		var/list/row = list("body_part" = part, "missing" = present ? FALSE : TRUE, "brute" = present ? round(max(0, min(1000, O.brute_dam))) : 0, "burn" = present ? round(max(0, min(1000, O.burn_dam))) : 0)
		if (present)
			// Limb states the character already sees when examining themselves;
			// they let Help give tourniquet, splint and bandage steps directly.
			var/bleeding = FALSE
			for (var/datum/wound/W in O.wounds)
				if (!W.internal && W.bleeding())
					bleeding = TRUE
					break
			row["bleeding"] = bleeding
			row["artery_cut"] = (O.status & ORGAN_ARTERY_CUT) ? TRUE : FALSE
			row["tourniquet"] = O.tourniquet ? TRUE : FALSE
			row["broken"] = (O.status & ORGAN_BROKEN) ? TRUE : FALSE
			row["splinted"] = (O.status & ORGAN_SPLINTED) ? TRUE : FALSE
		results += list(row)
	return results

/// Match the categories shown to the character by print_mood(), not raw mood.
/datum/player_help/civ13/proc/mood_category(value)
	return isnum(value) ? capitalize(mood_tier_name(value)) : null

/// Read public map metadata directly; never accept player text as server state.
/datum/player_help/civ13/proc/game_context(mob/asking_player)
	var/list/context = list("map" = "Unknown", "gamemode" = "Unknown")
	if (map)
		context = list("map" = copytext("[map.title]", 1, 121), "map_id" = copytext("[map.ID]", 1, 121), "gamemode" = copytext("[map.gamemode]", 1, 121), "era" = copytext("[map.age]", 1, 121), "era_ordinal" = map.ordinal_age, "civilizations" = map.civilizations ? TRUE : FALSE)
	context["season"] = copytext("[global.season]", 1, 121)
	context["time_of_day"] = copytext("[time_of_day]", 1, 121)
	if (istype(asking_player, /mob/living/human))
		var/mob/living/human/H = asking_player
		var/list/condition = list("health_percent" = round(100 * H.health / max(1, H.maxHealth)), "nutrition_percent" = round(100 * H.nutrition / max(1, H.max_nutrition)), "hydration_percent" = round(100 * H.water / max(1, H.max_water)), "body_temperature_kelvin" = round(H.bodytemperature), "wetness_percent" = round(100 * H.cold_wetness))
		condition["mood_category"] = mood_category(H.mood)
		// Job title the player already sees; lets Help tailor advice to their role.
		if (H.original_job && istext(H.original_job_title) && length(H.original_job_title))
			condition["role"] = copytext(H.original_job_title, 1, 81)
		var/list/events = list()
		if (H.on_fire)
			events += "On fire"
		if (H.stunned || H.weakened)
			events += "Incapacitated"
		var/area/A = get_area(H)
		if (A)
			condition["outdoors"] = A.location == AREA_OUTSIDE ? TRUE : FALSE
			var/local_weather = weather_at(H)
			condition["local_weather"] = local_weather == WEATHER_WET ? "Wet weather" : (local_weather == WEATHER_EXTREME ? "Extreme weather" : (local_weather == WEATHER_SMOG ? "Smog" : "No weather"))
			if (A.location == AREA_OUTSIDE && local_weather != WEATHER_NONE)
				events += "Exposed to local weather"
		condition["active_effects"] = events
		condition["inventory"] = inventory_context(H)
		condition["recent_injuries"] = injury_context(H.client, H)
		condition["body_damage"] = body_damage_context(H)
		// What the character can see around them (player_help_surroundings.dm).
		condition["surroundings"] = player_help_surroundings(H)
		context["player"] = condition
	return context

/// Queues question from client C for an answer. Returns TRUE when it was accepted.
/datum/player_help/civ13/proc/submit(client/C, question, list/target_pair = null)
	if (!C || !istext(question) || !length(question))
		return FALSE
	var/result = send_question(C, question, target_pair)
	if (istext(result))
		refuse(C, result, question)
		return FALSE
	// The window shows the question and a waiting line until poll() brings the answer.
	C.player_help_pending = question
	player_activity.feature_used(C, "player_help")
	show_window(C)
	return TRUE

/// Sends question for client C, about one chosen earlier exchange (target_pair) or the whole conversation.
/// Returns TRUE when it was sent, or text saying why not. The account comes from the client, never from the window.
/datum/player_help/civ13/proc/send_question(client/C, question, list/target_pair = null)
	expire_conversations()
	if (C)
		bind_body(C, C.mob)
	if (target_pair && (!C || !conversation_supported || !C.player_help_acknowledged || !C.player_help_turns.Find(target_pair)))
		return "That exchange is no longer available. Ask about the whole conversation instead."
	return ask(C, C ? C.key : null, question, target_pair ? list(target_pair) : C?.player_help_turns, target_pair ? TRUE : FALSE)

/datum/player_help/civ13/poll()
	expire_conversations()
	return ..()

/datum/player_help/civ13/context_for(client/C)
	return game_context(C ? C.mob : null)

/// Notes the conversation and the body a question was asked in, so an answer never reaches another one.
/datum/player_help/civ13/send(slot, account, list/request, list/entry)
	var/client/C = entry["asker"]
	if (C)
		entry["generation"] = C.player_help_generation
		entry["body"] = C.mob
	return ..()

/// Disconnect does not cancel the question or release the account; the answer is just not shown.
/datum/player_help/civ13/still_there(client/C, list/entry)
	if (!C || !(C in clients))
		return FALSE
	bind_body(C, C.mob)
	return C.player_help_generation == entry["generation"] && C.mob == entry["body"]

/datum/player_help/civ13/answered(client/C, question, answer, answer_format, followed_up)
	C.player_help_pending = null
	if (followed_up)
		remember(C, question, answer, answer_format == "plain-v1")
	else
		// A worker without follow-up context: show this one exchange and send nothing later.
		reset_conversation(C)
		var/list/standalone = list("question" = question, "answer" = answer)
		C.player_help_standalone = list(standalone)
		if (answer_format == "plain-v1")
			C.player_help_plain = list(standalone)
	show_window(C)
	player_activity.help_outcome(C, "ok")

/datum/player_help/civ13/conversation_dropped(client/C)
	reset_conversation(C)

/datum/player_help/civ13/refused(client/C, notice, question, reason)
	C.player_help_pending = null
	if (reason != "conversation_dropped")
		player_activity.help_outcome(C, reason)
	refuse(C, notice, question)

/// The whole window, drawn from the server's state for this client: the
/// conversation in order, the question still waiting, one notice and the question
/// box. Questions, notices and drafts are escaped; answers come from answer_markup().
/datum/player_help/civ13/proc/render_window(client/C)
	var/token = C.player_help_action_token
	var/base = "?src=\ref[src];token=[token]"
	var/list/pairs = C.player_help_turns.len ? C.player_help_turns : C.player_help_standalone
	var/waiting = istext(C.player_help_pending) && length(C.player_help_pending)
	// Choosing one earlier answer to ask about only matters when there are several.
	var/can_target = C.player_help_turns.len > 1 && C.player_help_acknowledged && conversation_supported && !waiting
	var/list/thread = list()
	var/turn = 0
	if (islist(pairs))
		for (var/list/pair in pairs)
			turn++
			if (!istext(pair["question"]) || !istext(pair["answer"]) || length(pair["question"]) > 500 || length(pair["answer"]) > 4000)
				continue
			var/markup = answer_markup(pair["answer"], (pair in C.player_help_plain) ? "plain-v1" : "markdown-basic-v1")
			var/reply = can_target ? "<a class='reply' href='#' data-turn='[turn]'>Ask about this answer</a>" : ""
			thread += "<div class='msg you'><div class='who'>You</div><div class='bubble'>[html_encode(pair["question"])]</div></div>"
			thread += "<div class='msg helper'><div class='who'>Helper</div><div class='bubble answer'>[markup]</div>[reply]</div>"
	if (waiting)
		thread += "<div class='msg you'><div class='who'>You</div><div class='bubble'>[html_encode(C.player_help_pending)]</div></div>"
		thread += "<div class='msg helper'><div class='who'>Helper</div><div class='bubble pending'><span class='dots'><i></i><i></i><i></i></span><span id='pendingText'>Looking through the guides</span></div></div>"
	var/started = thread.len
	if (!started)
		var/list/chips = list()
		for (var/example in list("What should I do first?", "How do I make a fire?", "How do I stop bleeding?", "How do I stay warm in winter?"))
			chips += "<a class='chip' href='[base];action=ask;question=[url_encode(example)]'>[example]</a>"
		thread += "<div class='empty'><h2>What do you need help with?</h2><p>Ask about crafting, survival, farming, medicine, travel or anything else in the game. The helper answers from the player wiki and the game's recipes. It remembers the conversation, so you can ask follow-up questions.</p><div class='chips'>[jointext(chips, "")]</div></div>"
	if (istext(C.player_help_notice) && length(C.player_help_notice))
		thread += "<div class='notice' role='alert'>[html_encode(C.player_help_notice)]</div>"
	else if (!waiting && !heartbeat_fresh())
		thread += "<div class='notice' role='alert'>The helper is not answering right now. You can still try, or use the player wiki and the Crafting Atlas.</div>"
	var/draft = istext(C.player_help_draft) ? html_encode(copytext(C.player_help_draft, 1, 2001)) : ""
	var/followup = C.player_help_turns.len > 0
	var/locked = waiting ? " disabled" : ""
	var/reset = started ? "<a class='button quiet' href='[base];action=reset'>New conversation</a>" : ""
	return {"<!DOCTYPE html><html><head><meta charset='utf-8'><meta http-equiv='X-UA-Compatible' content='IE=edge'><title>Ask for Help</title><style>
@font-face{font-family:'Civ13Custom';src:url('Alegreya-Regular.ttf') format('truetype');font-weight:normal;font-style:normal}
@font-face{font-family:'Civ13Custom';src:url('Alegreya-Bold.ttf') format('truetype');font-weight:bold;font-style:normal}
@font-face{font-family:'Civ13Custom';src:url('Alegreya-Italic.ttf') format('truetype');font-weight:normal;font-style:italic}
*{box-sizing:border-box}
html,body{height:100%}
body{margin:0;display:flex;flex-direction:column;overflow:hidden;background:#392611;color:#ece6d6;font-family:'Civ13Custom','Book Antiqua','Palatino Linotype',Georgia,serif;font-size:16px;line-height:1.45}
a{color:#ffb27d}
a:hover{color:#ffd0ae}
.bar{flex:none;display:flex;align-items:center;gap:12px;padding:10px 14px;background:#271a0c;border-bottom:2px solid #1a1108}
.bar h1{margin:0;font-size:21px;line-height:1.2;color:#ff8040;font-weight:bold}
.bar p{margin:2px 0 0;font-size:13px;line-height:1.3;color:#b8ab92}
.bar .title{flex:1;min-width:0}
.button{flex:none;display:inline-block;padding:6px 12px;border:1px solid #1a1108;border-radius:4px;background:#ff8040;color:#1a1108;font:inherit;font-size:15px;font-weight:bold;line-height:1.2;text-decoration:none;cursor:pointer}
.button:hover{background:#ff9a66;color:#1a1108}
.button.quiet{background:#3f2a13;border-color:#6b5230;color:#ece6d6;font-weight:normal;font-size:14px}
.button.quiet:hover{border-color:#ff8040;color:#fff}
.button:disabled{background:#4a3520;border-color:#4a3520;color:#9a8a70;cursor:default}
#thread{flex:1;min-height:0;overflow-y:auto;padding:14px 14px 6px}
#thread::-webkit-scrollbar{width:10px}
#thread::-webkit-scrollbar-thumb{background:#6b5230;border-radius:5px}
#thread::-webkit-scrollbar-track{background:#2e1e0d}
.msg{display:flex;flex-direction:column;margin:0 0 12px}
.who{font-size:12px;line-height:1.2;letter-spacing:.06em;text-transform:uppercase;color:#b8ab92;margin:0 4px 3px}
.bubble{padding:8px 12px;border-radius:8px;overflow-wrap:anywhere;word-wrap:break-word}
.you{align-items:flex-end}
.you .bubble{max-width:82%;background:#5c3f1d;border:1px solid #7a5628;border-bottom-right-radius:2px;color:#f6f0e1;white-space:pre-wrap}
.helper{align-items:flex-start}
.helper .bubble{max-width:94%;background:#2b1c0d;border:1px solid #1a1108;border-left:3px solid #c8763a;border-bottom-left-radius:2px}
.answer p{margin:0 0 7px}
.answer p:last-child,.answer pre:last-child{margin-bottom:0}
.answer h1,.answer h2,.answer h3,.answer h4,.answer h5,.answer h6{margin:8px 0 4px;font-size:16px;line-height:1.3;color:#ffb27d}
.answer h1:first-child,.answer h2:first-child,.answer h3:first-child,.answer h4:first-child{margin-top:0}
.answer b{color:#fff6e4}
.answer code,.answer pre{font-family:Consolas,'Courier New',monospace;font-size:14px;background:#1a1108;border-radius:3px}
.answer code{padding:1px 4px}
.answer pre{margin:0 0 7px;padding:6px 8px;white-space:pre-wrap;overflow-wrap:anywhere}
.reply{display:none;margin:3px 4px 0;font-size:13px;color:#b8ab92}
.js .reply{display:inline-block}
.pending{color:#b8ab92;font-style:italic}
.dots{display:inline-block;margin-right:8px}
.dots i{display:inline-block;width:6px;height:6px;margin-right:3px;border-radius:50%;background:#ff8040;animation:wait 1.2s infinite ease-in-out}
.dots i:nth-child(2){animation-delay:.2s}
.dots i:nth-child(3){animation-delay:.4s}
@keyframes wait{0%,80%,100%{opacity:.25;transform:translateY(0)}40%{opacity:1;transform:translateY(-3px)}}
.empty{max-width:460px;margin:26px auto 14px;text-align:center}
.empty h2{margin:0 0 6px;font-size:22px;color:#f6f0e1}
.empty p{margin:0 0 14px;color:#cfc6b1}
.chips{display:flex;flex-wrap:wrap;justify-content:center;gap:8px}
.chip{padding:5px 12px;border:1px solid #6b5230;border-radius:14px;background:#271a0c;color:#ece6d6;font-size:15px;text-decoration:none}
.chip:hover{border-color:#ff8040;color:#fff}
.notice{margin:0 0 12px;padding:8px 12px;border:1px solid #ff8040;border-radius:6px;background:#4b2a12;color:#ffe0cc}
.ask{flex:none;margin:0;padding:10px 14px 8px;background:#271a0c;border-top:2px solid #1a1108}
.target{display:none;align-items:center;gap:8px;margin:0 0 6px;font-size:13px;color:#b8ab92}
.target b{flex:1;min-width:0;overflow:hidden;white-space:nowrap;text-overflow:ellipsis;color:#ece6d6;font-weight:normal;font-style:italic}
.target a{flex:none;text-decoration:none;font-size:18px;line-height:1;color:#b8ab92}
.row{display:flex;gap:8px}
#q{flex:1;min-width:0;padding:7px 10px;border:1px solid #6b5230;border-radius:4px;background:#1f1408;color:#f6f0e1;font:inherit}
#q:focus{outline:none;border-color:#ff8040}
#q:disabled{color:#9a8a70}
#q::placeholder{color:#8c7d64}
.fine{margin:7px 0 0;font-size:12px;line-height:1.35;color:#9c8f77}
.fine a{color:#c9b792}
</style></head><body>
<div class='bar'><div class='title'><h1>Ask for Help</h1><p>AI answers can be wrong. Check recipes in the Crafting Atlas.</p></div>[reset]</div>
<div id='thread'>[jointext(thread, "")]</div>
<form class='ask' id='ask' action='byond://?' method='get'><input type='hidden' name='src' value='\ref[src]'><input type='hidden' name='action' value='ask'><input type='hidden' name='token' value='[token]'><input type='hidden' name='turn' id='turn' value='' disabled>
<div class='target' id='target'><span>Asking only about:</span><b id='targetq'></b><a href='#' id='untarget' title='Ask about the whole conversation'>&times;</a></div>
<div class='row'><input id='q' name='question' maxlength='500' autocomplete='off' aria-label='Your question' placeholder="[followup ? "Ask a follow-up question" : "Type your question"]" value="[draft]"[locked]><button class='button' id='send' type='submit'[locked]>[waiting ? "Waiting" : (followup ? "Follow up" : "Ask")]</button></div>
<p class='fine'>Your question and your character's condition (health, mood, recent injuries, inventory, exposure and public server state) are sent to the server owner's AI service. Do not enter personal information. <a href='https://civ13.github.io/Civ13/wiki/'>Player wiki</a> &middot; <a href='https://civ13.github.io/Civ13/crafting/'>Crafting Atlas</a></p></form>
<script>
(function(){
var send='byond://[base];action=';
var thread=document.getElementById('thread'),form=document.getElementById('ask'),q=document.getElementById('q'),button=document.getElementById('send'),turn=document.getElementById('turn'),target=document.getElementById('target');
document.body.className='js';
var asked=document.querySelectorAll('.you');
if(!asked.length||document.querySelector('.notice,.pending')){thread.scrollTop=thread.scrollHeight;}
else{thread.scrollTop=Math.max(0,asked.item(asked.length-1).offsetTop-thread.offsetTop-8);}
function ready(){button.disabled=q.disabled||!q.value.trim().length;}
q.addEventListener('input',ready);ready();
if(!q.disabled){q.focus();q.setSelectionRange(q.value.length,q.value.length);}
form.addEventListener('submit',function(e){
e.preventDefault();
var text=q.value.trim();
if(!text||q.disabled){return;}
var url=send+'ask'+(turn.value?';turn='+turn.value:'')+';question='+encodeURIComponent(text);
q.disabled=true;button.disabled=true;button.textContent='Sending';
setTimeout(function(){q.disabled=false;button.textContent='Try again';ready();},8000);
window.location.href=url;
});
document.querySelectorAll('.reply').forEach(function(a){a.addEventListener('click',function(e){
e.preventDefault();
turn.value=a.getAttribute('data-turn');
document.getElementById('targetq').textContent=a.parentNode.previousElementSibling.querySelector('.bubble').textContent;
target.style.display='flex';q.placeholder='Ask about that answer';q.focus();
});});
document.getElementById('untarget').addEventListener('click',function(e){e.preventDefault();turn.value='';target.style.display='none';q.placeholder='Ask a follow-up question';q.focus();});
document.addEventListener('click',function(e){
var a=e.target.closest?e.target.closest('a'):null;
if(a&&a.href&&a.href.indexOf('https://civ13.github.io/')===0){e.preventDefault();window.location.href=send+'open;url='+encodeURIComponent(a.href);}
});
var slow=document.getElementById('pendingText');
if(slow){setTimeout(function(){slow.textContent='Still working. A long answer can take a minute';},20000);}
})();
</script></body></html>"}
