// Civ13's side of chat translation (docs/chat-translation.md, Val 2026-11-21: "All chat should be
// automatically translated to the user's configured language, which defaults to English").
//
// The shared core keeps the queue, cache, limits and the chat window's requests
// (core/core/modules/chat/chat_translate.dm). This file says where the service is, where a reader's
// choice is saved, and which anonymous sender id a speaker has. The service is the host's Edge
// translator (tools/edge-translator, Microsoft Edge's on-device Translator; Val, 2026-11-21: Edge,
// not Ollama). Off unless CHAT_TRANSLATE_URL is set.

#define CHAT_TRANSLATE_REQUEST_TICKS 200 // abandon a call after 20 seconds: a cold language pack is slow

// A tag may distinguish equal IC names without disclosing the underlying
// account, save key, reference, or a character's other displayed personas.
/mob/living/human
	var/tmp/chat_translate_persona_seed
	var/tmp/chat_translate_persona_name
	var/tmp/chat_translate_persona_token

/// Returns an anonymous per-persona translation sender id for public_name, or null when not applicable.
/mob/living/human/proc/chat_translate_ic_sender(public_name)
	if (!client || !length(public_name))
		return null
	if (!chat_translate_persona_seed)
		chat_translate_persona_seed = md5("\ref[src]:[world.realtime]:[rand(1, 1000000000)]:[rand(1, 1000000000)]")
	if (chat_translate_persona_name != public_name)
		chat_translate_persona_name = public_name
		chat_translate_persona_token = "ic_[md5("[chat_translate_persona_seed]:[public_name]")]"
	return chat_translate_persona_token

/// Returns the translation sender id for an OOC speaker called public_name, or null.
/proc/chat_translate_ooc_sender(public_name)
	var/sender = ckey(public_name)
	return length(sender) ? "ooc_[sender]" : null

/datum/chat_translator/civ13/enabled()
	url = config && length(config.chat_translate_url) ? config.chat_translate_url : null
	return ..()

/datum/chat_translator/civ13/post(body)
	var/service = copytext(url, -1) == "/" ? copytext(url, 1, -1) : url
	return core_http_request(RUSTG_HTTP_METHOD_POST, "[service]/translate", body, list("Content-Type" = "application/json"), CHAT_TRANSLATE_REQUEST_TICKS, "translator")

// The Translate chat choice is saved with the player's preferences, so it follows the account to
// other computers.
/datum/chat_translator/civ13/reader_choice(client/C)
	var/datum/preferences/P = istype(C, /client) ? C.prefs : null
	return P ? list(P.chat_translate_mode, P.chat_translate_lang, P.chat_translate_scope) : ..()

/datum/chat_translator/civ13/save_choice(client/C, mode, lang, scope)
	var/datum/preferences/P = istype(C, /client) ? C.prefs : null
	if (!P)
		return
	P.chat_translate_mode = mode
	P.chat_translate_lang = lang
	P.chat_translate_scope = scope
	P.save_preferences()

#undef CHAT_TRANSLATE_REQUEST_TICKS
