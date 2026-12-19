// Admin href tokens: the per-admin secret that every admin panel and variable
// viewer link carries, so a link an admin did not click cannot act as them.
//
// BYOND delivers a Topic() call for any hyperlink an admin's browser window
// shows, including links on a page somebody else wrote. Without a token, a
// `byond://?_src_=vars;...` link in a tooltip, a help page or a crafted memo makes
// the admin perform that action with their own rights and no way to notice. This
// is the same shape as the cross-site request forgery OWASP describes, and the
// mitigation is the same: a secret only the server and the real page know.
//
// Ported from Pocket Stronghold 13's `HrefToken()`, with two differences:
//
// - the token comes from rust-g's ChaCha20 CSPRNG, not `rand()`. A token must be
//   unguessable; `rand()` in Dream Maker is seeded from `random_seed`, which is
//   itself `rand(1, 1e9)`, so its output is not a secure random value.
// - a missing or wrong token is announced to the admins as well as logged, so a
//   real attempt is visible rather than silently dropped.

/// The most link kinds announced in one round while enforcement is off. The kind comes
/// from the link itself, so the list of them must not be allowed to grow without end.
#define ADMIN_HREF_REPORT_LIMIT 300

/// The token every admin link carries, for a click that has no admin of its own.
GLOBAL_VAR_INIT(href_token, GenerateToken())
GLOBAL_PROTECT(href_token)

/**
 * Returns a fresh unguessable token: 32 bytes from rust-g's CSPRNG as 64 hex
 * characters, or a weaker `rand()` token when rust-g is not loaded.
 */
/proc/GenerateToken()
	try
		var/token = rustg_csprng_chacha20(RUSTG_RNG_FORMAT_HEX, 32)
		// The library reports failure as a string rather than throwing.
		if (istext(token) && length(token) == 64 && !findtext(token, "ERROR"))
			return token
	catch
		// call_ext raises a runtime error when rust_g is missing (CI fixtures, fresh
		// checkouts); fall through to the marked weak token instead.
	. = ""
	for (var/i in 1 to 32)
		. += "[rand(10)]"
	return "weak:[.]"

/**
 * The raw token to embed for the current click. An admin gets their own, so a
 * token leaked from one admin's window is of no use to another; anything without
 * a holder falls back to the round's token.
 */
/proc/RawHrefToken()
	var/datum/admins/holder = usr?.client?.holder
	if (holder?.href_token)
		return holder.href_token
	return GLOB.href_token

/// Returns the `admin_token=` fragment to append to a `byond://` href.
/proc/HrefToken()
	return "admin_token=[RawHrefToken()]"

/// As `HrefToken()`, as a hidden form field for pages that submit a form.
/proc/HrefTokenFormField()
	return "<input type='hidden' name='admin_token' value='[RawHrefToken()]'>"

/// The link kinds already announced this round while enforcement is off; made on first use.
var/global/list/admin_href_reported_kinds

/**
 * Names the action an admin link asks for: its first key that is not routing or the
 * token, such as "adminmoreinfo" or "datumedit". The key comes from the link, so it
 * is cut short and made safe to show before it goes anywhere near a chat window.
 */
/proc/AdminHrefKind(list/href_list)
	for (var/key in href_list)
		if (key == "_src_" || key == "src" || key == "admin_token")
			continue
		return html_encode(copytext("[key]", 1, 41))
	return "no action"

/**
 * Returns TRUE when an admin href carried the right token.
 *
 * Civ13 emits admin links from 38 files and most of them carry no token yet, so
 * enforcing this today would break every "?" and "Warn" button in an admin's
 * chat log. The check therefore starts in report-only mode: a click without a
 * valid token is still allowed, and each kind of link is announced to the admins
 * once a round so the remaining links can be found by playing. Once, because the
 * variable viewer alone sends such a click every time an admin opens or edits
 * something, and an announcement for each would bury the admin log and its
 * Discord copy.
 *
 * `config.admin_href_tokens_enforced` turns enforcement on. Flip it once the link
 * producers carry `[HrefToken()]`; from then on a tokenless click is refused, and
 * every refusal is announced.
 */
/datum/admins/proc/CheckAdminHref(href, href_list)
	var/token = href_list["admin_token"]
	if (token && (token == href_token || token == GLOB.href_token))
		return TRUE
	var/reason = token ? "a bad" : "no"
	var/kind = AdminHrefKind(href_list)
	// The file log (when admin warnings are logged) keeps every such click either way.
	log_adminwarn("[key_name(usr)] clicked an admin link ([kind]) with [reason] authorization token! [href]")
	if (config && config.admin_href_tokens_enforced)
		message_admins("<b>Warning:</b> [key_name_admin(usr)] clicked an admin link ([kind]) with [reason] authorization token. The click was refused.", key_name_admin(usr))
		return FALSE
	// Many links in the game itself still arrive without a token (they are being
	// converted), so the warning does not claim the click came from somewhere else.
	LAZYINITLIST(admin_href_reported_kinds)
	var/report_key = "[reason] [kind]"
	if (!admin_href_reported_kinds[report_key] && admin_href_reported_kinds.len < ADMIN_HREF_REPORT_LIMIT)
		admin_href_reported_kinds[report_key] = TRUE
		message_admins("<b>Warning:</b> [key_name_admin(usr)] clicked an admin link ([kind]) with [reason] authorization token. It was allowed because token enforcement is off. Each kind of link is reported once a round.", key_name_admin(usr))
	return TRUE

// ---- proc-call elevation guard -------------------------------------------------------

/**
 * Calls an admin-selected proc with the proc-call guard raised for the calling admin:
 * `target`'s `procname`, or the global proc when `target` is null. Returns the proc's
 * return value, or null when the call could not be made.
 *
 * The guard depth lives on the calling admin's own datum (/datum/admins), which is not
 * editable in the variable viewer, and is scoped to that admin so an unrelated admin's
 * actions are never refused while one call waits. It is restored after the call however
 * it ends, including a callee that changes the depth while it runs; client/Del() clears
 * it if the admin disconnects during a call and the proc is cut off.
 *
 * The call itself is made by AdminProcCallRaw() and deliberately not inside a try
 * block. A runtime error in the call (a proc that does not exist, arguments that do
 * not fit) ends only that helper, so the depth is still restored here. A try block
 * would do that too, but it would also change what the called proc does: an error
 * deep inside it would abort every proc between the error and this one, where in
 * normal play each caller carries on, and the error would never reach the runtime log.
 */
/proc/AdminProcCall(datum/target, procname, list/arguments)
	var/list/call_args = arguments ? arguments : list()
	var/datum/admins/holder = usr?.client?.holder
	var/depth = holder ? max(0, holder.admin_proc_call_depth) : 0
	if (holder)
		holder.admin_proc_call_depth = depth + 1
	var/result = AdminProcCallRaw(target, procname, call_args)
	if (holder)
		holder.admin_proc_call_depth = depth
	return result

/**
 * Makes the call for AdminProcCall() and nothing else; see there for why it is a proc
 * of its own. A global proc is found by its name ("explosion") or its full path
 * ("/proc/explosion"): BYOND's call() only takes the path, so a bare name is given one.
 */
/proc/AdminProcCallRaw(datum/target, procname, list/call_args)
	if (target)
		return call(target, procname)(arglist(call_args))
	var/global_proc = text2path(findtext("[procname]", "/") == 1 ? "[procname]" : "/proc/[procname]")
	if (!global_proc)
		to_chat(usr, "<span class='warning'>There is no global proc named [html_encode("[procname]")].</span>")
		return null
	return call(global_proc)(arglist(call_args))

/**
 * Returns TRUE when the proc now running was started by an admin through the proc
 * browser rather than by the game itself.
 *
 * A non-coder admin can call `New()` and other privileged procs from that browser.
 * Anything that grants rights, makes an admin or moves authority around checks this
 * first, so a proc call cannot be used to escalate.
 */
/proc/IsAdminAdvancedProcCall()
#ifdef TESTING
	return FALSE
#else
	var/datum/admins/holder = usr?.client?.holder
	return holder ? holder.admin_proc_call_depth > 0 : FALSE
#endif

#undef ADMIN_HREF_REPORT_LIMIT
