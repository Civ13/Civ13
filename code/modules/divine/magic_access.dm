// ============================================================
// Who may take part in magic (Val, 2026-12-01). Hidden mechanic: keep it out of
// changelog lines, the wiki and anything a player sees.
// ------------------------------------------------------------
// On persistent worlds any player whose account is verified through Discord
// (account_verified(), the approved list the Verify Discord verb fills) may
// follow a god, use Beseech, read sealed advancement notes and gain the magic
// skill. There is no separate magic whitelist any more. A character whose
// account is not verified keeps whatever is saved on it; it is suspended, not
// deleted, and comes back as soon as the account is verified.
// ============================================================

// Only persistent worlds are gated; TDM maps keep their own wizard jobs.
/proc/magic_access_applies()
	return map && map.persistence

// Whether a player key may take part in magic (a repository's keepers, say).
/proc/magic_key_allowed(key)
	key = ckey(key)
	return length(key) && account_verified(key)

// The player key a character belongs to, played or not.
/mob/living/human/proc/magic_key()
	if (client)
		return client.ckey
	if (istext(persistence_owner_ckey) && length(persistence_owner_ckey))
		return ckey(owner_key_account(persistence_owner_ckey))
	return ckey

/mob/living/human/proc/magic_allowed()
	if (divine_avatar_god) // divine_avatar.dm: a god's avatar uses no repositories or magic
		return FALSE
	if (!magic_access_applies())
		return TRUE
	if (divine_is_own_god()) // repository_nations.dm: a god playing their own follower
		return TRUE
	return magic_key_allowed(magic_key())
