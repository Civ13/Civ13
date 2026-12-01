// Gameplay balance, not a model of real immunology.
// Bodies slowly learn to fight what they are exposed to: an illness builds
// resistance to itself while it runs, enough resistance clears it and keeps
// it away for a while, and repeated doses of a poison hurt less over time.
// One call per existing /process/mob tick (nominally one second).

// Resistance runs 0-100 per illness. At 100 the body clears the illness.
#define IMMUNITY_FULL 100
// While resistance stays at or above this, a new infection never takes hold.
#define IMMUNITY_PROTECTS 50
// Untreated, resistance reaches 100 after about 33 minutes of active play,
// half that while resting in bed.
// A continuous medicine course is much faster (normally three minutes).
#define IMMUNITY_GAIN_UNTREATED 0.05
// While medicine supports the body, resistance reaches 100 in about 11
// minutes even if courses keep being interrupted.
#define IMMUNITY_GAIN_TREATED 0.15
// Protection fades: 100 drops below 50 after about 55 minutes of play.
#define IMMUNITY_DECAY 0.015

// Poison tolerance: exposure is the units of that poison the body has
// processed. Damage falls by up to half, reaching a quarter off at 30 units.
#define POISON_TOLERANCE_MAX_REDUCTION 0.5
#define POISON_TOLERANCE_HALF 30
#define POISON_TOLERANCE_CAP 200
#define POISON_TOLERANCE_DECAY 0.005

/// Returns TRUE when catching the disease kind builds lasting immunity.
/mob/living/human/proc/builds_disease_immunity(kind)
	var/static/list/immune_diseases = list("flu", "plague", "typhus", "malaria", "cholera")
	return kind in immune_diseases

/// Returns how much resistance this human has built up against disease kind.
/mob/living/human/proc/disease_resistance_to(kind)
	if (!(kind in disease_resistance))
		return 0
	return disease_resistance[kind]

// TRUE while recent resistance keeps this illness from taking hold.
/// Returns TRUE when this human has built enough resistance to be protected from disease kind.
/mob/living/human/proc/resists_disease(kind)
	return builds_disease_immunity(kind) && disease_resistance_to(kind) >= IMMUNITY_PROTECTS

// How likely this person is to catch an illness from one exposure, as a
// multiplier on that route's base chance; 0 when it cannot take hold. Every
// natural route (people nearby, sneezes, fleas, filth) shares this, so the
// immune traits, research and partial resistance count the same everywhere.
/// Returns a scale for the chance of catching disease kind, 0 when this human cannot catch it.
/mob/living/human/proc/infection_chance_scale(kind)
	if (disease || droid || orc || crab || inducedSSD || (status_flags & GODMODE))
		return 0
	if ((kind in disease_immunity) || resists_disease(kind) || immunization_protects(kind))
		return 0
	var/scale = disease_node_scale()
	if (find_trait("Weak Immune System"))
		scale *= 2
	if (find_trait("Strong Immune System"))
		scale *= 0.2
	// Resistance below the protective level still lowers the odds.
	if (builds_disease_immunity(kind))
		scale *= max(0, 1 - disease_resistance_to(kind) / IMMUNITY_PROTECTS)
	return scale

// Returns TRUE when it cleared the current illness this tick.
/// Runs this human's immune response each tick, building resistance against a disease they are fighting.
/mob/living/human/proc/handle_immunity()
	if (inducedSSD || (status_flags & GODMODE))
		return FALSE
	var/fighting = disease && builds_disease_immunity(disease_type) ? disease_type : null

	// Empty ordinary lists have nothing to decay or remove. Keep unusual
	// non-list values on the original path.
	var/list/faded
	if (!islist(disease_resistance) || disease_resistance.len)
		faded = list()
		for (var/kind in disease_resistance)
			if (kind == fighting)
				continue
			disease_resistance[kind] = max(0, disease_resistance[kind] - IMMUNITY_DECAY)
			if (disease_resistance[kind] <= 0)
				faded += kind
		disease_resistance -= faded

	if (!islist(poison_exposure) || poison_exposure.len)
		faded = list()
		for (var/id in poison_exposure)
			poison_exposure[id] = max(0, poison_exposure[id] - POISON_TOLERANCE_DECAY)
			if (poison_exposure[id] <= 0)
				faded += id
		poison_exposure -= faded

	if (!fighting)
		disease_resist_checked = "none"
		return FALSE

	var/resistance = disease_resistance_to(fighting)
	if (disease_resist_checked != fighting)
		// First tick of a new infection, however it was caught.
		disease_resist_checked = fighting
		if (resists_disease(fighting))
			clear_disease()
			to_chat(src, SPAN_NOTICE("You feel a passing chill, but your body has fought this illness before and shakes it off."))
			return TRUE

	var/gain = disease_treatment > 0 ? IMMUNITY_GAIN_TREATED : IMMUNITY_GAIN_UNTREATED
	if (resting_in_bed())
		gain *= 2 // Bed rest lets the body fight twice as hard.
	var/updated = min(IMMUNITY_FULL, round(resistance + gain, 0.001))
	disease_resistance[fighting] = updated
	if (resistance < IMMUNITY_PROTECTS && updated >= IMMUNITY_PROTECTS)
		to_chat(src, SPAN_NOTICE("Your body is starting to fight off the illness."))
	if (updated >= IMMUNITY_FULL)
		clear_disease()
		bodytemperature = min(bodytemperature, species.body_temperature)
		to_chat(src, "<big><font color='#3d9e3d'><b>Your body has fought off the illness.</b> You feel much better, and it won't take hold again for a while.</font></big>")
		return TRUE
	return FALSE

// Damage multiplier for a dose of poison; removed > 0 also records the dose.
/// Returns how well this mob tolerates a poison, as a multiplier. 1 by default.
/mob/living/proc/poison_tolerance(id, removed, poison_name)
	return 1

/mob/living/human/poison_tolerance(id, removed, poison_name)
	var/exposure = (id in poison_exposure) ? poison_exposure[id] : 0
	var/factor = 1 - POISON_TOLERANCE_MAX_REDUCTION * exposure / (exposure + POISON_TOLERANCE_HALF)
	if (removed > 0)
		var/updated = min(POISON_TOLERANCE_CAP, exposure + removed)
		poison_exposure[id] = updated
		if (exposure < POISON_TOLERANCE_HALF && updated >= POISON_TOLERANCE_HALF)
			to_chat(src, SPAN_NOTICE("Your body is getting used to [poison_name ? poison_name : "this poison"]."))
	return factor

#undef IMMUNITY_FULL
#undef IMMUNITY_PROTECTS
#undef IMMUNITY_GAIN_UNTREATED
#undef IMMUNITY_GAIN_TREATED
#undef IMMUNITY_DECAY
#undef POISON_TOLERANCE_MAX_REDUCTION
#undef POISON_TOLERANCE_HALF
#undef POISON_TOLERANCE_CAP
#undef POISON_TOLERANCE_DECAY
