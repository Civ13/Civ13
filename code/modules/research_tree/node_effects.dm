// ============================================================
// Research Tree - standing effects of late nodes (Val, 2026-11-12)
// ------------------------------------------------------------
// Some late nodes unlock few or no recipes. On book-research worlds a
// character who has studied one of them also gains a standing benefit, so
// every late chapter is worth reading. Knowledge is personal: the benefit
// follows the character who knows the node, not their faction.
// ============================================================

// Metal tools and weapons forged by someone who knows Alloys last longer.
#define NODE_EFFECT_ALLOY_DURABILITY 1.3
// Extra harvest fraction for a farmer who knows Advanced Agriculture.
#define NODE_EFFECT_FARM_YIELD 0.25
// Surgery step success multiplier for a surgeon who knows Anesthetic Surgery.
#define NODE_EFFECT_SURGERY_QUALITY 1.15
// Surgery step time multiplier for a surgeon who knows Modern Medicine.
#define NODE_EFFECT_SURGERY_TIME 0.75
// Chance multiplier of catching an illness for someone who knows Public Health.
#define NODE_EFFECT_DISEASE_CHANCE 0.5
// Soil nutrition a farmer who knows Soil Science returns to the plot at harvest.
#define NODE_EFFECT_SOIL_RETURN 30
// Extra harvest fraction for a farmer who knows Crop Breeding.
#define NODE_EFFECT_BREEDING_YIELD 0.25
// Flight fuel multiplier for a pilot who knows Aviation & Rocketry.
#define NODE_EFFECT_FLIGHT_FUEL 0.75

// node id => what knowing it does, shown in the research windows.
var/global/list/research_node_effects = list(
	"alloys" = "Metal tools and weapons you forge last 30% longer.",
	"advanced_agriculture" = "Your harvests give 25% more crop and seed.",
	"anesthetic_surgery" = "Your patients lie still: each surgery step is 15% more likely to succeed.",
	"modern_medicine" = "You finish each surgery step a quarter faster.",
	"public_health" = "You are half as likely to catch an illness from people nearby or from poor hygiene.",
	"aviation_rocketry" = "Aircraft you pilot burn a quarter less fuel in the air.",
	"soil_science" = "Your harvests leave the soil richer, so the same plot can be sown again sooner.",
	"crop_breeding" = "Your harvests give a further 25% more crop and seed.")

// The effect line for the research windows, or null off book-research worlds.
/// Returns the effect text of research node node_id, or null when book research is off.
/proc/research_node_effect_text(node_id)
	if (!map || !map.book_research_enabled())
		return null
	return research_node_effects[node_id]

// Whether this character holds a node's standing effect. Agent characters are
// exempt from personal knowledge, so they have studied nothing and gain none.
/// Returns TRUE when this human knows node_id and it has a gameplay effect.
/mob/living/human/proc/has_node_effect(node_id)
	if (!map || !map.book_research_enabled() || !(node_id in research_node_effects))
		return FALSE
	return !recipe_knowledge_exempt() && knows_recipe_node(node_id)

/// Returns TRUE when user is a human with the effect of research node node_id.
/proc/mob_has_node_effect(mob/user, node_id)
	var/mob/living/human/H = user
	return istype(H) && H.has_node_effect(node_id)

// Alloys: called for every crafted item; only metal material tools gain.
/// Applies the alloy durability bonus to crafted metal weapons made by user. Returns TRUE when applied.
/proc/apply_crafting_node_effects(mob/user, atom/crafted)
	var/obj/item/weapon/material/M = crafted
	if (!istype(M) || !M.material || M.unbreakable || M.maxhealth <= 0)
		return FALSE
	if (!istype(M.material, /material/steel) && !istype(M.material, /material/iron) && !istype(M.material, /material/bronze))
		return FALSE
	if (!mob_has_node_effect(user, "alloys"))
		return FALSE
	M.maxhealth = round(M.maxhealth * NODE_EFFECT_ALLOY_DURABILITY)
	M.health = M.maxhealth
	return TRUE

// Advanced Agriculture: added to the farming skill's harvest bonus.
/// Returns the extra farming yield for user from their known research.
/proc/farming_node_bonus(mob/user)
	. = mob_has_node_effect(user, "advanced_agriculture") ? NODE_EFFECT_FARM_YIELD : 0
	if (mob_has_node_effect(user, "crop_breeding"))
		. += NODE_EFFECT_BREEDING_YIELD

// Soil Science: a harvest gives some nutrition back to the plot it grew on.
/// Returns some soil nutrition to dirt D for user when they know soil science. Returns TRUE when applied.
/proc/soil_node_return(mob/user, turf/floor/dirt/D)
	if (!istype(D) || !mob_has_node_effect(user, "soil_science"))
		return FALSE
	D.soil_nutrition = min(D.max_soil_nutrition, D.soil_nutrition + NODE_EFFECT_SOIL_RETURN)
	return TRUE

// Anesthetic Surgery / Modern Medicine: surgeon-side scales.
/// Returns the surgery quality multiplier for user from research.
/proc/surgery_node_quality(mob/user)
	return mob_has_node_effect(user, "anesthetic_surgery") ? NODE_EFFECT_SURGERY_QUALITY : 1

/// Returns the surgery time multiplier for user from research.
/proc/surgery_node_time(mob/user)
	return mob_has_node_effect(user, "modern_medicine") ? NODE_EFFECT_SURGERY_TIME : 1

// Public Health: scales the chance of catching a contagious illness.
/// Returns the multiplier on disease chance for this human from public health research.
/mob/living/human/proc/disease_node_scale()
	return has_node_effect("public_health") ? NODE_EFFECT_DISEASE_CHANCE : 1

// Aviation & Rocketry: scales fuel burnt in the air.
/// Returns the flight fuel use multiplier for pilot from research.
/proc/flight_fuel_node_scale(mob/pilot)
	return mob_has_node_effect(pilot, "aviation_rocketry") ? NODE_EFFECT_FLIGHT_FUEL : 1

#undef NODE_EFFECT_ALLOY_DURABILITY
#undef NODE_EFFECT_FARM_YIELD
#undef NODE_EFFECT_SURGERY_QUALITY
#undef NODE_EFFECT_SURGERY_TIME
#undef NODE_EFFECT_DISEASE_CHANCE
#undef NODE_EFFECT_FLIGHT_FUEL
#undef NODE_EFFECT_SOIL_RETURN
#undef NODE_EFFECT_BREEDING_YIELD
