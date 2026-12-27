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

// Strength by era, Stone Age first; smooth curve with Digital floor at 0.42x.
/proc/magic_era_table()
	var/static/list/fallback
	if(!fallback)
		fallback = list(1.35, 1.28, 1.15, 1.00, 0.86, 0.74, 0.64, 0.56, 0.48, 0.42)
	var/list/L = magic_balance("era_strength") // repository_tiers.dm
	if (!islist(L) || L.len != fallback.len)
		return fallback
	for (var/v in L)
		if (!isnum(v) || v <= 0)
			return fallback
	return L

// Cost multiplier by era, capping Digital Age at 2.00x instead of 2.86x.
/proc/magic_era_cost_table()
	var/static/list/fallback
	if(!fallback)
		fallback = list(0.90, 0.94, 0.97, 1.00, 1.12, 1.25, 1.40, 1.58, 1.78, 2.00)
	var/list/L = magic_balance("era_cost_mult")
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

/proc/magic_era_cost_mult(age = null)
	if (!isnum(age))
		age = map ? map.ordinal_age : 3
	var/list/T = magic_era_cost_table()
	return T[clamp(round(age), 0, T.len - 1) + 1]

/proc/magic_era_power(amount)
	return isnum(amount) ? amount * magic_era_mult() : amount

/proc/magic_era_cost(amount, protective = FALSE, obj/structure/altar/A = null)
	if (!isnum(amount))
		return amount
	var/mult = magic_era_cost_mult()
	// Grade >= 3 and Standing >= 2 temples shield 33% of era surcharge above 1.0x
	// strictly for defensive, healing, and sanctuary acts.
	if (protective && mult > 1 && istype(A) && A.religion && A.religion != "none")
		if (faith_house_grade(A.religion) >= 3 && A.arcane_altar_standing() >= 2)
			mult = 1 + (mult - 1) * 0.67
	return amount * mult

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
