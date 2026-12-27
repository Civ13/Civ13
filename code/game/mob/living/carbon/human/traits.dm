/mob
	var/list/traits = list()
	// assoc cache so find_trait() is a hash lookup instead of a list scan;
	// anything that changes 'traits' after spawn must set traits_dirty = TRUE
	var/tmp/list/trait_cache = null
	var/tmp/traits_dirty = TRUE
//name = cost, exclusions, description

/// Returns TRUE when this mob has the trait tt.
/mob/proc/find_trait(var/tt = null)
	if (!tt)
		return FALSE
	if (traits_dirty || !trait_cache)
		trait_cache = list()
		for (var/t in traits)
			trait_cache[t] = TRUE
		traits_dirty = FALSE
	if (tt in trait_cache)
		return TRUE
var/global/list/trait_list = trait_list_table()

// Built in a proc: the engine puts every initialised global into one proc
// with a size limit, and this list is large.
/// Returns the table of all traits with their costs and descriptions.
/proc/trait_list_table()
	return list(
//	"Lactose Intolerance" = list(-1,list(),"You have the inability to digest dairy products and will get sick when you ingest them. (Get food poisoning from anytype of milk product)"),
//	"Skilled Archer" = list(3,list("Skilled Fighter"),"You are better at fighting with ranged weapons and running away. (Start with better Dexterity, and bow skills)"),
//	"Skilled Fighter" = list(3,list("Skilled Archer"),"You are better at fighting with your fists and melee weapons. (Start with better Strength, and sword skills)"),
	"Blind" = list(-6,list(),"You can not see, you may require aid."),
//	"Partial Blindness" = list(-2,list(),"You can barely see, you may require aid or sometype of instrument"),
	"Introverted" = list(1,list("Extroverted","Rallying Voice"),"In hunger-enabled modes, your mood settles higher with no other living humans within 3 tiles, and lower near them."),
	"Extroverted" = list(-1,list("Introverted","Recluse Scholar"),"In hunger-enabled modes, your mood settles higher near other living humans within 3 tiles, and lower when alone."),
	"Devout" = list(0,list(),"Reflection and prayer weigh more heavily on your focus (weight 5 instead of 2)."),
//	"Down Syndrome" = list(-5,list(),"You are very backward in your mental and physical development, you are no scolar. (Can't get Philo past 1.4, and has errors in speech and speech comes out slow)"),
//	"Sickle Celled Anemia" = list(-1,list(),"Your blood cells are not normal, and you have a higher chance of having Heart failure. (Random Heart attacks and pains in the chest and other parts in the body)"),
	"Hemophilia" = list(-2,list(),"Your blood does not clot normally. (Affected blood-loss paths remove 25% more blood)"),
//	"Spinal Paralysis" = list(-3,list(),"Your spine has been damaged long ago and aches (Your back hurts a lot and you'll soon become unable to walk)"),
//	"Schizophrenia" = list(-4,list(),"You hear things and see horrible images in your head later in your life (PTSD and voices in your head)"),
	"Dwarfism" = list(0,list("Gigantism","Tall","Short"),"Strength x0.7, crafting x1.5, food use x0.8 where hunger applies; size x0.8 on Nomads maps."),
	"Short" = list(-1,list("Gigantism","Tall","Dwarfism"),"Strength x0.85 and crafting x1.15; size x0.9 on Nomads maps."),
//	"Hyperpigmentation" = list(5,list(),"Your skin is covered in Darkened patches or spots on your skin. (You gain heat resistance a bit)"),
	"Tall" = list(1,list("Dwarfism","Short","Gigantism"),"Strength x1.15 and dexterity x0.85; size x1.1 on Nomads maps."),
	"Gigantism" = list(3,list("Dwarfism","Short","Tall"),"Strength x1.5, dexterity x0.7, movement speed multiplier x0.9, food use x1.4 where hunger applies; size x1.3 on Nomads maps."),
//	"Sixth Sense" = list(3,list(),"You can hear voices of people who are not even near you."),
	"Agile" = list(3,list("Slowness"),"Your movement speed multiplier is increased by 15%."),
	"Weak Immune System" = list(-3,list("Strong Immune System"),"You are more likely to get sick."),
	"Strong Immune System" = list(3,list("Weak Immune System"),"Reduces infection risk from several contaminated-water and environmental exposures; does not protect against every transmission route."),
	"Vegan" = list(-1,list("Carnivore","Cannibal"),"You refuse non-vegetarian snacks, though others can still force-feed you."),
	"Carnivore" = list(-1,list("Vegan"),"You refuse vegetarian snacks, though others can still force-feed you."),
	"Slowness" = list(-2,list("Agile"),"Your movement speed multiplier is reduced by 15%."),
//	"Bubonic Immunity" = list(5,list("Weak Immune System"),"Your body can survive the bubonic plague, unlike most people."),
//	"Cannibal" = list(4,list("Vegan"),"You can only eat human meat."),
//	"Tough Liver" = list(5,list(),"You have a higher tolerance when drinking Alcohol or when Poisoned."),
	"Flat Footed" = list(-1,list(),"Running uses twice the normal stamina per movement step."),
//	"Diabetes"= list(-3,list(),"You cannot eat a lot of sugery things. (Possibly to lose a limb due to insulin levels)"),
	"Baldness"= list(0,list(),"Cosmetic: bald hairstyle with no scalp hair growth; does not prevent facial hair."),
//	"Demi-God"= list(15,list(),"You are superior in many ways, but there are things still stronger than you. (Beyond max Strength, Dexterity or Philosophy, Crafting/ Speed Increase as well"),
	"Empathetic" = list(1,list(),"You can notice what type of mood someone is in when you look at them."),
	"Deaf" = list(-3,list(),"You cannot hear at all."),
	"Mute" = list(-2,list("Stutter"),"You cannot speak at all."),
	"Heat Tolerance" = list(2,list("Heat Sensitivity"),"Heat-discomfort damage multiplier x0.3; not immunity to fire or all heat damage. Nomad starting climate may replace this choice."),
	"Heat Sensitivity" = list(-2,list("Heat Tolerance"),"Heat-discomfort damage multiplier x2. Nomad starting climate may replace this choice."),
	"Cold Tolerance" = list(2,list("Cold Sensitivity"),"Cold-discomfort damage multiplier x0.3; not blanket cold immunity. Nomad starting climate may replace this choice."),
	"Cold Sensitivity" = list(-2,list("Cold Tolerance"),"Cold-discomfort damage multiplier x2. Nomad starting climate may replace this choice."),
	"Stutter"= list(-1,list("Mute"),"You have a permanent stutter."),
	"Quick Learner" = list(3,list("Slow Learner"),"All stat skills train 15% faster."),
	"Slow Learner" = list(-3,list("Quick Learner"),"All stat skills train 15% slower."),
	"Light Eater" = list(2,list("Glutton"),"Food use x0.85 where hunger applies."),
	"Glutton" = list(-2,list("Light Eater"),"Food use x1.2 where hunger applies."),
	"Deep Lungs" = list(2,list("Asthmatic"),"Stamina recovers 25% faster."),
	"Asthmatic" = list(-2,list("Deep Lungs"),"Stamina recovers 25% slower."),
	"Thick Skinned" = list(2,list("Low Pain Tolerance","Hardened Fighter"),"Pain from wounds x0.85."),
	"Low Pain Tolerance" = list(-2,list("Thick Skinned"),"Pain from wounds x1.2."),
	"Bookworm" = list(2,list("Dyslexic"),"Studying a research chapter takes 15% less time."),
	"Dyslexic" = list(-2,list("Bookworm"),"Studying a research chapter takes 25% longer."),
	"Steady Hands" = list(2,list("Butterfingers"),"Medical skill x1.15."),
	"Butterfingers" = list(-2,list("Steady Hands"),"Crafting and medical skill x0.9."),
	"Strong Back" = list(1,list("Bad Back","Quartermaster"),"Pulling carts, crates and bodies slows you 20% less."),
	"Bad Back" = list(-1,list("Strong Back"),"Pulling carts, crates and bodies slows you 25% more."),
	"Nearsighted" = list(-2,list("Blind"),"Past about 4 tiles the world fades into grey fog. Standing still lets you squint and thin it; corrective glasses or a monocle clear it."),
	"Farsighted" = list(-1,list("Blind"),"You squint for a moment before a paper or book opens, and studying, writing and copying take 50% longer. Corrective glasses or a monocle fix it."),
	"Squeamish" = list(-1,list("Hardened Fighter"),"Seeing someone maimed hurts your mood twice as much."),
	"Bee Sting Allergy" = list(-2,list("Sting Resistant"),"Bee stings hurt twice as much, and from the second sting your face swells and your throat tightens: you collapse, choking, for a while. It never kills, but keep away from angry bees."),
	"Sting Resistant" = list(1,list("Bee Sting Allergy"),"Bee stings hurt you a third as much and never knock you down."),
	"Hay Fever" = list(-1,list(),"Outdoors in spring or the wet season, pollen sets you sneezing now and then and blurs your eyes for a moment."),
	"Shellfish Allergy" = list(-1,list(),"Eating crab or lobster brings out an itchy rash and makes you throw up."),
	"Recluse Scholar" = list(0,list("Menacing","Hardened Fighter","Quartermaster","Green Thumb","Tinkerer","Wanderer","Rallying Voice","Extroverted"),"Playstyle. Studying and research are 25% faster with nobody else within 5 tiles, but 25% slower with people around, and your mood settles lower in crowds of 3 or more."),
	"Menacing" = list(0,list("Recluse Scholar","Hardened Fighter","Quartermaster","Green Thumb","Tinkerer","Wanderer","Rallying Voice"),"Playstyle. You can Intimidate someone who can see you, souring their mood a little, and wild grazing animals bolt from your glare. Others see you look dangerous, and you tutor students more slowly."),
	"Hardened Fighter" = list(0,list("Recluse Scholar","Menacing","Quartermaster","Green Thumb","Tinkerer","Wanderer","Rallying Voice","Thick Skinned","Squeamish"),"Playstyle. Sword and melee skill trains 50% faster and wounds hurt you 15% less. Crafting and scholarship train 25% slower."),
	"Quartermaster" = list(0,list("Recluse Scholar","Menacing","Hardened Fighter","Green Thumb","Tinkerer","Wanderer","Rallying Voice","Strong Back"),"Playstyle. Pulling carts, crates and bodies slows you 40% less, and you can count the items in a closed crate. Combat skills train 25% slower."),
	"Green Thumb" = list(0,list("Recluse Scholar","Menacing","Hardened Fighter","Quartermaster","Tinkerer","Wanderer","Rallying Voice"),"Playstyle. Farming trains 50% faster and harvests yield about 10% more. Hunting and combat skills train 25% slower."),
	"Tinkerer" = list(0,list("Recluse Scholar","Menacing","Hardened Fighter","Quartermaster","Green Thumb","Wanderer","Rallying Voice","Engineer"),"Playstyle. Crafting x1.1 and Engineering scholarship trains 50% faster. Strength x0.9."),
	"Wanderer" = list(0,list("Recluse Scholar","Menacing","Hardened Fighter","Quartermaster","Green Thumb","Tinkerer","Rallying Voice"),"Playstyle. You recover stamina 50% faster while on the move and use 10% less food where hunger applies. Your mood settles lower once you have stayed within 20 tiles of one spot for 45 minutes."),
	"Rallying Voice" = list(0,list("Recluse Scholar","Menacing","Hardened Fighter","Quartermaster","Green Thumb","Tinkerer","Wanderer","Introverted"),"Playstyle. When you shout, friendly people who hear you get a small mood lift, at most once every 2 minutes each. Your own mood settles lower when nobody is within 3 tiles."),
	"Engineer" = list(0,list("Strategist","Naturalist","Agronomist","Physician","Tinkerer"),"Field of study. Engineering research x1.1 and its scholarship grows 25% faster. Other disciplines except Basic Mathematics: research x0.9, scholarship grows 25% slower, their chapters take 15% longer to study. Can also be taken or dropped in play from the Scholarship tab."),
	"Strategist" = list(0,list("Engineer","Naturalist","Agronomist","Physician"),"Field of study. Military Science research x1.2 and its scholarship grows 25% faster. Other disciplines except Basic Mathematics: research x0.9, scholarship grows 25% slower, their chapters take 15% longer to study. Can also be taken or dropped in play from the Scholarship tab."),
	"Naturalist" = list(0,list("Engineer","Strategist","Agronomist","Physician"),"Field of study. Natural Science research x1.3 and its scholarship grows 25% faster. Other disciplines except Basic Mathematics: research x0.9, scholarship grows 25% slower, their chapters take 15% longer to study. Can also be taken or dropped in play from the Scholarship tab."),
	"Agronomist" = list(0,list("Engineer","Strategist","Naturalist","Physician"),"Field of study. Agriculture research x1.4 and its scholarship grows 25% faster. Other disciplines except Basic Mathematics: research x0.9, scholarship grows 25% slower, their chapters take 15% longer to study. Can also be taken or dropped in play from the Scholarship tab."),
	"Physician" = list(0,list("Engineer","Strategist","Naturalist","Agronomist"),"Field of study. Medicine research x1.4 and its scholarship grows 25% faster. Other disciplines except Basic Mathematics: research x0.9, scholarship grows 25% slower, their chapters take 15% longer to study. Can also be taken or dropped in play from the Scholarship tab."),
	"Autistic" = list(0,list(),"You study your special interest with deep, sustained focus: its chapters take 20% less time. Changing subjects takes settling in: the first chapter after you switch to a different discipline takes 35% longer. Your interest is your field of study, or one you choose from the Scholarship tab."),
	"ADHD" = list(0,list(),"You take in new material in fast bursts: the first minute of a reading sitting goes 30% faster, and the first five minutes at a research bench 20% faster. Long unbroken sessions wear on you: reading slows by 20% after three minutes, and bench work by 10% after twenty."),
	"Mechanic" = list(0,list("Gunsmith","Smith","Tailor","Carpenter","Navvy","Miner","Woodcutter"),"Trade. Your vehicle, aircraft, engine and submarine work takes 40% less time. Work of the other trades takes 10% longer. Crafting skill and recipes are not affected. Can also be taken or dropped in play with Choose trade."),
	"Gunsmith" = list(0,list("Mechanic","Smith","Tailor","Carpenter","Navvy","Miner","Woodcutter"),"Trade. Your gunsmithing, black powder gun assembly and fletching takes 30% less time. Work of the other trades takes 10% longer. Crafting skill and recipes are not affected. Can also be taken or dropped in play with Choose trade."),
	"Smith" = list(0,list("Mechanic","Gunsmith","Tailor","Carpenter","Navvy","Miner","Woodcutter"),"Trade. Your anvil and metal workbench work takes 25% less time. Work of the other trades takes 10% longer. Crafting skill and recipes are not affected. Can also be taken or dropped in play with Choose trade."),
	"Tailor" = list(0,list("Mechanic","Gunsmith","Smith","Carpenter","Navvy","Miner","Woodcutter"),"Trade. Your dressmaking and crafting from cloth, hides and leather takes 25% less time. Work of the other trades takes 10% longer. Crafting skill and recipes are not affected. Can also be taken or dropped in play with Choose trade."),
	"Carpenter" = list(0,list("Mechanic","Gunsmith","Smith","Tailor","Navvy","Miner","Woodcutter"),"Trade. Your crafting from wood and stone, and woodworking takes 8% less time. Work of the other trades takes 10% longer. Crafting skill and recipes are not affected. Can also be taken or dropped in play with Choose trade."),
	"Navvy" = list(0,list("Mechanic","Gunsmith","Smith","Tailor","Carpenter","Miner","Woodcutter"),"Trade. Your digging, trenching and raising or lowering ground takes 20% less time. Work of the other trades takes 10% longer. Crafting skill and recipes are not affected. Can also be taken or dropped in play with Choose trade."),
	"Miner" = list(0,list("Mechanic","Gunsmith","Smith","Tailor","Carpenter","Navvy","Woodcutter"),"Trade. Your mining of rock, seams and cave roofs takes 25% less time. Work of the other trades takes 10% longer. Crafting skill and recipes are not affected. Can also be taken or dropped in play with Choose trade."),
	"Woodcutter" = list(0,list("Mechanic","Gunsmith","Smith","Tailor","Carpenter","Navvy","Miner"),"Trade. Your tree felling takes 20% less time. Work of the other trades takes 10% longer. Crafting skill and recipes are not affected. Can also be taken or dropped in play with Choose trade."),

)

// Validate player choices, not runtime traits added by climate/background logic.
// Never mutate legacy choices: the player must explicitly correct them in setup.
/// Returns text describing what is wrong with trait_choices, or null when they are valid. check_budget also checks the point total.
/proc/get_trait_selection_error(trait_choices, check_budget = TRUE)
	if (!islist(trait_choices))
		return "Invalid trait data. Use Remove in character setup to clear it."
	var/list/seen = list()
	for (var/choice in trait_choices)
		if (!istext(choice) || !(choice in trait_list))
			return "Unknown trait. Remove the unrecognized entry in character setup."
		if (choice in seen)
			return "Duplicate trait: [choice]. Remove the repeated entry in character setup."
		seen += choice
	for (var/choice in trait_choices)
		var/list/exclusions = trait_list[choice][2]
		for (var/excluded in exclusions)
			if (excluded in trait_choices)
				return "Incompatible traits: [choice] and [excluded]. Remove one in character setup."
	if (check_budget && check_trait_points(trait_choices) > 0)
		return "Your traits are not balanced. The sum must be 0 or less."
	return null

// Injectable for deterministic fixtures; production uses BYOND's RNG.
/// Returns a random integer from 1 to upper. Can be replaced in tests.
/datum/trait_random_source/proc/next_integer(upper)
	return rand(1, upper)

// Bounded, biased sampling of valid prefixes, not uniform sampling of all sets.
// The current catalog has 65 entries. Refuse oversized future catalogs rather
// than silently truncating eligibility or letting a click do unbounded work.
/// Picks a random set of traits whose costs add up to zero, or returns null if that is not possible.
/proc/random_zero_point_traits(datum/trait_random_source/random_source = null)
	if (!islist(trait_list) || trait_list.len > 80)
		return null
	if (!random_source)
		random_source = new /datum/trait_random_source
	var/list/choices = list()
	var/list/result = null
	var/matches = 0
	for (var/choice in trait_list)
		var/list/singleton = list(choice)
		if (get_trait_selection_error(singleton, FALSE))
			continue
		choices += choice
		// Always consider eligible zero-cost traits, even if every trial skips.
		if (check_trait_points(singleton) == 0)
			matches++
			if (random_source.next_integer(matches) == 1)
				result = singleton.Copy()
	for (var/attempt = 1, attempt <= 64, attempt++)
		var/list/order = choices.Copy()
		for (var/i = order.len, i > 1, i--)
			order.Swap(i, random_source.next_integer(i))
		var/list/selected = list()
		for (var/choice in order)
			if (random_source.next_integer(2) == 1)
				continue
			var/list/candidate = selected.Copy()
			candidate += choice
			// Allow intermediate positive totals so later drawbacks can balance them.
			if (get_trait_selection_error(candidate, FALSE))
				continue
			selected = candidate
			if (check_trait_points(selected) == 0)
				matches++
				if (random_source.next_integer(matches) == 1)
					result = selected.Copy()
	// Null means exhausted/no nonempty result; callers must preserve old choices.
	if (!islist(result) || !result.len || get_trait_selection_error(result) || check_trait_points(result) != 0)
		return null
	return result
