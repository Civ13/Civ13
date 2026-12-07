// ============================================================
// Magic and the land's era (taboo magic plan, PR 3). Hidden mechanic: keep it
// out of changelog lines, the wiki and the public Crafting Atlas.
// ------------------------------------------------------------
// Magic is strongest where a land's era is lowest. Each land keeps its own
// era (map.ordinal_age: 0 Stone Age to 9 Digital Age, era_loss.dm), and
// magic_era_mult() turns it into one multiplier that every magic system uses:
//   magic_era_power(x) - effect strength or duration, multiplied
//   magic_era_cost(x)  - charge and body costs, divided
// Covered: Beseech invocations (strength and the caster's body cost), Imbue
// charges, blessing raises (fixed at the strength of the land where the
// blessing is given) and blessed tool speed, Unbinding drain, repository
// capacity, and ward and law drain. Taboo powers use the same helpers as they
// land. The table lives in config/magic_law_balance.json ("era_strength"); no
// number is ever shown to players, who only feel it on arrival.
// ============================================================

// Strength by era, Stone Age first; the floor keeps magic working, weakly.
/proc/magic_era_table()
	var/static/list/fallback
	if(!fallback)
		fallback = list(1.5, 1.4, 1.25, 1.0, 0.85, 0.7, 0.6, 0.5, 0.4, 0.35)
	var/list/L = magic_balance("era_strength") // repository_tiers.dm
	if (!islist(L) || L.len != fallback.len)
		return fallback
	for (var/v in L)
		if (!isnum(v) || v <= 0)
			return fallback
	return L

/proc/magic_era_mult(age = null)
	if (!isnum(age))
		age = map ? map.ordinal_age : 3
	var/list/T = magic_era_table()
	return T[clamp(round(age), 0, T.len - 1) + 1]

/proc/magic_era_power(amount)
	return isnum(amount) ? amount * magic_era_mult() : amount

/proc/magic_era_cost(amount)
	return isnum(amount) ? amount / magic_era_mult() : amount

// Flavour on arrival in a land, for anyone a god has touched. No numbers.
/mob/living/human/proc/magic_era_felt()
	if (!divine_patron && !length(divine_known) && !arcane_renounced)
		return
	var/mult = magic_era_mult()
	var/line
	if (mult >= 1.4)
		line = "The air here hums. Old powers lie close under the skin of this land."
	else if (mult >= 1.2)
		line = "Something old stirs here. Prayer comes easily."
	else if (mult >= 1)
		line = null
	else if (mult >= 0.7)
		line = "The noise of this land's work dulls the old powers a little."
	else if (mult >= 0.5)
		line = "Engines and print crowd this land. Prayer feels thin here."
	else
		line = "This land has all but forgotten the old powers. They answer faintly."
	if (line)
		to_chat(src, SPAN_NOTICE("<i>[line]</i>"))
