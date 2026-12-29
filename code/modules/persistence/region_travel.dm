// Region travel: moves a player's character, with simple belongings, to a peer
// region of the same group (shard_group.dm) through the transfer agent
// (transfer_bridge.dm). Inert unless the bridge is on and the gate's
// destination is one of its peers.
//
// The character travels as a payload: identity, looks, skills, hunger and
// thirst, and a list of items that can be rebuilt exactly (allowlisted stacks
// by kind and amount, untouched items of the carry families by type, magazines
// by round count; see region_travel_item_kind; worn material tools and
// weapons and filled bags: region_travel_gear.dm). Anything else must be
// left behind first, so nothing is lost or copied on the way. While the agent
// records the escrow the body and its items wait inside the gate; once it is
// recorded they are removed and the player is sent to the destination server.
// The destination builds the body at a gate or a late-join point, owned by the
// player's key, and hands it over when that key logs in. A refused transfer
// comes back the same way at the source. Trips are journaled by the agent, so
// they complete in seconds; a world that reloads an older save replays them.

#define REGION_TRAVEL_PAYLOAD_MAX 131072
#define REGION_TRAVEL_FLAVOR_MAX 8192
// A crossing ship's record rides with one crew member (naval/ship_crossing.dm).
#define REGION_TRAVEL_SHIP_PAYLOAD_MAX 393216
// One party's payloads together, as sent: under the transfer agent's 1 MiB
// request limit (tools/transfer_storage/agent.py), with room for the rest.
#define REGION_TRAVEL_PARTY_MAX 1000000
#define REGION_TRAVEL_ITEMS_MAX 40

var/global/list/region_gates = list()

// Saved: a body that arrived and has not been claimed yet.
/mob/living/human/var/region_arrival_pending = FALSE
/mob/living/human/var/tmp/pending_ship_arrival_save = FALSE

var/global/list/region_travel_slots = region_travel_slots_table()
/proc/region_travel_slots_table()
	return list(
	"back" = slot_back, "mask" = slot_wear_mask, "belt" = slot_belt, "id" = slot_wear_id,
	"l_ear" = slot_l_ear, "r_ear" = slot_r_ear, "eyes" = slot_eyes, "gloves" = slot_gloves,
	"head" = slot_head, "shoes" = slot_shoes, "suit" = slot_wear_suit, "uniform" = slot_w_uniform,
	"l_store" = slot_l_store, "r_store" = slot_r_store,
	"l_hand" = slot_l_hand, "r_hand" = slot_r_hand, "shoulder" = slot_shoulder)

// Coins travel by kind and amount; preset-amount subtypes rebuild as the base.
var/global/list/region_travel_coins = list(
	"copper_coin" = /obj/item/stack/money/coppercoin,
	"silver_coin" = /obj/item/stack/money/silvercoin,
	"gold_coin" = /obj/item/stack/money/goldcoin)

var/global/list/region_travel_look_vars = list("r_hair", "g_hair", "b_hair", "h_style", "r_facial", "g_facial", "b_facial", "f_style", "h_growth", "f_growth", "r_eyes", "g_eyes", "b_eyes", "s_tone", "r_skin", "g_skin", "b_skin")

// Medical stacks travel by kind and amount, like materials. Exact types only.
var/global/list/region_travel_stack_goods = list(
	"willow_bark" = /obj/item/stack/willow_bark,
	"bruise_pack" = /obj/item/stack/medical/bruise_pack,
	"gauze" = /obj/item/stack/medical/bruise_pack/gauze,
	"advanced_bruise_pack" = /obj/item/stack/medical/advanced/bruise_pack,
	"advanced_ointment" = /obj/item/stack/medical/advanced/ointment,
	"splint" = /obj/item/stack/medical/splint)

// Item families that travel by type besides clothing: packaged food and
// medicine (only untouched, see region_travel_item_pristine), common tools and
// unloaded projectile guns. Magazines travel as "ammo:<type>" with a round count.
var/global/list/region_travel_carry_types = list(
	/obj/item/weapon/reagent_containers/food/snacks,
	/obj/item/weapon/reagent_containers/food/drinks/can,
	/obj/item/weapon/reagent_containers/food/drinks/bottle/plastic,
	/obj/item/weapon/reagent_containers/syringe,
	/obj/item/weapon/reagent_containers/pill,
	/obj/item/weapon/crowbar,
	/obj/item/weapon/wrench,
	/obj/item/weapon/screwdriver,
	/obj/item/weapon/wirecutters,
	/obj/item/weapon/weldingtool,
	/obj/item/weapon/hammer,
	/obj/item/weapon/gun/projectile)

// How an item travels: "stack:<kind>" for an allowlisted stack, "ammo:<type>"
// for a magazine of its own rounds, "type" for an empty item of an allowed
// family, or null when it cannot travel.
/proc/region_travel_item_kind(obj/item/I)
	if(!istype(I)) return null
	if(istype(I, /obj/item/weapon/book/node_compendium))
		var/obj/item/weapon/book/node_compendium/C = I
		var/kind = "compendium:[json_encode(C.node_ids)]"
		// The compact record carries only the subjects. Illustrated or annotated books need a whole-item record.
		return !length(C.contents) && !C.dat && !length(C.drawings) && recipe_compendium_wire_ids(kind) ? kind : null
	if(istype(I, /obj/item/weapon/book/node_book))
		var/obj/item/weapon/book/node_book/B = I
		return valid_recipe_node_id(B.node_id) && !length(B.contents) && !B.dat && !length(B.drawings) ? "node:[B.node_id]" : null
	if(istype(I, /obj/item/stack))
		// Stone keeps the land it was found on (stone_origin.dm), once every
		// region can read it (stone_travel_writes_origin).
		if(istype(I, /obj/item/stack/material/stone) && !length(I.contents))
			var/obj/item/stack/material/stone/stone = I
			if(!stone_travel_writes_origin())
				return "stack:stone"
			return "stack:stone@[stone_origin_valid(stone.origin) ? stone.origin : ""]"
		if(region_travel_quarry_stack(I.type) && !length(I.contents))
			return "stack:quarry:[I.type]"
		var/kind = transfer_trade_kind(I)
		if(kind) return "stack:[kind]"
		for(var/coin in region_travel_coins)
			if(istype(I, region_travel_coins[coin])) return "stack:[coin]"
		for(var/good in region_travel_stack_goods)
			if(I.type == region_travel_stack_goods[good]) return "stack:[good]"
		return null
	if(istype(I, /obj/item/ammo_magazine))
		return isnull(region_travel_ammo_count(I)) ? null : "ammo:[I.type]"
	if(region_travel_type_allowed(I.type) && !length(I.contents) && region_travel_item_pristine(I))
		return "type"
	return null

/proc/region_travel_type_allowed(path)
	if(ispath(path, /obj/item/clothing))
		// Clothing that stores things carries state that does not travel.
		return !ispath(path, /obj/item/clothing/accessory/storage)
	for(var/family in region_travel_carry_types)
		if(ispath(path, family)) return TRUE
	return FALSE

// An item rebuilds from its type alone, so it must be as a new one would be:
// food not bitten, and no reagent container holding more or less (or other
// reagents) than a fresh one. Anything else of an allowed family keeps no
// travelling state.
var/global/list/region_travel_pristine_reagents = null

/proc/region_travel_item_pristine(obj/item/I)
	if(!istype(I, /obj/item/weapon/reagent_containers))
		return TRUE
	if(istype(I, /obj/item/weapon/reagent_containers/food/snacks))
		var/obj/item/weapon/reagent_containers/food/snacks/F = I
		if(F.bitecount) return FALSE
	LAZYINITLIST(region_travel_pristine_reagents)
	var/key = "[I.type]"
	var/list/expected = region_travel_pristine_reagents[key]
	if(!islist(expected))
		expected = list()
		var/obj/item/fresh = new I.type(null)
		if(fresh.reagents)
			for(var/datum/reagent/R in fresh.reagents.reagent_list)
				expected[R.id] = R.volume
		qdel(fresh)
		region_travel_pristine_reagents[key] = expected
	var/datum/reagents/A = I.reagents
	if(!A) return !expected.len
	if(A.reagent_list.len != expected.len) return FALSE
	for(var/datum/reagent/R in A.reagent_list)
		if(!(R.id in expected) || abs(R.volume - expected[R.id]) > 0.01) return FALSE
	return TRUE

/proc/region_travel_same_reagents(datum/reagents/A, datum/reagents/B)
	if(!A || !B) return !A && !B
	if(A.reagent_list.len != B.reagent_list.len) return FALSE
	for(var/datum/reagent/R in A.reagent_list)
		if(abs(R.volume - B.get_reagent_amount(R.id)) > 0.01) return FALSE
	return TRUE

// Rounds a magazine holds, or null when it holds anything but live rounds of
// its own ammo type.
/proc/region_travel_ammo_count(obj/item/ammo_magazine/M)
	if(!istype(M) || !M.ammo_type) return null
	. = 0
	for(var/atom/movable/A in M.contents)
		var/obj/item/ammo_casing/C = A
		if(!istype(C) || C.type != M.ammo_type || !C.BB || length(C.contents) > 1) return null
		.++
	if(. != length(M.stored_ammo) || . > M.max_ammo) return null

// Every item the character wears or holds, as list(slot name = item), or a
// text reason when something cannot travel.
/mob/living/human/proc/region_travel_items(list/leave_behind = null)
	if(has_pending_death_legacy())
		return "Wait until your past memories settle before travelling to another region."
	var/list/items = list()
	var/list/refused = list()
	var/list/known = list()
	for(var/slot_name in region_travel_slots)
		var/obj/item/I = get_equipped_item(region_travel_slots[slot_name])
		if(!I || (length(leave_behind) && (I in leave_behind))) continue
		if(!region_travel_worn_kind(I, leave_behind))
			// A bag is named with what in it has to come out first.
			var/list/inside = istype(I, /obj/item/weapon/storage) ? region_travel_bag_blockers(I, leave_behind) : null
			refused += length(inside) ? "[I.name] (take out [english_list(inside)])" : I.name
			known += I
			continue
		items[slot_name] = I
	// Anything else on the body (cuffs, grabs, items in odd slots) blocks travel.
	for(var/slot_name in items)
		known += items[slot_name]
	for(var/obj/item/I in src)
		if(istype(I, /obj/item/organ) || istype(I, /obj/item/weapon/grab)) continue
		if(!(I in known) && !(I.name in refused) && !(length(leave_behind) && (I in leave_behind)))
			refused += I.name
	if(refused.len)
		return "Leave these behind first: [english_list(refused)]."
	if(items.len > REGION_TRAVEL_ITEMS_MAX)
		return "You carry too much to travel."
	return items

/mob/living/human/proc/region_travel_payload(list/items, party = null, raid = FALSE, list/extra = null, list/leave_behind = null)
	var/list/look = list()
	for(var/name in region_travel_look_vars)
		look[name] = vars[name]
	// A style the destination cannot name is left out; the body keeps its default.
	if(!(look["h_style"] in hair_styles_list)) look -= "h_style"
	if(!(look["f_style"] in facial_hair_styles_list)) look -= "f_style"
	var/list/skills = list()
	for(var/stat in stats)
		var/list/pair = stats[stat]
		if(islist(pair) && pair.len == 2) skills[stat] = pair.Copy()
	var/list/bag_styles = list()
	var/list/bag_craft = list()
	var/list/carried = list()
	for(var/slot_name in items)
		var/obj/item/I = items[slot_name]
		var/kind = region_travel_worn_kind(I, leave_behind)
		region_travel_record_bag_style(bag_styles, slot_name, I, kind)
		if(copytext(kind, 1, 5) == "bag:" && (I.crafted_by || I.masterwork || I.maker_quality != initial(I.maker_quality) || I.crafting_quality != initial(I.crafting_quality)))
			bag_craft[slot_name] = list("crafted_by" = I.crafted_by, "masterwork" = I.masterwork,
				"maker_quality" = I.maker_quality, "crafting_quality" = I.crafting_quality)
		if(kind == "type")
			carried += list(list(slot_name, "[I.type]", 1))
		else if(copytext(kind, 1, 6) == "node:" || copytext(kind, 1, 12) == "compendium:" || copytext(kind, 1, 6) == "gear:" || copytext(kind, 1, 7) == "round:" || copytext(kind, 1, 5) == "bag:" || copytext(kind, 1, 6) == "item:")
			carried += list(list(slot_name, kind, 1))
		else if(copytext(kind, 1, 6) == "ammo:")
			carried += list(list(slot_name, kind, region_travel_ammo_count(I)))
		else
			var/obj/item/stack/S = I
			carried += list(list(slot_name, kind, S.amount))
	var/list/P = list("v" = 1, "kind" = "character", "owner" = persistence_owner_ckey, "name" = real_name,
		"gender" = gender, "age" = age, "look" = look, "skills" = skills,
		"nutrition" = clamp(round(nutrition), 0, 1000), "water" = clamp(round(water), 0, 1000), "items" = carried)
	// Keep bag details beside the compact inventory. Older peers can still unpack the bag.
	if(bag_styles.len) P["bag_styles"] = bag_styles
	if(bag_craft.len) P["bag_craft"] = bag_craft
	if(agent_memory_owner(persistence_owner_ckey) && agent_memory_incarnation_valid(agent_memory_incarnation))
		P["agent_memory_incarnation"] = agent_memory_incarnation
	// Leave the retired reserve field at zero so older destinations can still decode the record.
	if(length(stamina_weights) || stamina_conserve_ticks)
		P["stamina_effort"] = list("weights" = stamina_weights ? stamina_weights.Copy() : list(),
			"reserve_spent" = 0, "conserve_ticks" = stamina_conserve_ticks)
	// Cosmetic only: older peers ignore the optional field and display the stock cut.
	if(hair_design && grooming_can_style(hair_design))
		P["hair_design"] = hair_design.Copy()
	var/list/patterns = grooming_patterns_clean(hair_patterns)
	if (patterns.len)
		P["hair_patterns"] = patterns
	// Version 2 requires knowledge-aware peers. A legacy decoder rejects it
	// rather than accepting a body while silently dropping its knowledge.
	if(recipe_knowledge_initialized || length(known_recipe_nodes) || (map && map.recipe_knowledge_enabled()))
		P["v"] = 2
		P["known_recipe_nodes"] = clean_recipe_node_ids(known_recipe_nodes)
		P["recipe_knowledge_initialized"] = !!recipe_knowledge_initialized
	for(var/list/entry in carried)
		if(istype(items[entry[1]], /obj/item/weapon/book/node_book) || istype(items[entry[1]], /obj/item/weapon/book/node_compendium))
			P["v"] = max(P["v"], 2)
	// Optional and harmless to drop on older peers; keep it out of strict look keys.
	if(hair_tied_back && hair_can_tie_back())
		P["hair_tied_back"] = 1
	// Version 3 adds scholarship (scholarship.dm). A peer without it refuses
	// the trip rather than taking the body and dropping the skill.
	var/list/learned = clean_scholarship(scholarship)
	if(learned.len)
		P["v"] = 3
		P["scholarship"] = learned
		var/list/investigated = clean_science_investigations(science_investigations)
		if(investigated.len)
			P["science_investigations"] = investigated
	// Keep one-time scholarship rewards spent when the destination rebuilds the body.
	var/list/paid_mastery = clean_skill_mastery(skill_mastery)
	if(paid_mastery.len)
		P["skill_mastery"] = paid_mastery
	// Chapters read part-way (study_progress.dm) travel too, so a reader
	// continues them in the next region. Optional: absent means none.
	var/list/reading = clean_study_progress(study_progress)
	if(reading.len)
		P["v"] = max(P["v"], 2)
		P["reading"] = reading
	if(P["v"] >= 2 && !("known_recipe_nodes" in P))
		P["known_recipe_nodes"] = list()
		P["recipe_knowledge_initialized"] = !!recipe_knowledge_initialized
	if(rested_research_points > 0 && rested_research_points_valid(rested_research_points))
		P["rested_research_points"] = rested_research_points
	// Chosen traits and the field-of-study state travel too (study_fields.dm).
	var/list/carried_traits = region_travel_traits(traits)
	if(carried_traits.len)
		P["traits"] = carried_traits
	region_travel_pack_deadline(P, "study_field_lock", study_field_lock)
	region_travel_pack_deadline(P, "trade_lock", trade_lock)
	if(study_interest in scholar_disciplines)
		P["study_interest"] = study_interest
	// Flavour text belongs to the character, so it moves with them (stored encoded, placeholders unfilled).
	if(istext(flavor_text) && length(flavor_text) && length(flavor_text) <= REGION_TRAVEL_FLAVOR_MAX)
		P["flavor_text"] = flavor_text
	// Former names and the wait for the next change travel too (name_change.dm).
	if(name_history_valid(former_names) && former_names.len)
		P["former_names"] = former_names.Copy()
	if(name_history_valid(name_history) && name_history.len)
		P["name_history"] = name_history.Copy()
	region_travel_pack_deadline(P, "name_change_lock", name_change_lock)
	// People and languages travel whole (region_travel_tongues.dm).
	var/list/tongues = region_travel_tongues()
	if(tongues)
		P["tongues"] = tongues
	// The hidden identity and the people they know travel too (recognition.dm).
	region_travel_pack_recognition(P)
	// The sign they were born under travels too (birth_charts.dm).
	if(birth_chart_valid(birth_chart))
		P["chart"] = birth_chart
	if(birth_chart_record_valid(birth_chart_record))
		P["chart_record"] = birth_chart_record.Copy()
	if (length(known_sea_routes) && sea_routes_valid(known_sea_routes))
		P["sea_routes"] = known_sea_routes.Copy()
	var/list/immunizations = immunization_record_copy(immunization_record)
	if(immunizations)
		P["immunization_record"] = immunizations
	// The martial school, its ranks and hardened hands travel too (martial_schools.dm).
	var/list/martial = martial_travel_record()
	if(martial)
		P["martial"] = martial
	// Illness, habits, poisoning, deeds and studied papers (region_travel_condition.dm).
	var/list/condition = region_travel_condition()
	if(condition)
		P["condition"] = condition
	// Religion and what a god gave them (region_travel_faith.dm).
	var/list/faith = region_travel_faith()
	if(faith)
		P["faith"] = faith
	var/list/divine = region_travel_divine()
	if(divine)
		P["divine"] = divine
	// The lands whose cut of retired levels their spots follow (retired_level_cut.dm).
	var/list/levels_cut = levels_cut_travel()
	if(levels_cut)
		P["levels_cut"] = levels_cut
	// Accolade progress (accolades.dm): time played, seasons, time in the faction.
	var/list/progress = accolade_progress_clean(accolade_progress)
	if(progress.len)
		P["accolades"] = progress
	// A trip they are on while their player is away (faction_away_travel.dm).
	if(length(away_errand))
		P["away_errand"] = away_errand_clean(away_errand)
	// Wounds travel as overall damage, so a trip never heals (raid exits let
	// hurt raiders leave; other gates still ask for full health).
	var/brute = clamp(round(getBruteLoss()), 0, 200)
	var/burn = clamp(round(getBurnLoss()), 0, 200)
	if(brute) P["brute"] = brute
	if(burn) P["burn"] = burn
	// Each limb's wounds, fractures and lost limbs travel as they are, so the
	// body arrives hurt exactly where it was; the totals above stay for older readers.
	var/list/limbs = region_travel_limbs()
	if(limbs.len) P["limbs"] = limbs
	// Fitted prostheses and artificial organs (region_travel_fitted.dm).
	var/list/fitted = region_travel_fitted()
	if(fitted) P["fitted"] = fitted
	var/tox = clamp(round(getToxLoss()), 0, 200)
	if(tox) P["tox"] = tox
	// Every trip says where it left from: a raid trip (region_raid.dm) goes
	// home there, a party train (party_train.dm) records its way back, and an
	// ordinary traveller arrives at the trail leading back there.
	P["from"] = shard_group.region
	// A party train trip says whose train it is.
	if(party)
		P["party"] = party
	// The traveller's faction, named with the land it was founded in, so its
	// members rejoin it or its colony on arrival (colony_charter.dm).
	// Someone without a faction here is still a member of the one they came with.
	var/visitor = (!civilization || civilization == "none") && colony_parent_valid(colony_origin)
	var/faction_id = visitor ? colony_origin : colony_faction_id(src)
	if(faction_id)
		P["faction"] = faction_id
		if(visitor ? colony_origin_leader : map.is_faction_leader(src, civilization))
			P["faction_leader"] = 1
	// A crewed flight (space/lander.dm) says which lander and where it lands.
	for(var/key in extra)
		if(key in list("lander", "landing", "surveyed", "rough", "return", "orbit", "cargo", "sortie", "craft", "seats", "sea_edge", "voyage", "ship", "edge", "mount", "led", "cart", "bike", "wagon", "station_plan", "port", "bike_id", "cart_id", "cart_cargo_ids", "cart_bag_styles", "rail_trip", "rail_seat", "train", "rail_journey", "ground_trip", "ground_driver", "vehicle", "sea_berth", "boat_cargo", "boat_id", "boat_state", "motorbike", "motorbike_id"))
			P[key] = extra[key]
		// The mine a trip goes down into or comes up from (mine_heads.dm).
		else if(key == "mine")
			P[key] = extra[key]
		// Where an admin chose to land them (region_admin_send.dm).
		else if(key == "admin_send")
			P[key] = extra[key]
		// An aircraft or crewed airship flying to another land.
		else if(key in list("flight", "pilot", "plane", "airship", "airship_flight", "airship_seat"))
			P[key] = extra[key]
	return json_encode(P)

// Older peers read the numeric deadline. Include its full decimal representation
// when BYOND's six significant JSON digits would move it by minutes.
/proc/region_travel_pack_deadline(list/P, field, deadline)
	if(deadline > world.realtime)
		P[field] = deadline
		if(!region_travel_generic_exact_num(deadline))
			P["[field]_exact"] = num2text(deadline, 20)

/proc/region_travel_unpack_deadline(list/P, field)
	if((field in P) && !isnum(P[field])) return FALSE
	var/exact_field = "[field]_exact"
	if(!(exact_field in P)) return TRUE
	var/encoded = P[exact_field]
	if(!isnum(P[field]) || !istext(encoded) || length(encoded) > 40) return FALSE
	var/deadline = text2num(encoded)
	if(!isnum(deadline) || deadline <= 0 || num2text(deadline, 20) != encoded) return FALSE
	if(json_encode(deadline) != json_encode(P[field])) return FALSE
	P[field] = deadline
	return TRUE

// Returns the decoded payload, or null when any field is out of bounds.
/proc/region_travel_decode(payload)
	if(!istext(payload) || length(payload) > REGION_TRAVEL_SHIP_PAYLOAD_MAX) return null
	var/list/P
	try
		P = json_decode(payload)
	catch
		return null
	if(!islist(P) || !(P["v"] in list(1, 2, 3)) || P["kind"] != "character") return null
	// Only a crossing vessel's record makes a payload longer than a character's.
	if(length(payload) > REGION_TRAVEL_PAYLOAD_MAX && !islist(P["ship"]) && !islist(P["plane"]) && !islist(P["airship"]) && !islist(P["train"]) && !islist(P["vehicle"])) return null
	if(P["v"] >= 2)
		if(!region_travel_knowledge_valid(P["known_recipe_nodes"]) || !(P["recipe_knowledge_initialized"] in list(FALSE, TRUE))) return null
	else if(("known_recipe_nodes" in P) || ("recipe_knowledge_initialized" in P))
		return null
	if("reading" in P)
		if(P["v"] < 2 || !region_travel_reading_valid(P["reading"])) return null
	if(P["v"] == 3)
		if(!region_travel_scholarship_valid(P["scholarship"])) return null
	else if("scholarship" in P)
		return null
	if(("stamina_effort" in P) && !region_travel_stamina_valid(P["stamina_effort"])) return null
	if(("skill_mastery" in P) && !region_travel_mastery_valid(P["skill_mastery"])) return null
	if(("rested_research_points" in P) && !rested_research_points_valid(P["rested_research_points"])) return null
	if(("science_investigations" in P) && (P["v"] != 3 || !science_investigations_valid(P["science_investigations"]))) return null
	if(("tongues" in P) && !region_travel_tongues_valid(P["tongues"])) return null
	if(("traits" in P) && !region_travel_traits_valid(P["traits"])) return null
	if(("chart" in P) && !birth_chart_valid(P["chart"])) return null
	if(("chart_record" in P) && !birth_chart_record_valid(P["chart_record"])) return null
	if(("sea_routes" in P) && !sea_routes_valid(P["sea_routes"])) return null
	if(("immunization_record" in P) && !immunization_record_valid(P["immunization_record"])) return null
	if(("martial" in P) && !martial_travel_valid(P["martial"])) return null
	// Cleaned, never refused: an entry this world does not know is dropped.
	if("condition" in P)
		if(!islist(P["condition"])) return null
		P["condition"] = region_travel_condition_clean(P["condition"])
	if("fitted" in P)
		if(!islist(P["fitted"])) return null
		P["fitted"] = region_travel_fitted_clean(P["fitted"])
	for(var/field in list("faith", "divine"))
		if((field in P) && !islist(P[field])) return null
	if("faith" in P)
		P["faith"] = region_travel_faith_clean(P["faith"])
	if("divine" in P)
		P["divine"] = region_travel_divine_clean(P["divine"])
	for(var/field in list("study_field_lock", "trade_lock", "name_change_lock"))
		if(!region_travel_unpack_deadline(P, field)) return null
	if(("study_interest" in P) && !(P["study_interest"] in scholar_disciplines)) return null
	if(("flavor_text" in P) && (!istext(P["flavor_text"]) || length(P["flavor_text"]) > REGION_TRAVEL_FLAVOR_MAX)) return null
	for(var/field in list("former_names", "name_history"))
		if((field in P) && !name_history_valid(P[field])) return null
	var/owner = P["owner"]
	if(!persistence_owner_valid(owner) || length(owner_key_account(owner)) > 32) return null
	if(("agent_memory_incarnation" in P) && (!agent_memory_owner(owner) || !agent_memory_incarnation_valid(P["agent_memory_incarnation"])))
		return null
	if(!istext(P["name"]) || !length(P["name"]) || length(P["name"]) > MAX_NAME_LEN) return null
	if(!(P["gender"] in list(MALE, FEMALE, PLURAL, NEUTER))) return null
	if(!isnum(P["age"]) || P["age"] < 1 || P["age"] > 200) return null
	for(var/field in list("brute", "burn", "tox"))
		if(!isnull(P[field]) && (!isnum(P[field]) || P[field] < 0 || P[field] > 200)) return null
	if(!isnull(P["limbs"]) && !region_travel_limbs_valid(P["limbs"])) return null
	for(var/field in list("nutrition", "water"))
		if(!isnum(P[field]) || P[field] < 0 || P[field] > 1000) return null
	if(!islist(P["look"]) || !islist(P["skills"]) || !islist(P["items"]) || length(P["items"]) > REGION_TRAVEL_ITEMS_MAX) return null
	for(var/name in P["look"])
		if(!(name in region_travel_look_vars)) return null
		var/value = P["look"][name]
		if(name == "h_style")
			if(!istext(value) || !(value in hair_styles_list)) return null
		else if(name == "f_style")
			if(!istext(value) || !(value in facial_hair_styles_list)) return null
		else if(!isnum(value) || value < -255 || value > 255)
			return null
	for(var/stat in P["skills"])
		var/list/pair = P["skills"][stat]
		if(!istext(stat) || length(stat) > 32 || !islist(pair) || pair.len != 2 || !isnum(pair[1]) || !isnum(pair[2]) || pair[1] < 0 || pair[2] < 0 || pair[1] > 1000 || pair[2] > 1000) return null
	for(var/list/entry in P["items"])
		if(!islist(entry) || entry.len != 3 || !(entry[1] in region_travel_slots) || !istext(entry[2]) || !isnum(entry[3])) return null
		if(P["v"] == 1 && (copytext(entry[2], 1, 6) == "node:" || copytext(entry[2], 1, 12) == "compendium:")) return null
		if(!region_travel_worn_valid(entry[2], entry[3])) return null
	if(!isnull(P["party"]) && !party_train_valid_party(P["party"])) return null
	// A solo party is only ever its own player's.
	if(istext(P["party"]) && findtext(P["party"], "ckey:") == 1 && P["party"] != "ckey:[owner]") return null
	if(!isnull(P["from"]) && (!istext(P["from"]) || length(P["from"]) > 32)) return null
	// A station plan rides to orbit with a launch complex trip (space/station_plan.dm).
	if(!isnull(P["station_plan"]) && (!istext(P["station_plan"]) || length(P["station_plan"]) > DESIGN_CODE_STATION_MAX)) return null
	if(!isnull(P["faction"]) && !colony_parent_valid(P["faction"])) return null
	if(!isnull(P["faction_leader"]) && P["faction_leader"] != 1) return null
	if(!space_flight_payload_ok(P)) return null
	if(!sea_crossing_payload_ok(P)) return null
	if(!sea_edge_payload_ok(P)) return null
	if(!air_crossing_payload_ok(P) || !airship_voyage_payload_ok(P)) return null
	if(!region_edge_payload_ok(P)) return null
	if(!train_edge_payload_ok(P)) return null
	if(!ground_crossing_payload_ok(P)) return null
	if(!region_admin_send_payload_ok(P)) return null
	if("away_errand" in P)
		P["away_errand"] = away_errand_clean(P["away_errand"])
	// A region need not share the exact sprite roster to accept a character.
	if (("hair_design" in P) && !grooming_design_valid(P["hair_design"]))
		P -= "hair_design"
	if ("hair_patterns" in P)
		var/list/patterns = grooming_patterns_clean(P["hair_patterns"])
		if (patterns.len)
			P["hair_patterns"] = patterns
		else
			P -= "hair_patterns"
	return P

// Strict travel admission never silently drops IDs that a destination cannot
// understand. The existing payload byte bound also limits total wire size.
/proc/region_travel_knowledge_valid(value)
	if(!islist(value) || length(value) > length(research_nodes)) return FALSE
	var/list/seen = list()
	for(var/id in value)
		if(!valid_recipe_node_id(id) || (id in seen) || !isnull(value[id])) return FALSE
		seen += id
	return TRUE

// Scholarship travels exactly: known disciplines with levels in 0-100 only.
/proc/region_travel_scholarship_valid(value)
	if(!islist(value) || !length(value)) return FALSE
	var/list/clean = clean_scholarship(value)
	if(clean.len != length(value)) return FALSE
	for(var/discipline in value)
		if(value[discipline] != clean[discipline]) return FALSE
	return TRUE

// A bounded, nonempty set of known paid milestones, with no duplicate keys.
/proc/region_travel_mastery_valid(value)
	if(!islist(value) || !length(value) || length(value) > 40) return FALSE
	return length(clean_skill_mastery(value)) == length(value)

// Traits travel when every entry is a known trait, once each.
/proc/region_travel_traits(list/value)
	. = list()
	if(!islist(value)) return
	for(var/name in value)
		if(istext(name) && (name in trait_list) && !(name in .))
			. += name

/proc/region_travel_traits_valid(value)
	if(!islist(value) || !length(value) || length(value) > length(trait_list)) return FALSE
	var/list/clean = region_travel_traits(value)
	return clean.len == length(value)

// Partial reading travels exactly: valid node ids with fractions in (0, 1).
/proc/region_travel_reading_valid(value)
	if(!islist(value) || !length(value) || length(value) > length(research_nodes)) return FALSE
	var/list/clean = clean_study_progress(value)
	if(clean.len != length(value)) return FALSE
	for(var/id in value)
		if(abs(value[id] - clean[id]) > 0.001) return FALSE
	return TRUE

/// Returns the land a travelling stone kind ("stack:stone@" then a map id) came from, or null.
/proc/region_travel_stone_origin(kind)
	if(!istext(kind) || copytext(kind, 1, 13) != "stack:stone@") return null
	var/origin = copytext(kind, 13)
	return stone_origin_valid(origin) ? origin : null

// Quarry feed stores its mineral identity in a bounded stack subtype, not vars.
/proc/region_travel_quarry_stack(path)
	// Stone from old saves travels and arrives as the one stone block.
	if(path == /obj/item/stack/material/stone/quarried)
		return /obj/item/stack/material/stone
	if(!ispath(path, /obj/item/stack/quarry_rubble))
		return null
	var/obj/item/stack/quarry_rubble/sample = path
	return ispath(initial(sample.ore_type), /obj/item/stack/ore) ? path : null

// The path an item entry rebuilds, or null when it is not allowed.
/proc/region_travel_item_path(kind, amount)
	if(copytext(kind, 1, 12) == "compendium:")
		return amount == 1 && recipe_compendium_wire_ids(kind) ? /obj/item/weapon/book/node_compendium : null
	if(copytext(kind, 1, 6) == "node:")
		return amount == 1 && valid_recipe_node_id(copytext(kind, 6)) ? /obj/item/weapon/book/node_book : null
	if(copytext(kind, 1, 7) == "stack:")
		var/good = copytext(kind, 7)
		var/obj/item/stack/path
		if(copytext(good, 1, 8) == "quarry:")
			path = region_travel_quarry_stack(text2path(copytext(good, 8)))
		else if(copytext(good, 1, 7) == "stone@")
			var/origin = copytext(good, 7)
			path = !length(origin) || stone_origin_valid(origin) ? /obj/item/stack/material/stone : null
		else
			path = transfer_trade_goods[good] || region_travel_coins[good] || region_travel_stack_goods[good]
		if(!path || amount < 1 || amount != round(amount) || amount > min(2000, initial(path.max_amount))) return null
		return path
	if(copytext(kind, 1, 6) == "ammo:")
		var/obj/item/ammo_magazine/magazine = text2path(copytext(kind, 6))
		if(!ispath(magazine, /obj/item/ammo_magazine) || !initial(magazine.ammo_type)) return null
		if(amount < 0 || amount != round(amount) || amount > initial(magazine.max_ammo)) return null
		return magazine
	var/path = text2path(kind)
	if(!path || amount != 1 || !region_travel_type_allowed(path)) return null
	return path

/proc/region_travel_arrival_turf()
	// A generated zombie city has its own entry points (zombie_city/world.dm).
	var/turf/city = zombie_city_arrival_turf()
	if(city) return city
	// Admin gates first, then other gates that take arrivals (approved trails).
	for(var/obj/structure/region_gate/gate in region_gates)
		if(gate.type == /obj/structure/region_gate && !QDELETED(gate) && isturf(gate.loc)) return gate.loc
	for(var/obj/structure/region_gate/gate in region_gates)
		if(gate.accepts_arrivals() && !QDELETED(gate) && isturf(gate.loc)) return gate.loc
	var/list/starts = latejoin_turfs ? latejoin_turfs["JoinLateCiv"] : null
	if(length(starts)) return pick(starts)
	return null

// The trail here leading back to the land a traveller came from, so a trail
// placed on each side connects the two. Null when there is none.
/proc/region_travel_return_trail_turf(list/P)
	var/from = islist(P) ? P["from"] : null
	if(!istext(from) || !shard_group.enabled || from == shard_group.region) return null
	for(var/obj/structure/region_gate/gate in region_gates)
		if(gate.destination == from && gate.accepts_arrivals() && !QDELETED(gate) && isturf(gate.loc)) return gate.loc
	return null

// Builds recorded characters at T: arrivals at the destination, or travellers
// a peer refused back at the source. Callers have already recorded the effect,
// so this never refuses; an unreadable payload is reported and dropped.
/proc/region_travel_arrive(list/payloads, incoming, turf/T, replayed = FALSE, list/return_scholars = null, list/pending_ship_crew = null)
	if(!islist(payloads)) return
	if(!isturf(T) || QDELETED(T)) T = region_travel_arrival_turf()
	if(!isturf(T)) T = locate(1, 1, 1)
	var/list/returned = list()
	var/list/returned_mentors = list()
	for(var/payload in payloads)
		var/list/P = region_travel_decode(payload)
		if(!P)
			message_admins("Region travel: an unreadable [incoming ? "arriving" : "returned"] character was dropped.")
			continue
		if(sea_berth_already_arrived(P))
			continue
		// A party train trip arrives at the party's berth or station instead.
		// A crewed flight arrives in its landed lander (space/lander.dm).
		// Otherwise a traveller comes out at the trail here that leads back home.
		// A ship's crew arrive aboard her (naval/ship_crossing.dm).
		// A walker over a shared map edge comes out on the facing edge (region_edge.dm).
		// Someone an admin sent lands where the admin chose (region_admin_send.dm).
		// Someone coming up from a mine comes out at its head (mine_heads.dm).
		var/turf/at = mine_trip_arrival_turf(P, incoming) || space_flight_arrival_turf(P, incoming) || sea_crossing_arrival_turf(P, incoming) || air_crossing_arrival_turf(P, incoming) || airship_voyage_arrival(P, incoming, T) || region_admin_send_arrival_turf(P, incoming) || train_edge_arrival_turf(P, incoming) || ground_crossing_arrival_turf(P, incoming) || party_train_arrival_turf(P) || region_edge_arrival_turf(P, incoming) || (incoming ? region_travel_return_trail_turf(P) : null) || T
		var/mob/living/human/H = region_travel_build(P, at)
		if(islist(pending_ship_crew))
			H.pending_ship_arrival_save = TRUE
			pending_ship_crew += H
		if(!incoming && islist(return_scholars))
			var/list/record = return_scholars[P["owner"]]
			if(islist(record))
				H.scholar_life_id = record["life"]
				if(H.scholar_life_id) returned_mentors[H.scholar_life_id] = H
				H.scholar_master_life_id = record["master_life"]
				H.scholar_master = record["master_label"]
				if(H.scholar_master_life_id) returned += H
		space_flight_arrived(H, P, incoming)
		sea_crossing_arrived(H, P, incoming)
		air_crossing_arrived(H, P, incoming)
		airship_voyage_arrived(H, P, incoming)
		region_edge_arrived(H, P, incoming)
		train_edge_arrived(H, P, incoming)
		ground_crossing_arrived(H, P, incoming)
		region_admin_send_arrived(H, P, incoming, get_turf(H) || at)
		mine_trip_arrived(H, P, incoming) // onto the gallery of a deep shaft dug in the rock (mine_heads.dm)
		// A recorded trip (or a refused one coming back) makes this land the home.
		// A journal replay after a reload already told the coordinator once;
		// saying it again could pull the home back from a later trip.
		if(!replayed && !islist(pending_ship_crew))
			spawn(0)
				region_home_note(P["owner"], "arrive")
		log_game("Region travel: [P["owner"]]'s character [H.real_name] [incoming ? "arrived" : "came back"] at [at.x],[at.y],[at.z].")
		if(!replayed)
			player_activity.arrive(P, incoming)
			accolade_note_land(accolade_account_ckey(P["owner"]))
		if(!islist(pending_ship_crew)) region_travel_offer(H)
	// Resolve labels after every member exists, including a returning mentor
	// listed after their apprentice. Only the recorded life grants the bonus.
	for(var/mob/living/human/apprentice in returned)
		var/mob/living/human/master = apprentice.local_scholar_master()
		if(master) apprentice.scholar_master = master.scholar_identity()
	// Their earlier apprentice may already be home from a different crossing.
	if(length(returned_mentors))
		for(var/mob/living/human/pupil in human_mob_list)
			var/mob/living/human/master = pupil.scholar_master_life_id ? returned_mentors[pupil.scholar_master_life_id] : null
			if(master) pupil.scholar_master = master.scholar_identity()
			master = pupil.revival_scholar_master_life_id ? returned_mentors[pupil.revival_scholar_master_life_id] : null
			if(master) pupil.revival_scholar_master = master.scholar_identity()

// Collect only local return state. No mentor name or life token enters a peer manifest.
/proc/region_travel_scholar_returns(list/travellers)
	var/list/records = list()
	for(var/mob/living/human/H in travellers)
		if(!istext(H.scholar_master)) continue
		var/mob/living/human/master = H.local_scholar_master()
		var/life = master ? master.ensure_scholar_life_id() : H.scholar_master_life_id
		if(life)
			records[H.persistence_owner_ckey] = list("master_life" = life, "master_label" = H.scholar_master)
	for(var/mob/living/human/H in travellers)
		if(!H.scholar_life_id) continue
		var/list/record = records[H.persistence_owner_ckey]
		if(!islist(record))
			record = list()
			records[H.persistence_owner_ckey] = record
		record["life"] = H.scholar_life_id
	return length(records) ? records : null

// Replays a departure the loaded save does not hold yet: the account's body
// here is the one that left (one durable body per account), so it goes again,
// with what it carries. A player already back in it is sent to the lobby.
/proc/region_travel_replay_departure(list/payloads)
	for(var/payload in payloads)
		var/list/P = region_travel_decode(payload)
		if(!P)
			message_admins("Region travel: an unreadable departure could not be replayed.")
			continue
		var/replayed_body = FALSE
		for(var/mob/living/human/H in human_mob_list.Copy())
			if(H.persistence_owner_ckey != P["owner"] || QDELETED(H)) continue
			replayed_body = TRUE
			log_game("Region travel: replayed [P["owner"]]'s departure; [H.real_name] leaves again.")
			if(H.client)
				var/client/C = H.client
				var/mob/new_player/lobby = new
				lobby.key = C.key
				to_chat(C, SPAN_NOTICE("Your character already left for another land. Join it there."))
			// Only what the traveller took goes with them again. Anything else
			// the reloaded body holds (picked up after the reload, before this
			// replay) existed in the save elsewhere, so it is dropped here.
			var/list/took = list()
			for(var/list/entry in P["items"])
				var/obj/item/I = H.get_equipped_item(region_travel_slots[entry[1]])
				if(I && !(I in took) && region_travel_worn_matches(I, entry[2]))
					took += I
			var/turf/T = get_turf(H)
			for(var/obj/item/I in H.contents)
				if(istype(I, /obj/item/organ) || QDELETED(I)) continue
				if(I in took)
					qdel(I)
				else if(T)
					H.drop_from_inventory(I, T)
			space_flight_replayed(H, P)
			sea_crossing_replayed(H, P)
			air_crossing_replayed(H, P)
			airship_voyage_replayed(H, P)
			region_edge_replayed(H, P)
			train_edge_replayed(H, P)
			ground_crossing_replayed(H, P)
			qdel(H)
		// A checkpoint can hold the identified bicycle, cart, vehicle or train from before its traveller joined.
		if(!replayed_body && islist(P["bike"]))
			region_edge_bike_replayed(null, P["bike"], P["bike_id"])
		if(!replayed_body && islist(P["cart"]))
			region_edge_cart_replayed(null, P["cart"], P["cart_id"], P["cart_cargo_ids"])
		if(!replayed_body && islist(P["motorbike"]))
			region_edge_motorbike_replayed(null, P["motorbike"], P["motorbike_id"])
		if(!replayed_body && islist(P["vehicle"]))
			ground_crossing_replayed(null, P)
		if(!replayed_body && islist(P["plane"]))
			air_crossing_replayed(null, P)
		if(!replayed_body && islist(P["train"]))
			train_edge_replayed(null, P)
		if(!replayed_body && islist(P["airship"]))
			airship_voyage_replayed(null, P)

/proc/region_travel_build(list/P, turf/T)
	var/mob/living/human/H = new /mob/living/human(T)
	// Keeps nomads_spawn from rolling a new identity half a second from now.
	H.persistence_restored = TRUE
	// Do not relearn through the destination research ceiling: ownership of
	// knowledge survives travel, while crafting still checks that ceiling.
	H.known_recipe_nodes = P["v"] >= 2 ? P["known_recipe_nodes"].Copy() : list()
	H.recipe_knowledge_initialized = P["v"] >= 2 ? P["recipe_knowledge_initialized"] : FALSE
	H.scholarship = P["v"] >= 3 ? clean_scholarship(P["scholarship"]) : list()
	H.skill_mastery = clean_skill_mastery(P["skill_mastery"])
	H.science_investigations = clean_science_investigations(P["science_investigations"])
	H.study_progress = clean_study_progress(P["reading"])
	if(rested_research_points_valid(P["rested_research_points"]))
		H.rested_research_points = P["rested_research_points"]
	H.region_travel_restore_tongues(P["tongues"])
	H.region_travel_restore_recognition(P)
	if(islist(P["traits"]))
		H.traits = P["traits"].Copy()
		H.traits_dirty = TRUE
	if(birth_chart_valid(P["chart"]))
		H.birth_chart = P["chart"]
	if(birth_chart_record_valid(P["chart_record"]))
		H.birth_chart_record = P["chart_record"].Copy()
	var/list/sea_routes = P["sea_routes"]
	H.known_sea_routes = sea_routes?.Copy()
	H.immunization_record = immunization_record_copy(P["immunization_record"])
	if(islist(P["martial"]))
		H.martial_travel_restore(P["martial"])
	var/list/progress = accolade_progress_clean(P["accolades"])
	if(progress.len)
		H.accolade_progress = progress
	if(islist(P["condition"]))
		H.region_travel_restore_condition(P["condition"])
	if(islist(P["faith"]))
		H.region_travel_restore_faith(P["faith"])
	if(islist(P["divine"]))
		H.region_travel_restore_divine(P["divine"])
	H.levels_cut_arrive(P["levels_cut"]) // after finds, places, faith and altars are back
	if(isnum(P["study_field_lock"]))
		H.study_field_lock = P["study_field_lock"]
	if(isnum(P["trade_lock"]))
		H.trade_lock = P["trade_lock"]
	if(P["study_interest"] in scholar_disciplines)
		H.study_interest = P["study_interest"]
	if(istext(P["flavor_text"]))
		H.flavor_text = P["flavor_text"]
	if(islist(P["former_names"]))
		H.former_names = P["former_names"].Copy()
	if(islist(P["name_history"]))
		H.name_history = P["name_history"].Copy()
	if(isnum(P["name_change_lock"]))
		H.name_change_lock = P["name_change_lock"]
	H.gender = P["gender"]
	H.age = P["age"]
	H.fully_replace_character_name(H.real_name, P["name"])
	for(var/name in P["look"])
		H.vars[name] = P["look"][name]
	if(H.grooming_can_style(P["hair_design"]))
		H.hair_design = P["hair_design"].Copy()
	if(islist(P["hair_patterns"]))
		H.hair_patterns = grooming_patterns_clean(P["hair_patterns"])
	for(var/stat in P["skills"])
		var/list/pair = P["skills"][stat]
		if(stat in H.stats)
			H.stats[stat] = pair.Copy()
	var/list/effort = P["stamina_effort"]
	if(effort)
		var/list/weights = effort["weights"]
		H.stamina_weights = weights.Copy()
		H.stamina_conserve_ticks = effort["conserve_ticks"]
	H.nutrition = P["nutrition"]
	H.water = P["water"]
	if(islist(P["limbs"]))
		H.region_travel_restore_limbs(P["limbs"])
	else
		var/brute = P["brute"] || 0
		var/burn = P["burn"] || 0
		// Spread over the body differently than before, so never let it kill.
		if(brute + burn > 90)
			var/scale = 90 / (brute + burn)
			brute = round(brute * scale)
			burn = round(burn * scale)
		if(brute || burn)
			H.take_overall_damage(brute, burn, FALSE, FALSE, "travel")
	// After lost limbs are off again, so a fitted stump has its place.
	if(islist(P["fitted"]))
		H.region_travel_restore_fitted(P["fitted"])
	if(P["tox"])
		H.setToxLoss(P["tox"])
	// Dressed from the skin out: a uniform goes on before a suit over it, and
	// what still does not fit (an ID or belt needs the uniform) is tried again
	// once everything else is on.
	var/list/dressing = list()
	for(var/list/entry in P["items"])
		if(entry[1] == "uniform")
			dressing.Insert(1, list(entry))
		else
			dressing += list(entry)
	var/list/bag_styles = P["bag_styles"]
	var/list/bag_craft = P["bag_craft"]
	var/list/later = list()
	for(var/list/entry in dressing)
		var/obj/item/I = region_travel_make_worn(entry[2], entry[3], T)
		if(!I) continue
		region_travel_restore_bag_style(bag_styles, entry[1], I, entry[2])
		if(islist(bag_craft) && copytext(entry[2], 1, 5) == "bag:")
			region_travel_restore_bag_craft(I, bag_craft[entry[1]])
		if(!H.equip_to_slot_if_possible(I, region_travel_slots[entry[1]], FALSE, TRUE))
			later[I] = region_travel_slots[entry[1]]
	for(var/obj/item/I in later)
		if(!H.equip_to_slot_if_possible(I, later[I], FALSE, TRUE))
			I.forceMove(T)
	// One durable body per account: an older clientless body here gives up its
	// claim, as record_persistence_owner() does, or every save would refuse.
	for(var/mob/living/human/other in human_mob_list)
		if(other != H && !other.client && other.persistence_owner_ckey == P["owner"])
			other.persistence_owner_ckey = null
			log_game("Region travel: [P["owner"]]'s earlier body [other.real_name] gave up its claim to the arrival.")
	H.persistence_owner_ckey = P["owner"]
	if(agent_memory_owner(H.persistence_owner_ckey) && agent_memory_incarnation_valid(P["agent_memory_incarnation"]))
		H.agent_memory_incarnation = P["agent_memory_incarnation"]
	if(istext(P["party"]))
		H.party_train_party = P["party"]
		party_train_restore_faction(H, P["party"])
	colony_arrival(H, P)
	// A leader coming home takes back the seat held for their house (faction_seat_hold.dm).
	H.faction_seat_returns()
	// The arrival is a bare body that never ran a job's equip(), so it would
	// lack the Faction verbs (Create/Abandon Faction, Create Religion, ...)
	// until its next save and load. Grant them now, as after_load() does.
	H.restore_role_verbs()
	region_raid_note_origin(H, P)
	H.away_errand = P["away_errand"]
	H.region_arrival_pending = TRUE
	H.hair_tied_back = isnum(P["hair_tied_back"]) && P["hair_tied_back"] == 1 && H.hair_can_tie_back()
	H.update_hair(FALSE)
	H.update_body(FALSE)
	H.regenerate_icons()
	// Legacy arrivals snapshot once after destination faction restoration, not
	// on a later login or after the research clock has advanced.
	H.finish_character_knowledge_restoration()
	return H

// Makes one item of a travel entry (kind, amount) at T, as it left, the way
// region_travel_build() does for what a traveller wears. Null when the entry
// is not allowed. Used for a crossing ship's hold (naval/ship_crossing.dm).
/proc/region_travel_make_item(kind, amount, turf/T)
	var/path = region_travel_item_path(kind, amount)
	if(!path) return null
	stone_arriving_origin = region_travel_stone_origin(kind)
	var/obj/item/I = ispath(path, /obj/item/stack) ? new path(T, amount) : new path(T)
	stone_arriving_origin = null
	if(istype(I, /obj/item/weapon/book/node_compendium))
		var/obj/item/weapon/book/node_compendium/C = I
		C.node_ids = recipe_compendium_wire_ids(kind)
	else if(istype(I, /obj/item/weapon/book/node_book))
		var/obj/item/weapon/book/node_book/B = I
		B.node_id = copytext(kind, 6)
		B.refresh_node_title()
	else if(istype(I, /obj/item/ammo_magazine))
		region_travel_fill_magazine(I, amount)
	else if(istype(I, /obj/item/weapon/gun/projectile))
		region_travel_unload_gun(I)
	return I

// A rebuilt magazine holds exactly the rounds that travelled.
/proc/region_travel_fill_magazine(obj/item/ammo_magazine/M, rounds)
	while(M.stored_ammo.len > rounds)
		var/obj/item/ammo_casing/C = M.stored_ammo[M.stored_ammo.len]
		M.stored_ammo.len--
		qdel(C)
	while(M.stored_ammo.len < rounds)
		M.stored_ammo += new M.ammo_type(M)
	M.update_icon()

// Guns travel unloaded; a new one comes preloaded, so empty it again.
/proc/region_travel_unload_gun(obj/item/weapon/gun/projectile/G)
	G.ammo_magazine = null
	G.chambered = null
	G.loaded.Cut()
	for(var/atom/movable/A in G.contents)
		qdel(A)
	G.update_icon()

// The account's arrived body, if exactly one is waiting.
/proc/region_travel_waiting_body(account)
	var/mob/living/human/found = null
	for(var/mob/living/human/H in human_mob_list)
		if(!H.region_arrival_pending || H.pending_ship_arrival_save || H.persistence_owner_ckey != account) continue
		if(found) return null
		found = H
	if(!found || found.client || found.key || found.stat == DEAD || !get_turf(found)) return null
	// An account that already has a living character here keeps playing it: a
	// second body (an admin send) waits for an admin and never takes the client
	// when a restart or reconnect passes it through the lobby.
	for(var/mob/living/human/other in human_mob_list)
		if(other != found && other.persistence_owner_ckey == account && other.stat != DEAD && !QDELETED(other) && !other.region_arrival_pending) return null
	return found

// Hands a waiting body to its player if they are already in the lobby.
/proc/region_travel_offer(mob/living/human/H)
	for(var/client/C in clients)
		if(C.owner_key() == H.persistence_owner_ckey && istype(C.mob, /mob/new_player))
			var/mob/new_player/lobby = C.mob
			spawn(0) // the claim may wait for the home world decision
				region_travel_claim(lobby)
			return

// Hands arriving ship bodies to waiting lobby players once the destination save completes.
/proc/region_travel_wake_ship_crew(list/crew)
	if(!islist(crew))
		return
	for(var/mob/living/human/H in crew)
		if(QDELETED(H) || !H.region_arrival_pending || H.pending_ship_arrival_save || !H.persistence_owner_ckey)
			continue
		for(var/client/C in clients)
			if(C.owner_key() == H.persistence_owner_ckey && istype(C.mob, /mob/new_player))
				var/mob/new_player/lobby = C.mob
				addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(region_travel_login_claim), lobby), 0)
				break

/proc/region_travel_claim(mob/new_player/lobby, wait = TRUE)
	if(!lobby || !lobby.client || lobby.client.mob != lobby || IsGuestKey(lobby.client.key)) return FALSE
	var/client/C = lobby.client
	if(C.quickBan_isbanned("Playing") || C.quickBan_isbanned("Server")) return FALSE
	var/mob/living/human/H = region_travel_waiting_body(C.owner_key())
	if(!H) return FALSE
	// The arrival was recorded as this land becoming the home; wait for the
	// coordinator's next pass to decide it.
	if(!region_home_admit(lobby, wait) || lobby.client != C || C.mob != lobby || H != region_travel_waiting_body(C.owner_key())) return FALSE
	lobby.spawning = TRUE
	lobby.close_spawn_windows()
	H.region_arrival_pending = FALSE
	H.key = C.key
	if(C.mob != H)
		H.region_arrival_pending = TRUE
		lobby.spawning = FALSE
		return FALSE
	H.record_persistence_owner()
	region_travel_finish_claim(H)
	if(H.inducedSSD && H.client == C)
		C.open_character_sleep_picker()
	qdel(lobby)
	return TRUE

/proc/region_travel_finish_claim(mob/living/human/H)
	H.region_travel_tongue_notes()
	H.note_birth_chart()
	region_admin_send_claimed(H)
	to_chat(H, SPAN_NOTICE("You arrive in [shard_group.enabled ? shard_group.name : "a new land"]."))
	H.magic_era_felt() // magic_era.dm

/proc/region_travel_login_claim(mob/new_player/lobby)
	if(QDELETED(lobby) || !lobby.client || lobby.client.mob != lobby || IsGuestKey(lobby.client.key))
		return FALSE
	if(region_travel_claim(lobby))
		return TRUE
	if(!region_home_enabled() || !transfer_bridge.ready())
		return FALSE
	var/client/C = lobby.client
	var/account = C.owner_key()
	transfer_bridge.poll_now()
	if(QDELETED(lobby) || lobby.client != C || C.mob != lobby)
		return FALSE
	if(region_travel_waiting_body(account))
		return region_travel_claim(lobby)
	var/list/home_state = region_home_ask(account)
	if(!islist(home_state) || home_state["verdict"] != "TRAVELLING" || home_state["source_escrow"])
		return FALSE
	var/deadline = world.time + 50
	while(world.time < deadline && !QDELETED(lobby) && lobby.client == C && C.mob == lobby && transfer_bridge.ready())
		sleep(2)
		if(QDELETED(lobby) || lobby.client != C || C.mob != lobby)
			return FALSE
		if(!region_travel_waiting_body(account))
			transfer_bridge.poll_now()
		if(QDELETED(lobby) || lobby.client != C || C.mob != lobby)
			return FALSE
		if(region_travel_waiting_body(account))
			return region_travel_claim(lobby)
	return FALSE

/mob/new_player/Login()
	. = ..()
	if(!QDELETED(src) && client && client.mob == src)
		spawn(0)
			if(!QDELETED(src) && client && client.mob == src)
				region_travel_login_claim(src)

// A world that starts with no save at all never runs the load hook, so the
// bridge reconciles it as an empty, unsaved world here. A world with any save
// waits for that save's load (or an operator) instead.
/hook/roundstart/proc/region_travel_fresh_world()
	if(transfer_bridge.enabled() && isnull(transfer_bridge.loaded_capture) && !fexists("map_saves/map.txt"))
		transfer_bridge.loaded(null)
	return TRUE

// -- the gate -------------------------------------------------------------

/obj/structure/region_gate
	name = "trail to distant lands"
	desc = "A worn trail leading beyond the edge of the known world."
	icon = 'icons/obj/structures.dmi'
	icon_state = "propstall1"
	density = FALSE
	anchored = TRUE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	map_storage_saved_vars = "icon_state;dir;name;pixel_x;pixel_y;destination"
	// Region id of the peer this trail leads to (shard_region.json).
	var/destination = null
	var/busy = FALSE

/obj/structure/region_gate/New()
	..()
	region_gates |= src

/obj/structure/region_gate/Destroy()
	region_gates -= src
	// A traveller waiting inside during an escrow must not be deleted with it.
	var/turf/T = get_turf(src)
	for(var/mob/M in contents)
		M.forceMove(T)
	return ..()

/obj/structure/region_gate/proc/accepts_arrivals()
	return TRUE

// TRUE for the hidden gate a crossing ship's crew leave by (naval/ship_crossing.dm).
/obj/structure/region_gate/proc/ship_crossing()
	return FALSE

// TRUE when this gate may lead to an expedition slot's world: a crossing
// ship's, or a mine's (mine_heads.dm, mine_world.dm).
/obj/structure/region_gate/proc/expedition_trip()
	return ship_crossing()

// FALSE for a way out a hurt traveller may take (a mine's way up).
/obj/structure/region_gate/proc/travel_needs_health()
	return TRUE

// The party train a trip through this gate belongs to (party_train.dm), if any.
/obj/structure/region_gate/proc/travel_party(mob/living/human/H)
	return null

// Extra payload fields for a trip through this gate (a crewed flight), or null.
/obj/structure/region_gate/proc/travel_extra(mob/living/human/H)
	return null

/obj/structure/region_gate/proc/destination_name()
	var/list/peer = shard_group.enabled ? shard_group.peers[destination] : null
	return peer ? peer["name"] : destination

// Null when the trail can be used now, otherwise why not.
/obj/structure/region_gate/proc/closed_reason()
	if(!destination || !transfer_bridge.ready() || !(destination in transfer_bridge.peers) || !shard_group.enabled)
		return "The trail is overgrown. It leads nowhere for now."
	var/list/peer = shard_group.peers[destination]
	// Event regions are reached only by an admin's event transfer (region_event.dm).
	if(peer && peer["kind"] == "EVENT")
		return "The trail is overgrown. It leads nowhere for now."
	// Lands across the sea are reached only by ship (expedition_land.dm).
	if(peer && peer["kind"] == "EXPEDITION" && !expedition_trip())
		return "That land lies across the sea. Only a ship can reach it."
	// A sleeping region is woken when someone sets off (travel()), and a stopped
	// one is started (Val, 2026-11-22). One kept down on purpose stays down, so the
	// traveller is told so plainly and the admins hear someone is waiting at the trail.
	if(shard_group.peer_closed(destination))
		return "[destination_name()] is closed for now: its land is not running, so the trail cannot take anyone there. It opens again once the land is back."
	// A land whose transfer agent is on hold would refuse the traveller.
	if(shard_group.peer_transfers_held(destination))
		return "[destination_name()] is closed for now: nobody can arrive there until its keepers reopen the way. Ask an admin."
	if(!peer || peer["state"] != "UP" && !shard_group.peer_wakeable(destination))
		return "Nobody seems to be coming back from [destination_name()] right now."
	if(busy || persistence_save_active())
		return "The trail is busy. Try again in a moment."
	return null

/obj/structure/region_gate/examine(mob/user)
	..()
	var/reason = closed_reason()
	to_chat(user, SPAN_NOTICE(reason ? reason : "It leads to [destination_name()]. Use it to travel there with what you wear and carry."))

/obj/structure/region_gate/attack_hand(mob/living/human/user)
	if(!istype(user) || !user.client && !agent_travel_account(user)) return ..()
	travel(user)

/obj/structure/region_gate/proc/travel_refusal(mob/living/human/H)
	var/reason = closed_reason()
	if(reason) return reason
	// An agent's own character travels under its agent account (agent_travel.dm).
	if(H.client ? IsGuestKey(H.client.key) : !agent_travel_account(H)) return "Only players with a BYOND account can travel."
	if(H.stat != CONSCIOUS || H.restrained() || H.buckled || H.pulling || !Adjacent(H)) return "You can't set off right now."
	if(H.health < H.maxHealth && travel_needs_health()) return "You are too hurt to make the journey."
	return null

/obj/structure/region_gate/proc/departure_requires_confirmation()
	return TRUE

/obj/structure/region_gate/proc/travel(mob/living/human/H)
	var/reason = travel_refusal(H)
	if(reason)
		to_chat(H, SPAN_WARNING(reason))
		alert_stopped_destination(H)
		return
	var/list/items = H.region_travel_items()
	if(istext(items))
		to_chat(H, SPAN_WARNING(items))
		return
	if(departure_requires_confirmation() && player_alert(H, "Travel to [destination_name()]? You leave this land with what you wear and carry, and continue there.", "Travel", list("Travel", "Stay")) != "Travel")
		return
	// From here they are held still, with what they ride or pull guarded, until
	// they leave or stay (travel_hold.dm).
	var/datum/travel_hold/hold = travel_hold_begin(list(H), destination_name(), travel_hold_belongings(H))
	travel_confirmed(H, hold)
	travel_hold_end(hold)

// The rest of travel(), once they said yes and are held still.
/obj/structure/region_gate/proc/travel_confirmed(mob/living/human/H, datum/travel_hold/hold)
	var/reason
	var/list/items
	// The prompt slept: check everything again.
	reason = travel_refusal(H)
	if(!reason)
		items = H.region_travel_items()
		if(istext(items)) reason = items
	if(reason)
		to_chat(H, SPAN_WARNING(reason))
		return
	// A sleeping or stopped destination is woken or prepared first; the wait can be
	// minutes, so check again after.
	if(shard_group.peers[destination]["state"] != "UP")
		reason = shard_group.wake_peer(destination, H)
		if(!reason)
			reason = travel_refusal(H)
		if(!reason)
			items = H.region_travel_items()
			if(istext(items)) reason = items
		if(reason)
			to_chat(H, SPAN_WARNING(reason))
			return
	if(H.client)
		H.record_persistence_owner()
	else
		var/owner = departure_account(H)
		if(!owner) return
		H.persistence_owner_ckey = owner
	var/result = depart(H)
	if(result != "departed")
		to_chat(H, SPAN_WARNING(result))
		player_activity.travel_refused(H, destination, result)

/// The account H travels under without a player, or null. Asked again after a sleeping land woke, when it is known
/// whether that land reads a trip.
/obj/structure/region_gate/proc/departure_account(mob/living/human/H)
	return agent_travel_account(H) || (away_travel_peer_ready(destination) ? away_travel_account(H) : null)

// A player turned back because the destination's server is stopped and kept
// down: tell the admins once per land every REGION_STOPPED_ALERT_COOLDOWN, since
// only the host can start it again (a trail starts only a land not kept down).
#define REGION_STOPPED_ALERT_COOLDOWN 6000
var/global/list/region_stopped_alerted = list()

/obj/structure/region_gate/proc/alert_stopped_destination(mob/living/human/H)
	if(!destination || !shard_group.enabled) return FALSE
	var/list/peer = shard_group.peers[destination]
	if(!peer || !shard_group.peer_closed(destination)) return FALSE
	if(world.time < region_stopped_alerted[destination]) return FALSE
	region_stopped_alerted[destination] = world.time + REGION_STOPPED_ALERT_COOLDOWN
	log_game("Region travel: [key_name(H)] was turned back at [x],[y],[z]: [destination] is stopped.")
	message_admins("[key_name_admin(H)] tried the trail at [x],[y],[z] to [html_encode(destination_name())], but that land is stopped and kept down. Start it from the host or launcher if players should reach it.")
	return TRUE

#undef REGION_STOPPED_ALERT_COOLDOWN

// Sends a character whose owner is recorded. Returns "departed" or a reason.
// Players reach this through travel(); a host agent can call it for a test
// character that has persistence_owner_ckey set.
/obj/structure/region_gate/proc/depart(mob/living/human/H)
	var/list/out = depart_party(list(H))
	var/list/stayed = out["stayed"]
	return length(out["departed"]) ? "departed" : (stayed[H] || "The trail is busy. Try again in a moment.")

// Special departures can plan belongings that stay without touching them,
// and apply world changes only when the transfer agent has recorded the trip.
/obj/structure/region_gate/proc/departure_leave_behind(mob/living/human/H)
	return null

/obj/structure/region_gate/proc/departure_in_place()
	return FALSE

/obj/structure/region_gate/proc/departure_refused(mob/living/human/H)
	return null

/obj/structure/region_gate/proc/departure_before_finish(mob/living/human/H, list/leave_behind, turf/origin)
	return

// A convoy with mutable world cargo must settle after the durable source
// snapshot, not by replaying removals against older copies of the world.
/obj/structure/region_gate/proc/departure_fast_escrow()
	return TRUE

// An aircraft's agent crew need the ordinary departure notice once its deferred removal is saved.
/obj/structure/region_gate/proc/departure_deferred_agent_notice()
	return FALSE

// A vehicle can require every manifest member before any can be escrowed.
/obj/structure/region_gate/proc/departure_whole_party()
	return FALSE

/obj/structure/region_gate/proc/departure_member_near(mob/living/human/H)
	return !QDELETED(H) && (H.loc == loc || H.loc == src || Adjacent(H))

// Run after remote checks and before the payload loop; never sleep here.
/obj/structure/region_gate/proc/departure_prepare_party(list/ready)
	return null

/obj/structure/region_gate/proc/departure_escrow_guard(datum/travel_hold/hold)
	return null

/obj/structure/region_gate/proc/departure_party_finished()
	return

/obj/structure/region_gate/proc/departure_already_held()
	return FALSE

// Sends several characters as one transfer: one escrow carries them all, so
// a ship's crew (naval/ship_crossing.dm) leave together and arrive together.
// The transfer agent keeps one transfer in flight per land, so travellers sent
// one after another would wait on each other ("The trail is busy").
// Returns list("departed" = list(H), "stayed" = list(H = reason)).
/obj/structure/region_gate/proc/depart_party(list/members)
	var/list/departed = list()
	var/list/stayed = list()
	. = list("departed" = departed, "stayed" = stayed)
	var/reason = closed_reason()
	var/list/ready = list()
	// A faction's claimed island takes only those it lets land (island_access.dm).
	var/island = !reason && island_access_checks() && island_access_destination(destination)
	if(island)
		world_chart_refresh()
	// A ship is carried by one member of the escrow party. If the refreshed
	// border turns anyone back, nobody in that crew can leave without her.
	var/ship_border = island && ship_crossing()
	if(ship_border)
		var/crew_border = null
		for(var/mob/living/human/H in members)
			crew_border = island_access_departure_refusal(destination, H)
			if(crew_border)
				break
		if(crew_border)
			for(var/mob/living/human/H in members)
				stayed[H] = crew_border + "."
			return
	for(var/mob/living/human/H in members)
		var/border = island && !ship_border ? island_access_departure_refusal(destination, H) : null
		if(reason)
			stayed[H] = reason
		else if(border)
			stayed[H] = border + "."
		else if(!departure_member_near(H))
			stayed[H] = "You are too far from the trail."
		else if(!H.persistence_owner_ckey)
			stayed[H] = "Only players with a BYOND account can travel."
		else
			ready += H
	if(!ready.len || (departure_whole_party() && ready.len != members.len)) return
	// The travellers are sent to the destination at once, so it must be awake (travel() wakes it).
	var/expected = destination
	if(shard_group.peers[destination]["state"] != "UP" && !shard_group.poll_peer(destination))
		for(var/mob/living/human/H in ready)
			stayed[H] = "[destination_name()] is asleep. Use the trail to wake it."
		return
	// The poll can wait; an admin may have repointed or closed the trail meanwhile.
	if(QDELETED(src) || destination != expected || closed_reason())
		for(var/mob/living/human/H in ready)
			stayed[H] = "The trail changed. Try again."
		return
	var/build_problem = transfer_bridge.travel_build_problem(expected)
	if(build_problem || QDELETED(src) || destination != expected || closed_reason())
		for(var/mob/living/human/H in ready)
			stayed[H] = build_problem || "The trail changed. Try again."
		return
	var/preparation = departure_prepare_party(ready)
	if(preparation)
		for(var/mob/living/human/H in ready)
			stayed[H] = preparation
		return
	var/list/payloads = list()
	var/list/packed = list()
	var/list/scholar_records = region_travel_scholar_returns(ready)
	var/list/return_scholars
	var/total = 0
	for(var/mob/living/human/H in ready)
		// The status checks above can yield. Never pack a body that moved away.
		if(!departure_member_near(H))
			stayed[H] = "You are too far from the trail."
			continue
		var/refused = departure_refused(H)
		if(refused)
			stayed[H] = refused
			continue
		var/list/leave_behind = departure_leave_behind(H)
		var/list/items = H.region_travel_items(leave_behind)
		if(istext(items))
			stayed[H] = items
			continue
		var/payload = H.region_travel_payload(items, travel_party(H), region_raid_peer(destination), travel_extra(H), leave_behind)
		if(length(payload) > ((findtext(payload, "\"ship\":") || findtext(payload, "\"plane\":") || findtext(payload, "\"airship\":") || findtext(payload, "\"train\":") || findtext(payload, "\"vehicle\":")) ? REGION_TRAVEL_SHIP_PAYLOAD_MAX : REGION_TRAVEL_PAYLOAD_MAX))
			stayed[H] = "You carry too much to travel."
			continue
		// The destination decodes with the same rules; never escrow what it would drop.
		if(!region_travel_decode(payload))
			stayed[H] = "Something about you cannot make the journey. Ask an admin."
			continue
		// One request carries the whole party, each payload escaped as a JSON
		// string: whoever would take it past the agent's limit stays.
		var/size = length(json_encode(payload))
		var/list/record = scholar_records?[H.persistence_owner_ckey]
		if(record)
			size += length(json_encode(H.persistence_owner_ckey)) + length(json_encode(record)) + 2
		if(total + size > REGION_TRAVEL_PARTY_MAX)
			stayed[H] = "Too much is already going with this party. Travel again in a moment."
			continue
		total += size
		if(record)
			if(!return_scholars) return_scholars = list()
			return_scholars[H.persistence_owner_ckey] = record
		payloads += payload
		packed[H] = list(payload, items, H.client, leave_behind, "departure_turf" = get_turf(H))
	if(!payloads.len || (departure_whole_party() && payloads.len != members.len)) return
	// Hold the bodies and their items while the agent records the escrow, so
	// nothing can change. An involuntary departure must not move or let go of
	// anything on a refusal, so it is held right where the traveller stands.
	busy = TRUE
	var/turf/start = get_turf(src)
	var/in_place = departure_in_place()
	var/datum/travel_hold/hold
	if(in_place)
		if(!departure_already_held())
			var/list/guarded = list()
			for(var/mob/living/human/H in packed)
				guarded |= travel_hold_belongings(H)
			hold = travel_hold_begin(packed, destination_name(), guarded, preserve_pull = TRUE)
	else
		for(var/mob/living/human/H in packed)
			H.forceMove(src)
	var/obj/structure/vehicleparts/axis/locked_vehicle = departure_keyed_vehicle()
	var/list/result = transfer_bridge.begin_escrow(destination, payloads, departure_fast_escrow(), return_scholars, departure_escrow_guard(hold), locked_vehicle)
	busy = FALSE
	if(!result)
		for(var/mob/living/human/H in packed)
			if(!in_place)
				var/list/entry = packed[H]
				var/turf/origin = entry["departure_turf"]
				H.forceMove(origin && !QDELETED(origin) ? origin : start)
			stayed[H] = locked_vehicle ? "The receiving region could not confirm your vehicle's ignition lock. Nothing left this region." : "The trail is busy. Try again in a moment."
		if(hold) travel_hold_end(hold)
		return
	// Recorded: settle belongings and remove the travellers without sleeping.
	var/deferred_notice = departure_deferred_agent_notice() ? result["effect_id"] : null
	for(var/mob/living/human/H in packed)
		var/list/P = packed[H]
		departure_before_finish(H, P[4], start)
		if(deferred_notice && !P[3])
			var/list/row = agent_departure_row(H, destination, destination_name())
			if(row)
				transfer_bridge.defer_agent_departure(deferred_notice, row)
		depart_finish(H, P[1], P[2], P[3])
		departed += H
	departure_party_finished()
	if(hold) travel_hold_end(hold)
	shard_group.request_save_soon()

// Removes a traveller whose escrow is recorded. Never sleeps.
/obj/structure/region_gate/proc/depart_finish(mob/living/human/H, payload, list/items, client/C)
	// The dedicated worker's grant belongs to the departing player session.
	var/datum/agent_character/controller = agent_character_for(H)
	if(controller?.managed_worker || controller?.session_agent)
		controller.end_handover("cancelled: character departed")
	log_game("Region travel: [H.persistence_owner_ckey]'s character [H.real_name] left for [destination].")
	player_activity.depart(H, destination, payload)
	// Delete everything the traveller holds now, not only what was listed: the
	// payload carries the full amounts, so a stack split during the request
	// must not survive.
	for(var/slot_name in items)
		qdel(items[slot_name])
	for(var/obj/item/I in H.GetAllContents())
		if(!istype(I, /obj/item/organ) && !QDELETED(I)) qdel(I)
	for(var/obj/item/I in contents)
		qdel(I)
	var/fast = departure_fast_escrow()
	if(C)
		var/mob/new_player/lobby = new
		lobby.key = C.key
		if(fast)
			to_chat(C, SPAN_NOTICE("You set off for [destination_name()]. Join it to continue; if your character cannot be taken in there, you will find them back here."))
		else
			to_chat(C, SPAN_NOTICE("You set out for [destination_name()]. You can wait in its lobby until this region finishes its next save. If the voyage is turned back, you will find your character here."))
		shard_group.send_player_soon(C, destination)
	var/account = H.persistence_owner_ckey
	// Tells the agent where its character went, so it can follow (agent_travel.dm).
	if(!C && fast)
		agent_note_departure(H, destination, destination_name())
	qdel(H)
	// Tentative trips must not change home outside the durable transaction.
	// The active escrow bars duplicate login; arrival sets the new home.
	if(fast)
		spawn(0)
			region_home_note(account, "depart", destination)

// An admin ghost can follow a trail: their client goes to that land's server,
// nothing travels with them. Others' ghosts do nothing here.
/obj/structure/region_gate/attack_ghost(mob/user)
	if(!user || !user.client || !check_rights(R_ADMIN, FALSE, user)) return
	var/id = ghost_passage_destination()
	if(!shard_group.enabled || !istext(id) || !shard_group.peers[id]) return
	var/name = region_trail_name(id)
	if(WWinput(user, "Follow this trail to [name] as an admin? You join that land's server in its lobby; nothing here travels with you.", "Trail", "Stay", list("Go", "Stay")) != "Go") return
	if(!user.client || !check_rights(R_ADMIN, FALSE, user)) return
	log_admin("[key_name(user)] followed the trail at [x],[y],[z] to [id] as a ghost.")
	shard_group.send_player(user.client, id)

// Where an admin ghost following this gate goes.
/obj/structure/region_gate/proc/ghost_passage_destination()
	return destination

#undef REGION_TRAVEL_PAYLOAD_MAX
#undef REGION_TRAVEL_SHIP_PAYLOAD_MAX
#undef REGION_TRAVEL_PARTY_MAX
#undef REGION_TRAVEL_ITEMS_MAX

// ---------------------------------------------------------------- wounds

// Limbs a trip never takes off a body: losing one is death, not a wound.
var/global/list/region_travel_vital_limbs = list("head", "chest", "groin")

// Each hurt, broken or lost limb, as organ tag = list(brute, burn, broken)
// or "missing". Unhurt limbs are left out.
/mob/living/human/proc/region_travel_limbs()
	. = list()
	if(!species) return
	for(var/tag in species.has_limbs)
		var/obj/item/organ/external/E = organs_by_name[tag]
		if(!E || E.is_stump())
			if(!(tag in region_travel_vital_limbs)) .[tag] = "missing"
			continue
		var/brute = clamp(round(E.brute_dam), 0, 200)
		var/burn = clamp(round(E.burn_dam), 0, 200)
		var/broken = (E.status & ORGAN_BROKEN) ? 1 : 0
		if(brute || burn || broken) .[tag] = list(brute, burn, broken)

/proc/region_travel_limbs_valid(list/L)
	if(!islist(L) || L.len > 20) return FALSE
	for(var/tag in L)
		if(!istext(tag) || length(tag) > 16) return FALSE
		var/value = L[tag]
		if(value == "missing")
			if(tag in region_travel_vital_limbs) return FALSE
			continue
		var/list/V = value
		if(!islist(V) || V.len != 3) return FALSE
		for(var/i = 1 to 2)
			if(!isnum(V[i]) || V[i] < 0 || V[i] > 200 || V[i] != round(V[i])) return FALSE
		if(!(V[3] in list(0, 1))) return FALSE
	return TRUE

// Puts back what region_travel_limbs() recorded on a fresh body: lost limbs
// come off cleanly, and each wound is laid on its own limb as a bruise or a
// burn of the same size, never as a blow that could break, cut or sever more.
/mob/living/human/proc/region_travel_restore_limbs(list/limbs)
	for(var/tag in limbs)
		if(limbs[tag] != "missing") continue
		var/obj/item/organ/external/E = organs_by_name[tag]
		if(!E || E.is_stump() || (tag in region_travel_vital_limbs)) continue
		E.removed(null)
		qdel(E)
	for(var/tag in limbs)
		var/list/V = limbs[tag]
		if(!islist(V)) continue
		var/obj/item/organ/external/E = organs_by_name[tag]
		if(!E || E.is_stump()) continue
		if(V[1]) E.createwound(BRUISE, V[1])
		if(V[2]) E.createwound(BURN, V[2])
		E.update_damages()
		if(V[3])
			E.status |= ORGAN_BROKEN
			E.broken_description = "broken"
			E.perma_injury = E.brute_dam
	updatehealth()

// Only physical road and fixed-wing crossing gates carry a keyed axis.
/obj/structure/region_gate/proc/departure_keyed_vehicle()
	return null
