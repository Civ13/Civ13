// Era medicine (docs/era-medicine.md). One table, treatment_matrix.json, says
// for each ailment what players can recognise, what to do at once and which
// remedies treat it, with the research that lets a society supply each one.
// The doctor's handbook reads it here; scripts/medicine_matrix.py turns the
// same file into the wiki's medicine tables, so the two cannot drift apart.

// Loaded on first use (never an initialised global: civ13-global-init-limit).
var/global/list/treatment_matrix_data

/// Returns the treatment matrix data, loading it on first use.
/proc/treatment_matrix()
	if (isnull(treatment_matrix_data))
		var/list/L = null
		var/raw = file2text('code/modules/medicine/treatment_matrix.json')
		if (raw)
			L = json_decode(raw)
		treatment_matrix_data = islist(L) ? L : list("remedies" = list(), "ailments" = list())
	return treatment_matrix_data

// An ailment by its id or by the disease_type it describes.
/// Returns the ailment entry for key from the treatment matrix, or null.
/proc/treatment_matrix_ailment(key)
	if (!key)
		return null
	var/list/M = treatment_matrix()
	for (var/list/A in M["ailments"])
		if (A["id"] == key || A["disease"] == key)
			return A
	return null

/// Returns the remedy entry for id from the treatment matrix, or null.
/proc/treatment_matrix_remedy(id)
	var/list/M = treatment_matrix()
	var/list/R = M["remedies"]
	return islist(R) ? R[id] : null

// Whether the reader's society can make or do this. No node means anyone can,
// from the first epoch. Fixed-era maps without civilizations follow the map's
// epoch; elsewhere it is the reader's own (or their faction's) research.
/// Returns TRUE when user can supply the treatment tied to node_id on this map.
/proc/medicine_can_supply(mob/user, node_id)
	if (!node_id)
		return TRUE
	if (!map)
		return FALSE
	if (!map.civilizations)
		var/datum/research_node/N = get_research_node(node_id)
		return N && N.era_tier <= map.ordinal_age
	return research_node_known(user, node_id)

// The handbook's care advice for one ailment, filtered to what the reader can
// supply. Found-only remedies (absinthe, event supplies) are listed apart.
/// Returns the care lines for the ailment key that user can supply.
/proc/treatment_care_lines(mob/user, key)
	. = list()
	var/list/A = treatment_matrix_ailment(key)
	if (!A)
		return
	if (A["first_aid"])
		. += "First aid: [A["first_aid"]]"
	var/list/supplied = list()
	var/list/found = list()
	var/later = 0
	for (var/list/pair in A["remedies"])
		if (pair.len < 1)
			continue
		var/list/R = treatment_matrix_remedy(pair[1])
		if (!R)
			continue
		var/label = pair.len >= 2 && pair[2] ? "[R["name"]] ([pair[2]])" : "[R["name"]]"
		if (R["kind"] == "found")
			found += label
		else if (medicine_can_supply(user, R["node"]))
			supplied += label
		else
			later++
	if (supplied.len)
		. += "Care you can give: [jointext(supplied, "; ")]."
	else
		. += "No medicine you know of treats this. Rest, warmth and boiled water let the body fight it."
	if (found.len)
		. += "Also works if you have it: [jointext(found, "; ")]."
	if (later)
		. += "Later epochs and research bring [later == 1 ? "another treatment" : "more treatments"]."
	if (A["limits"])
		. += "[A["limits"]]"

// Poisons the handbook and the lab look for.
/// Returns TRUE when reagent A counts as a poison.
/proc/medicine_is_poison(datum/reagent/A)
	return istype(A, /datum/reagent/toxin) || (A.id in list("lexorin", "stoxin", "chloralhydrate", "pacid", "arsenic", "mercury"))

// Lab confirmation: what a blood sample carries, by name and dose. Blood keeps
// a record of the donor's bloodstream when drawn (trace_chem, organs/blood.dm)
// and any germs drawn with it. The laboratory centrifuge prints this when it
// spins blood (separate_batch()). Returns the report text, or null.
/// Returns the lab report text for the blood sample in sample, or null.
/proc/blood_lab_report(datum/reagents/sample)
	if (!sample)
		return null
	var/datum/reagent/blood/B = locate() in sample.reagent_list
	if (!B)
		return null
	var/list/lines = list()
	var/donor = "unknown donor"
	if (islist(B.data))
		var/mob/M = B.data["donor"]
		if (istype(M))
			donor = M.real_name || M.name
		if (B.data["blood_type"])
			lines += "Blood type: [B.data["blood_type"]]."
	var/list/found = list()
	if (islist(B.data) && B.data["trace_chem"])
		var/list/chems = params2list(B.data["trace_chem"])
		for (var/id in chems)
			var/datum/reagent/R = chemical_reagents_list[id]
			if (!R || !medicine_is_poison(R))
				continue
			var/amount = text2num(chems[id])
			if (amount > 0)
				found += "[R.name]: [round(amount, 0.1)] units in the bloodstream"
	lines += found.len ? "Poisons found:<br>[jointext(found, "<br>")]" : "No poison in the bloodstream."
	var/list/germs = list()
	for (var/germ in germ_reagent_disease)
		if (germ != "worm_eggs" && sample.get_reagent_amount(germ) > 0)
			var/list/A = treatment_matrix_ailment(germ_reagent_disease[germ])
			germs |= A ? A["name"] : germ_reagent_disease[germ]
	lines += germs.len ? "Illness confirmed: [jointext(germs, ", ")]." : "No illness found in the blood."
	return "<b>Blood test</b>: sample from [donor]<br>[jointext(lines, "<br>")]"
