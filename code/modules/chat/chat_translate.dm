// Server-side chat translation (docs/chat-translation.md, Val 2026-11-21:
// "All chat should be automatically translated to the user's configured
// language, which defaults to English").
//
// Dream Seeker's WebView2 has the browser Translator API but no language
// models, so the chat window asks the server instead. The page sends the text
// of a new line it already received (the understood, chat-tr part only) with
// the reader's language; this world asks the host's Edge translator service
// (tools/edge-translator, Microsoft Edge's on-device Translator) and answers
// that one client. Nothing is stored on disk. Off unless CHAT_TRANSLATE_URL is
// set (Val, 2026-11-21: Edge, not Ollama).

#define CHAT_TRANSLATE_MAX_CHARS 500
#define CHAT_TRANSLATE_QUEUE_LIMIT 40 // distinct texts waiting for the translator
#define CHAT_TRANSLATE_CACHE_LIMIT 1000
#define CHAT_TRANSLATE_CLIENT_PER_MINUTE 40
#define CHAT_TRANSLATE_REQUEST_TICKS 200 // abandon a call after 20 seconds
#define CHAT_TRANSLATE_FAILURE_LIMIT 3
#define CHAT_TRANSLATE_PAUSE 3000 // five minutes off after repeated failures

var/global/datum/chat_translator/chat_translator = new

// The languages the chat window offers (TRANSLATE_LANGS in chat.html).
var/global/list/chat_translate_languages = chat_translate_languages_table()
/// Returns the table of language codes and their English names offered for chat translation.
/proc/chat_translate_languages_table()
	return list(
	"en" = "English", "es" = "Spanish", "pt" = "Portuguese", "fr" = "French", "de" = "German",
	"it" = "Italian", "nl" = "Dutch", "pl" = "Polish", "ru" = "Russian", "uk" = "Ukrainian",
	"tr" = "Turkish", "sv" = "Swedish", "fi" = "Finnish", "cs" = "Czech", "ro" = "Romanian",
	"el" = "Greek", "ar" = "Arabic", "hi" = "Hindi", "id" = "Indonesian", "vi" = "Vietnamese",
	"th" = "Thai", "zh" = "Chinese", "ja" = "Japanese", "ko" = "Korean")

// Common English chat words. A line in plain letters where a quarter of the
// words are on this list is English and never reaches the translator.
var/global/list/chat_translate_english_words = chat_translate_english_words_table()
/// Returns the list of common English words used to guess whether text is already English.
/proc/chat_translate_english_words_table()
	return list(
	"the", "a", "an", "and", "or", "but", "is", "are", "was", "were", "be", "been", "am",
	"i", "you", "he", "she", "it", "we", "they", "me", "him", "her", "us", "them",
	"my", "your", "his", "its", "our", "their", "this", "that", "these", "those",
	"to", "of", "in", "on", "at", "for", "with", "from", "by", "up", "down", "out", "into",
	"what", "where", "when", "why", "how", "who", "which", "do", "does", "did", "dont",
	"have", "has", "had", "can", "cant", "will", "would", "should", "could", "not", "no",
	"yes", "yeah", "ok", "okay", "hi", "hey", "hello", "thanks", "thank", "please", "lol",
	"go", "come", "get", "got", "need", "want", "know", "just", "here", "there", "now",
	"im", "its", "whats", "lets", "some", "all", "any", "one", "if", "so", "too", "very")

// Wraps words a player said in the marker the chat window translates (chat-tr),
// or in chat-notr when this listener did not understand them. Lines without
// either marker are game messages and are never translated.
/// Wraps message in a span marking whether the reader understood it, optionally tagged with the sender.
/proc/chat_translate_mark(message, understood, sender = null, ooc_body = FALSE)
	if (!understood)
		return "<span class='chat-notr'>[message]</span>"
	var/classes = ooc_body ? "message chat-tr" : "chat-tr"
	return sender ? "<span class='[classes]' data-chat-translate-sender='[sender]'>[message]</span>" : "<span class='[classes]'>[message]</span>"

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

/datum/chat_translator
	var/tmp/list/queue = list() // keys waiting for the translator, oldest first
	var/tmp/list/waiting = list() // key -> list of list(client, id)
	var/tmp/list/cache = list() // key -> list(source, translation); translation "" when none is needed
	var/tmp/running = FALSE
	var/tmp/failures = 0
	var/tmp/paused_until = 0
	var/tmp/no_rust_g = FALSE
	var/tmp/translated = 0
	var/tmp/dropped = 0
	var/tmp/list/rate = list() // "\ref[client]" -> requests in this minute
	var/tmp/rate_window = 0

/// Returns TRUE when chat translation is configured and available.
/datum/chat_translator/proc/enabled()
	return config && istext(config.chat_translate_url) && length(config.chat_translate_url) && !no_rust_g

// Tells a chat window whether this world translates for it, and the reader's
// saved Translate chat choice. Sent once the page is ready
// (/datum/chat/proc/on_ready).
/// Tells client C's chat page its saved translation mode, language and scope.
/datum/chat_translator/proc/announce(client/C)
	if (!C)
		return
	var/datum/preferences/P = C.prefs
	var/mode = P ? chat_translate_clean_mode(P.chat_translate_mode) : ""
	var/lang = P ? chat_translate_clean_language_choice(P.chat_translate_lang) : ""
	var/scope = P ? chat_translate_clean_scope(P.chat_translate_scope) : ""
	C << output(list2params(list(mode, lang, scope)), "browser_chat:setTranslatePrefs")
	C << output(enabled() ? "1" : "0", "browser_chat:setTranslateServer")

// Translate chat (Val, 2026-11-29): "off" (no Translate buttons, nothing is
// sent), "demand" (a Translate button on lines that may be foreign) or "auto"
// (new lines are translated as they arrive). "" when not a known mode.
/// Returns mode when it is off, demand or auto, otherwise an empty string.
/proc/chat_translate_clean_mode(mode)
	return (mode in list("off", "demand", "auto")) ? mode : ""

// System is a saved choice, not a legal language for a translation request.
/// Returns lang when it is system or a known language code, otherwise an empty string.
/proc/chat_translate_clean_language_choice(lang)
	return (istext(lang) && (lang == "system" || chat_translate_languages[lang])) ? lang : ""

// The scope follows the account, but the actual speaker tags do not leave the client.
/// Returns scope when it is all or selected, otherwise an empty string.
/proc/chat_translate_clean_scope(scope)
	return (scope in list("all", "selected")) ? scope : ""

// The chat window's ?chat_translate_pref=<mode>&lang=<choice>&scope=<scope>. Saved with the
// player's preferences, so the choice follows the account to other computers.
/// Saves client C's translation mode, language and scope in their preferences.
/datum/chat_translator/proc/save_reader_choice(client/C, mode, lang, scope)
	if (!istype(C, /client) || !C.prefs)
		return
	mode = chat_translate_clean_mode(mode)
	lang = chat_translate_clean_language_choice(lang)
	if (!mode || !lang)
		return
	var/datum/preferences/P = C.prefs
	scope = chat_translate_clean_scope(scope)
	if (!scope)
		scope = P.chat_translate_scope
	if (P.chat_translate_mode == mode && P.chat_translate_lang == lang && P.chat_translate_scope == scope)
		return
	P.chat_translate_mode = mode
	P.chat_translate_lang = lang
	P.chat_translate_scope = scope
	P.save_preferences()

// A reader who turned translation off never reaches the translator, even if
// an old page still asks.
/// Returns TRUE when client C has turned chat translation off.
/datum/chat_translator/proc/reader_turned_off(C)
	if (!istype(C, /client))
		return FALSE
	var/client/reader = C
	return reader.prefs && reader.prefs.chat_translate_mode == "off"

// The page's request: chat_translate=<id>&lang=<code>&text=<plain text>.
/// Handles a translation request or setting change sent from client C's chat page.
/datum/chat_translator/proc/handle_topic(client/C, list/href_list)
	if (!C)
		return
	var/id = text2num(href_list["chat_translate"])
	var/lang = href_list["lang"]
	var/text = href_list["text"]
	if (!isnum(id) || id < 1 || id > 1000000000 || round(id) != id)
		return
	if (!istext(lang) || !chat_translate_languages[lang] || !istext(text))
		return
	// From here every request is answered, with an empty translation when
	// there is none, so the page moves on to its next line at once.
	text = clean_text(text)
	if (!text || !enabled() || world.time < paused_until || reader_turned_off(C))
		deliver_one(C, id, lang, "")
		return
	// Cached and plainly English lines cost the translator nothing, so they
	// do not count against the reader's per-minute allowance (busy chat in
	// automatic mode would otherwise use it up on English lines).
	var/key = "[lang]\n[text]"
	var/list/hit = cache[key]
	if (hit)
		deliver_one(C, id, hit[1], hit[2])
		return
	if (lang == "en" && looks_english(text))
		remember(key, "en", "")
		deliver_one(C, id, "en", "")
		return
	if (!allow(C))
		deliver_one(C, id, lang, "")
		return
	if (waiting[key])
		var/list/W = waiting[key]
		W += list(list(C, id))
		return
	if (queue.len >= CHAT_TRANSLATE_QUEUE_LIMIT)
		// Under a burst, drop the oldest waiting text rather than fall behind.
		var/oldest = queue[1]
		queue.Cut(1, 2)
		answer_all(waiting[oldest], "", "")
		waiting -= oldest
		dropped++
	queue += key
	waiting[key] = list(list(C, id))
	if (!running)
		running = TRUE
		drain()

// Rate limit per client so one window cannot flood the translator.
/// Returns TRUE when client C is under the per-minute translation request limit, and counts the request.
/datum/chat_translator/proc/allow(C)
	if (world.time >= rate_window + 600)
		rate_window = world.time
		rate.Cut()
	var/ref = "\ref[C]"
	if (rate[ref] >= CHAT_TRANSLATE_CLIENT_PER_MINUTE)
		return FALSE
	rate[ref] = rate[ref] + 1
	return TRUE

/// Returns text trimmed, length limited and flattened to one line, or null when there is nothing to translate.
/datum/chat_translator/proc/clean_text(text)
	text = copytext_char(text, 1, CHAT_TRANSLATE_MAX_CHARS + 1)
	for (var/control in list("\n", ascii2text(13), "\t"))
		text = replacetext(text, control, " ")
	text = trim(text)
	// Something to translate: a Latin letter or any non-ASCII character.
	if (!length(text) || (!findtext(text, regex(@"[A-Za-z]")) && length(text) == length_char(text)))
		return null
	return text

/// Returns TRUE when text looks like English, judged by common English words.
/datum/chat_translator/proc/looks_english(text)
	if (length(text) != length_char(text)) // accented or non-Latin letters
		return FALSE
	var/regex/word = regex(@"[A-Za-z']+", "g")
	var/total = 0
	var/common = 0
	var/position = 1
	while (word.Find(text, position))
		position = word.next
		total++
		if (lowertext(replacetext(word.match, "'", "")) in chat_translate_english_words)
			common++
	return total > 0 && common * 4 >= total

/// Stores a finished translation in the cache under key, dropping old entries when full.
/datum/chat_translator/proc/remember(key, source, translation)
	if (cache.len >= CHAT_TRANSLATE_CACHE_LIMIT)
		cache.Cut(1, CHAT_TRANSLATE_CACHE_LIMIT / 5 + 1)
	cache[key] = list(source, translation)

/// Sends one translation result for message id to client C.
/datum/chat_translator/proc/deliver_one(client/C, id, source, translation)
	if (!istype(C, /client))
		return
	C << output(list2params(list("[id]", source, translation)), "browser_chat:receiveTranslation")

/// Sends a translation to every waiting reader in list W.
/datum/chat_translator/proc/answer_all(list/W, source, translation)
	for (var/list/entry in W)
		deliver_one(entry[1], entry[2], source, translation)

/// Works through the translation queue, asking the translator for each entry and delivering answers.
/datum/chat_translator/proc/drain()
	set waitfor = FALSE
	while (queue.len && enabled() && world.time >= paused_until)
		var/key = queue[1]
		queue.Cut(1, 2)
		var/list/result = ask_translator(key)
		var/list/W = waiting[key]
		waiting -= key
		if (!result)
			answer_all(W, "", "")
			failures++
			if (failures >= CHAT_TRANSLATE_FAILURE_LIMIT)
				paused_until = world.time + CHAT_TRANSLATE_PAUSE
				failures = 0
				log_game("Chat translation: the translator did not answer [CHAT_TRANSLATE_FAILURE_LIMIT] times in a row; paused for five minutes.")
			continue
		failures = 0
		// A cold Edge language pack can return a successful but empty reply.
		// Only cache empties confirmed to already be in the target language.
		if (result[2] || findtext(key, "[result[1]]\n") == 1)
			remember(key, result[1], result[2])
		if (result[2])
			translated++
		answer_all(W, result[1], result[2])
	// Paused or switched off: answer everything still waiting.
	for (var/left in queue)
		answer_all(waiting[left], "", "")
	queue.Cut()
	waiting.Cut()
	running = FALSE

// The translator service's body for one line.
/// Returns the JSON request body asking for text to be translated into lang.
/datum/chat_translator/proc/request_body(lang, text)
	return json_encode(list("text" = text, "target" = lang))

// list(source, translation) from the service, translation "" when the line is
// already in the reader's language; null when the service did not answer.
/// Sends the queued request key to the translation service and returns the parsed reply, or null.
/datum/chat_translator/proc/ask_translator(key)
	var/split = findtext(key, "\n")
	var/lang = copytext(key, 1, split)
	var/text = copytext(key, split + 1)
	var/url = config.chat_translate_url
	if (copytext(url, -1) == "/")
		url = copytext(url, 1, -1)
	var/datum/http_request/R = new
	R.prepare(RUSTG_HTTP_METHOD_POST, "[url]/translate", request_body(lang, text), list("Content-Type" = "application/json"))
	try
		R.begin_async()
	catch
		no_rust_g = TRUE
		log_game("Chat translation: rust_g is unavailable, so the server cannot translate chat.")
		return null
	for (var/i in 1 to CHAT_TRANSLATE_REQUEST_TICKS)
		if (R.is_complete())
			break
		sleep(1)
	if (!R.is_complete())
		return null
	var/datum/http_response/response = R.into_response()
	if (response.error || response.status_code != 200)
		return null
	return parse_reply(response.body, lang, text)

/// Parses a translation service reply body. Returns the translation or null when it is unusable.
/datum/chat_translator/proc/parse_reply(body, lang, text)
	if (!istext(body))
		return null
	var/list/answer
	try
		answer = json_decode(body)
	catch
		return null
	if (!islist(answer))
		return null
	var/source = lowertext(copytext("[answer["source"]]", 1, 3))
	var/translation = trim(copytext_char("[answer["translation"]]", 1, CHAT_TRANSLATE_MAX_CHARS * 2))
	if (!findtext(source, regex(@"^[a-z]{2}$")))
		source = "und"
	if (source == lang || !length(translation) || translation == text)
		translation = ""
	return list(source, translation)

// One line for the Debug Controller.
/// Returns a one line text summary of translator state and counters.
/datum/chat_translator/proc/summary()
	return "[enabled() ? "on" : "off"], queued [queue.len], cached [cache.len], translated [translated], dropped [dropped][world.time < paused_until ? ", paused" : ""]"

#undef CHAT_TRANSLATE_MAX_CHARS
#undef CHAT_TRANSLATE_QUEUE_LIMIT
#undef CHAT_TRANSLATE_CACHE_LIMIT
#undef CHAT_TRANSLATE_CLIENT_PER_MINUTE
#undef CHAT_TRANSLATE_REQUEST_TICKS
#undef CHAT_TRANSLATE_FAILURE_LIMIT
#undef CHAT_TRANSLATE_PAUSE
