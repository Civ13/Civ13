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

/**
 * Returns TRUE when an admin href carried the right token.
 *
 * Civ13 emits admin links from 38 files and none of them carry a token yet, so
 * enforcing this today would break every "?" and "Warn" button in an admin's
 * chat log. The check therefore starts in report-only mode: a click without a
 * valid token is announced and logged so the remaining links can be found by
 * playing, but it is still allowed.
 *
 * `config.admin_href_tokens_enforced` turns enforcement on. Flip it once the link
 * producers carry `[HrefToken()]`; from then on a tokenless click is refused.
 */
/datum/admins/proc/CheckAdminHref(href, href_list)
	var/token = href_list["admin_token"]
	if (token && (token == href_token || token == GLOB.href_token))
		return TRUE
	var/reason = token ? "a bad" : "no"
	var/enforced = config && config.admin_href_tokens_enforced
	// Report-only until the server says otherwise, and always report either way: a
	// tokenless link is the interesting event, whichever way it is handled. Many
	// links in the game itself still arrive without one (they are being converted),
	// so the warning does not claim the click came from somewhere else.
	message_admins("<b>Warning:</b> [key_name_admin(usr)] clicked an admin link with [reason] authorization token. [enforced ? "The click was refused." : "The click was allowed because token enforcement is off."]", key_name_admin(usr))
	log_adminwarn("[key_name(usr)] clicked an admin link with [reason] authorization token! [href]")
	return !enforced

// ---- proc-call elevation guard -------------------------------------------------------

/// How many proc-browser calls this client is running right now. Kept on the calling
/// client (not a global) so it goes away with the client if the admin disconnects during
/// a call, and an unrelated admin's actions are never refused while one call waits.
/client/var/tmp/admin_proc_call_depth = 0

/**
 * Calls an admin-selected proc with the proc-call guard raised for the calling admin:
 * `target`'s `procname`, or the global proc when `target` is null. Returns the proc's
 * return value, or null when it stopped on an error.
 *
 * The guard depth is restored after the call however it ends, including a runtime error
 * and a callee that changes the client's depth while it runs, so a failed or sleeping
 * call cannot leave the guard raised for that admin.
 */
/proc/AdminProcCall(datum/target, procname, list/arguments)
	var/list/call_args = arguments ? arguments : list()
	var/client/C = usr?.client
	var/depth = C ? C.admin_proc_call_depth : 0
	if (C)
		C.admin_proc_call_depth = depth + 1
	var/result = null
	try
		if (target)
			result = call(target, procname)(arglist(call_args))
		else
			result = call(procname)(arglist(call_args))
	catch (var/exception/E)
		// The proc threw or hit a runtime error. Tell the admin why it stopped instead
		// of reporting a silent null.
		to_chat(usr, "<span class='warning'>[procname]() stopped: [E]</span>")
	if (C)
		C.admin_proc_call_depth = depth
	return result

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
	var/client/C = usr?.client
	return C ? C.admin_proc_call_depth > 0 : FALSE
#endif
