/obj/item/weapon/material/kitchen
	icon = 'icons/obj/kitchen.dmi'

/*
 * Utensils
 */
/obj/item/weapon/material/kitchen/utensil
	w_class = ITEM_SIZE_TINY
	thrown_force_divisor = TRUE
	attack_verb = list("attacked", "stabbed", "poked")
	sharp = TRUE
	edge = TRUE
	force_divisor = 0.1 // 6 when wielded with hardness 60 (steel)
	thrown_force_divisor = 0.25 // 5 when thrown with weight 20 (steel)
	var/loaded	  //Descriptive string for currently loaded food object.
	var/loaded_non_vegetarian = FALSE
	var/tmp/loaded_satisfaction = 0
	var/tmp/loaded_biteamount = 0
	var/tmp/loaded_raw = FALSE
	var/tmp/loaded_radiation = 0
	var/tmp/loaded_shellfish = FALSE
	var/tmp/loaded_source_type = null
	var/tmp/loaded_value = 0
	var/tmp/loaded_nutrients = null
	var/tmp/list/loaded_diet_flavours = null
	var/tmp/loaded_is_prepared = FALSE
	var/tmp/loaded_meal_quality = 0
	var/tmp/loaded_meal_credit = 0
	var/scoop_food = TRUE
	var/shiv = 0
	var/usespeed = 0.2


/obj/item/weapon/material/kitchen/utensil/New()
	..()
	if (prob(60))
		pixel_y = rand(0, 4)
	create_reagents(5)
	return

/obj/item/weapon/material/kitchen/utensil/on_reagent_change()
	. = ..()
	if (!reagents?.total_volume && !isnull(loaded))
		loaded = null
		loaded_non_vegetarian = FALSE
		loaded_satisfaction = 0
		loaded_biteamount = 0
		loaded_raw = FALSE
		loaded_radiation = 0
		loaded_shellfish = FALSE
		loaded_source_type = null
		loaded_value = 0
		loaded_nutrients = null
		loaded_diet_flavours = null
		loaded_is_prepared = FALSE
		loaded_meal_quality = 0
		loaded_meal_credit = 0
		overlays.Cut()

/// Snapshots scooped food metadata and applies dental bite checks before transfer empties reagents.
/obj/item/weapon/material/kitchen/utensil/proc/utensil_capture_bite(mob/living/human/M)
	var/before_vol = reagents ? reagents.total_volume : 0
	var/before_food = reagents ? (reagents.get_reagent_amount("nutriment") + reagents.get_reagent_amount("protein")) : 0
	var/list/bite = list(
		"name" = loaded,
		"before_vol" = before_vol,
		"before_food" = before_food,
		"satisfaction" = loaded_satisfaction,
		"biteamount" = loaded_biteamount,
		"raw" = loaded_raw,
		"radiation" = loaded_radiation,
		"shellfish" = loaded_shellfish,
		"source_type" = loaded_source_type,
		"value" = loaded_value,
		"nutrients" = loaded_nutrients,
		"diet_flavours" = loaded_diet_flavours,
		"is_prepared" = loaded_is_prepared,
		"meal_quality" = loaded_meal_quality,
		"meal_credit" = loaded_meal_credit,
	)
	if (istype(M) && reagents && before_vol > 0)
		M.dental_bite(src, before_vol)
	return bite

/// Checks dietary abstinence rules against scooped food source type and flavour lineage.
/obj/item/weapon/material/kitchen/utensil/proc/utensil_god_conduct_eat(mob/living/human/M, source_type, list/shares)
	var/list/rules = M.god_conduct_rules()
	if (!rules || !("abstain" in rules))
		return
	var/list/banned = rules["abstain"]
	var/list/flavours = islist(shares) ? shares : list()
	var/meat = ispath(source_type, /obj/item/weapon/reagent_containers/food/snacks/meat) || (flavours["meat"] || 0) + (flavours["canned meat"] || 0) >= 0.2
	var/fish = (flavours["fish"] || 0) + (flavours["salmon"] || 0) >= 0.2
	if ((meat && ("meat" in banned)) || (fish && ("fish" in banned)))
		M.faith_break("abstain")

/// Applies bite consumption effects (mood, meal credit, diet, taboos, allergies, raw poison) after utensil ingestion.
/obj/item/weapon/material/kitchen/utensil/proc/utensil_consume_effects(mob/living/human/M, mob/user, list/bite = null, swallowed = 0)
	if (!istype(M) || swallowed <= 0 || !islist(bite))
		return
	var/after_vol = reagents ? reagents.total_volume : 0
	var/after_food = reagents ? (reagents.get_reagent_amount("nutriment") + reagents.get_reagent_amount("protein")) : 0
	var/food_eaten = max(0, bite["before_food"] - after_food)
	var/before_vol = bite["before_vol"]
	var/value_eaten = bite["value"]
	if (after_vol > 0 && before_vol > 0)
		var/remaining_share = clamp(after_vol / before_vol, 0, 1)
		value_eaten = max(0, bite["value"] * (1 - remaining_share))
		loaded_value = max(0, bite["value"] - value_eaten)
	M.note_meal(bite["name"], value_eaten, bite["nutrients"])
	var/quality = bite["meal_quality"]
	if (bite["is_prepared"])
		var/paid_credit = min(food_eaten, max(0, bite["meal_credit"]))
		if (after_vol > 0)
			loaded_meal_credit = max(0, bite["meal_credit"] - food_eaten)
		if (quality > 0 && paid_credit > 0)
			M.credit_prepared_meal(quality, paid_credit)
			M.diet_credit_dish(quality, paid_credit, bite["diet_flavours"])
	else if (quality > 0 && food_eaten > 0)
		M.credit_prepared_meal(quality, food_eaten)
		M.diet_credit_dish(quality, food_eaten, bite["diet_flavours"])
	var/sat = bite["satisfaction"]
	var/bites = bite["biteamount"]
	if (sat && bites > 0)
		if (M.orc || M.crab || M.wolfman)
			M.adjust_mood(abs(ceil(sat / bites)), "the food you ate")
		else
			M.adjust_mood(ceil(sat / bites), "the food you ate")
		if (sat < 0 && !ceil(sat / bites))
			M.adjust_mood((M.orc || M.crab || M.wolfman) ? 1 : -1, "the food you ate")
	if (sat > 0)
		M.need_note_meal()
		if (locate(/obj/structure/table) in range(1, M))
			M.mood_leisure("a meal at a table", 3, 6000)
	if (bite["shellfish"] && M.find_trait("Shellfish Allergy"))
		M.shellfish_reaction()
	var/source_type = bite["source_type"]
	if (M.divine_patron)
		utensil_god_conduct_eat(M, source_type, bite["diet_flavours"])
	taboo_on_eat(M, src, source_type)
	if (bite["raw"] && !M.orc && !M.crab && !M.wolfman && !M.lizard)
		var/raw_poison = pick(0, 0, 1)
		if (raw_poison)
			M.reagents.add_reagent("food_poisoning", raw_poison)
			log_food_toxin(M, src, list("food_poisoning" = raw_poison), "raw food bite roll (1 in 3 per bite; orcs, crabs, wolfmen and lizards are exempt)", "raw-food roll")
	M.rad_act(bite["radiation"])

/obj/item/weapon/material/kitchen/utensil/attack(mob/living/human/M as mob, mob/living/human/user as mob)
	if (!istype(M))
		return ..()

	if (user.a_intent != I_HELP || !scoop_food)
		if (user.targeted_organ == "eyes")
			return eyestab(M,user)
		else if (user.targeted_organ == "head" && (sharp || edge) && ishuman(M))
			M.resolve_item_attack(src, user, user.targeted_organ)
		else
			return ..()

	if (reagents.total_volume > 0)
		if (M == user)
			if (!M.can_eat(loaded) || (!isnull(loaded) && !M.can_eat_solid_food_diet(loaded_non_vegetarian)))
				return
			else if (M.get_fullness() > M.food_fullness_limit())
				to_chat(user, "<span class='danger'>You cannot force any more food to go down your throat.</span>")
				return
			var/food_name = loaded
			var/list/bite = utensil_capture_bite(M)
			var/swallowed = reagents.trans_to_mob(M, reagents.total_volume, CHEM_INGEST)
			utensil_consume_effects(M, user, bite, swallowed)
			meal_bite_eaten(M) // clean_tableware.dm
			M.visible_message("<span class='notice'>\The [user] eats some [food_name] from \the [src].</span>")
		else
			user.visible_message("<span class='warning'>\The [user] begins to feed \the [M]!</span>")
			if (!(M.can_force_feed(user, loaded) && do_mob(user, M, 5 SECONDS)))
				return
			if (!reagents.total_volume || !M.can_finish_force_feed(user, loaded))
				return
			var/food_name = loaded
			var/list/bite = utensil_capture_bite(M)
			var/swallowed = reagents.trans_to_mob(M, reagents.total_volume, CHEM_INGEST)
			utensil_consume_effects(M, user, bite, swallowed)
			meal_bite_eaten(M) // clean_tableware.dm
			M.visible_message("<span class='notice'>\The [user] feeds some [food_name] to \the [M] with \the [src].</span>")
			// Past capacity it still goes down, but it comes back up.
			if (M.is_overfed())
				M.overfed_vomit(user)
		playsound(M.loc,"eat", rand(20,45), TRUE)
		return
	else
		to_chat(user, "<span class='warning'>You don't have anything on \the [src].</span>")	//if we have help intent and no food scooped up DON'T STAB OURSELVES WITH THE FORK
		return

/obj/item/weapon/material/kitchen/utensil/fork
	name = "fork"
	desc = "It's a fork. Sure is pointy."
	icon_state = "fork"

/obj/item/weapon/material/kitchen/utensil/chopsticks
	name = "chopsticks"
	desc = "It's pair of chopsticks. Wan' sum rice muhda fukka?"
	icon_state = "chopsticks"
	material = "wood"
	applies_material_colour = FALSE
/obj/item/weapon/material/kitchen/utensil/spoon
	name = "spoon"
	desc = "It's a spoon. You can see your own upside-down face in it."
	icon_state = "spoon"
	attack_verb = list("attacked", "poked")
	edge = FALSE
	sharp = FALSE
	force_divisor = 0 //no dmg. no more memes
/*
 * Knives
 */

/obj/item/weapon/material/kitchen/utensil/knife
	tool_flags = TOOL_KNIFE
	name = "knife"
	desc = "A knife for eating with. Can cut through any food."
	icon_state = "knife"
	force_divisor = 0.1 // 6 when wielded with hardness 60 (steel)
	scoop_food = FALSE
	slot_flags = SLOT_BELT|SLOT_POCKET//|SLOT_MASK
	edge = TRUE
	sharp = TRUE
	var/atk_mode = SLASH
	var/suicide = FALSE // for the hari kiri action

/// Makes user stab themselves with the knife.
/obj/item/weapon/material/kitchen/utensil/knife/proc/handle_suicide(mob/living/user)
	if (!ishuman(user))
		return
	var/mob/living/human/M = user
	suicide = TRUE
	M.visible_message("<span class = 'red'>[user] sticks [M.gender == FEMALE ? "her" : "his"] [src] in [M.gender == FEMALE ? "her" : "his"] gut.</span>")
	if (!do_after(user, 60))
		M.visible_message("<span class = 'notice'>[user] failed to commit suicide.</span>")
		suicide = FALSE
		return
	else
		to_chat(user, "<span class = 'notice'>Ow...</span>")
		user.apply_effect(110,AGONY,0)
		user.apply_damage(src.sharpness*2.5, "brute", "groin")
		user.death()
		user.visible_message("<span class = 'warning'>[user] cuts themselves open.</span>")
		M.append_attack_log("\[[time_stamp()]\] [M]/[M.ckey]</b> disemboweled themselves.")
		suicide = FALSE

/obj/item/weapon/material/kitchen/utensil/knife/attack(atom/A, mob/living/user, target_zone)
	if (A == user)
		if (target_zone == "groin" && !suicide)
			handle_suicide(user)
			return TRUE
	return ..(A, user, target_zone)

/obj/item/weapon/material/kitchen/utensil/knife/razorblade
	name = "razor blade"
	desc = "A folding blade, used to cut beard and hairs. Aim at the head or face on any intent but harm to groom."
	icon = 'icons/obj/items.dmi'
	icon_state = "razorblade"
	item_state = "knife"
	force_divisor = 0.2
	w_class = ITEM_SIZE_TINY

/obj/item/weapon/material/kitchen/utensil/knife/attack_self(mob/user)
	..()
	if(atk_mode == SLASH)
		atk_mode = STAB
		to_chat(user, "<span class='notice'>You will now stab.</span>")
		edge = FALSE
		sharp = TRUE
		attack_verb = list("stabbed")
		hitsound = "stab_sound"
		return

	else if(atk_mode == STAB)
		atk_mode = SLASH
		to_chat(user, "<span class='notice'>You will now slash.</span>")
		attack_verb = list("slashed", "diced")
		hitsound = "slash_sound"
		edge = TRUE
		sharp = TRUE
		return

// Any intent but harm on the head or face grooms; harm still cuts.
/obj/item/weapon/material/kitchen/utensil/knife/razorblade/attack(mob/living/human/M as mob, mob/living/user as mob)
	if (user.a_intent != I_HARM && (user.targeted_organ in list("head", "eyes", "mouth")) && ishuman(M) && ishuman(user) && (within_reach(user, M) || M == user))
		groom(M, user)
		return TRUE
	return ..()

/// Starts cutting M's hair for user, using the haircut window for connected players.
/obj/item/weapon/material/kitchen/utensil/knife/razorblade/proc/groom(mob/living/human/M, mob/living/human/user)
	// A connected player picks the cut in the Haircut window (haircut_window.dm),
	// for their own hair or someone else's. Clientless actors keep the prompts.
	var/client/C = user.client
	if (!C)
		return groom_classic(M, user)
	if (!grooming_valid(M, user))
		return
	var/datum/grooming_preview/P = C.grooming_preview
	if (P)
		if (P.cutting)
			return
		qdel(P)
	P = new(user, M, src)
	C.grooming_preview = P
	P.ui_interact(user)

/// Cuts M's hair for user using text prompts instead of the haircut window.
/obj/item/weapon/material/kitchen/utensil/knife/razorblade/proc/groom_classic(mob/living/human/M, mob/living/human/user)
	if (M == user)
		user.visible_message("[user] starts cutting their own hair...", "You start cutting your hair...")
	else
		user.visible_message("[user] starts cutting [M]'s hair...", "You start cutting [M]'s hair...")
	user.limb_work_as(M == user ? "shave" : "comb")
	if (!do_after(user, 80, M))
		return
	var/list/hairlist = M.generate_valid_hairstyles(1,1)
	var/new_hstyle = WWinput(user, "Please select a hair style.", "Grooming", WWinput_first_choice(hairlist), WWinput_list_or_null(hairlist))
	if (new_hstyle && (new_hstyle in hairlist))
		var/changed_hair = new_hstyle != M.h_style
		M.h_style = new_hstyle
		M.hair_design = null
		var/datum/sprite_accessory/S = hair_styles_list[new_hstyle]
		if (S)
			M.h_growth = S.growth
		if (changed_hair || !M.hair_can_tie_back())
			M.hair_tied_back = FALSE
	if (M.gender == MALE)
		var/list/fhairlist = M.generate_valid_facial_hairstyles(1)
		var/new_fstyle = WWinput(user, "Please select a facial hair style.", "Grooming", WWinput_first_choice(fhairlist), WWinput_list_or_null(fhairlist))
		if (new_fstyle && (new_fstyle in fhairlist))
			M.f_style = new_fstyle
			var/datum/sprite_accessory/F = facial_hair_styles_list[new_fstyle]
			if (F)
				M.f_growth = F.growth
	M.update_hair()
	M.update_body()
	user.visible_message("[user] finishes cutting [M == user ? "their own" : "[M]'s"] hair.", "You finish cutting [M == user ? "your" : "[M]'s"] hair.")

/// Returns TRUE when user can still groom M with this razor.
/obj/item/weapon/material/kitchen/utensil/knife/razorblade/proc/grooming_valid(mob/living/human/M, mob/living/human/user)
	if (QDELETED(src) || QDELETED(M) || QDELETED(user) || user.get_active_hand() != src || user.incapacitated() || user.a_intent == I_HARM)
		return FALSE
	if (!M.species || !M.body_build || (M != user && !within_reach(user, M)))
		return FALSE
	var/obj/item/organ/external/head/H = M.get_organ("head")
	return H && !H.is_stump()

// The styles a razor can leave M with now: nothing longer than the hair is.
/// Returns the hairstyles M can be given with the razor.
/obj/item/weapon/material/kitchen/utensil/knife/razorblade/proc/grooming_hair_choices(mob/living/human/M)
	return M.generate_valid_hairstyles(TRUE, TRUE)

/// Returns the facial hairstyles M can be given, only for male characters.
/obj/item/weapon/material/kitchen/utensil/knife/razorblade/proc/grooming_beard_choices(mob/living/human/M)
	return M.gender == MALE ? M.generate_valid_facial_hairstyles(TRUE) : list()

// The timed cut to a pair of styles chosen in the Haircut window. Either may
// be the style M already has. Everything is checked again after the wait.
/// Changes M's hair and facial hair to new_hstyle and new_fstyle for user. Returns FALSE if nothing changed.
/obj/item/weapon/material/kitchen/utensil/knife/razorblade/proc/groom_cut(mob/living/human/M, mob/living/human/user, new_hstyle, new_fstyle)
	var/old_hstyle = M.h_style
	var/old_fstyle = M.f_style
	if (!grooming_valid(M, user) || (new_hstyle == old_hstyle && new_fstyle == old_fstyle))
		return FALSE
	if (M == user)
		user.visible_message("[user] starts cutting their own hair...", "You start cutting your hair...")
	else
		user.visible_message("[user] starts cutting [M]'s hair...", "You start cutting [M]'s hair...")
	if (!do_after(user, 80, M) || !grooming_valid(M, user) || M.h_style != old_hstyle || M.f_style != old_fstyle)
		return FALSE
	if (new_hstyle != old_hstyle && !(new_hstyle in grooming_hair_choices(M)))
		return FALSE
	if (new_fstyle != old_fstyle && !(new_fstyle in grooming_beard_choices(M)))
		return FALSE
	if (new_hstyle != old_hstyle)
		M.hair_tied_back = FALSE
		var/datum/sprite_accessory/S = hair_styles_list[new_hstyle]
		M.h_style = new_hstyle
		M.h_growth = S.growth
		M.hair_design = null
	if (new_fstyle != old_fstyle)
		var/datum/sprite_accessory/F = facial_hair_styles_list[new_fstyle]
		M.f_style = new_fstyle
		M.f_growth = F.growth
	M.update_hair()
	M.update_body()
	user.visible_message("[user] finishes cutting [M == user ? "their own" : "[M]'s"] hair.", "You finish cutting [M == user ? "your" : "[M]'s"] hair.")
	return TRUE

/obj/item/weapon/material/kitchen/utensil/knife/shank
	name = "shank"
	desc = "A small self-made knife."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "steelshank"
	item_state = "knife"
	applies_material_colour = FALSE
	unbreakable = FALSE
	drawsound = 'sound/items/unholster_knife.ogg'
	force_divisor = 0.4
	default_material = "steel"

/obj/item/weapon/material/kitchen/utensil/knife/shank/glass
	name = "shank"
	icon_state = "glassshank"
	force_divisor = 0.45
	default_material = "glass"

/obj/item/weapon/material/kitchen/utensil/knife/shank/iron
	name = "shank"
	icon_state = "ironshank"
	force_divisor = 0.4
	default_material = "iron"
/obj/item/weapon/material/kitchen/utensil/knife/shank/wood
	name = "shank"
	icon_state = "woodshank"
	applies_material_colour = FALSE
	force_divisor = 0.35
	default_material = "wood"

/obj/item/weapon/material/kitchen/utensil/knife/bowie
	name = "bowie knife"
	desc = "A rather large bowie knife."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "bowie_knife"
	item_state = "knife"
	applies_material_colour = FALSE
	unbreakable = TRUE
	drawsound = 'sound/items/unholster_knife.ogg'
	force_divisor = 0.6

/obj/item/weapon/material/kitchen/utensil/knife/bowie/iron
	default_material = "iron"

/obj/item/weapon/material/kitchen/utensil/knife/dagger
	name = "dagger"
	desc = "A dagger with two sharp edges alongside a very sharp point."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "dagger"
	item_state = "knife"
	applies_material_colour = FALSE
	unbreakable = TRUE
	drawsound = 'sound/items/unholster_knife.ogg'
	force_divisor = 0.76

/obj/item/weapon/material/kitchen/utensil/knife/dagger/iron
	default_material = "iron"

/obj/item/weapon/material/kitchen/utensil/knife/switchblade
	name = "switchblade knife"
	desc = "A sharp, concealable, spring-loaded knife."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "switchblade"
	item_state = null
	applies_material_colour = FALSE
	unbreakable = TRUE
	hitsound = null
	attack_verb = list("patted", "tapped")
	force_divisor = 0.05
	w_class = ITEM_SIZE_SMALL
	throwforce = 0
	throw_speed = 3
	throw_range = 5
	secondary_action = TRUE
	drawsound = 'sound/weapons/hiddenblade_deploy.ogg'
	var/active = FALSE

/obj/item/weapon/material/kitchen/utensil/knife/switchblade/update_icon()
	if(active)
		icon_state = "switchblade_open"
		item_state = "knife"
	else
		icon_state = "switchblade"
		item_state = null

/obj/item/weapon/material/kitchen/utensil/knife/switchblade/update_force()
	if(active)
		edge = TRUE
		sharp = TRUE
		hitsound = 'sound/weapons/bladeslice.ogg'
		w_class = ITEM_SIZE_NORMAL
		force_divisor = 0.7
		attack_verb = list("attacked", "slashed", "stabbed", "sliced", "torn", "ripped", "diced", "cut")
	else
		edge = FALSE
		sharp = FALSE
		hitsound = initial(hitsound)
		w_class = initial(w_class)
		force_divisor = initial(force_divisor)
		attack_verb = initial(attack_verb)
	..()
	if(active)
		throwforce = 5

/obj/item/weapon/material/kitchen/utensil/knife/switchblade/secondary_attack_self(mob/living/human/user)
	if(!active)
		visible_message("<span class='warning'>With a simple press, [user] extends the blade on their switchblade knife.</span>", 3)
		playsound(loc, 'sound/weapons/switchblade.ogg', 15, 1)
		active = TRUE
	else
		visible_message("<span class='notice'>\The [user] retracts the blade on their switchblade knife.</span>", 3)
		active = FALSE
	update_force()
	update_icon()
	add_fingerprint(user)

/obj/item/weapon/material/kitchen/utensil/knife/fancy
	name = "fancy knife"
	desc = "A expensive knife."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "fancyknife"
	item_state = "knife"
	applies_material_colour = FALSE
	unbreakable = TRUE
	drawsound = 'sound/items/unholster_knife.ogg'
	force_divisor = 0.3

/obj/item/weapon/material/kitchen/utensil/knife/fancy/silver
	default_material = "silver"

/obj/item/weapon/material/kitchen/utensil/knife/trench
	name = "trench knife"
	desc = "A rather large knife."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "trenchknife"
	item_state = "knife"
	applies_material_colour = FALSE
	unbreakable = TRUE
	drawsound = 'sound/items/unholster_knife.ogg'
	force_divisor = 0.7

/obj/item/weapon/material/kitchen/utensil/knife/trench/iron
	default_material = "iron"

/obj/item/weapon/material/kitchen/utensil/knife/meat
	name = "meat knife"
	desc = "A rather medium knife."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "meatknife"
	item_state = "knife"
	applies_material_colour = FALSE
	unbreakable = TRUE
	drawsound = 'sound/items/unholster_knife.ogg'
	force_divisor = 0.4

/obj/item/weapon/material/kitchen/utensil/knife/shaggers
	name = "shagger knife"
	desc = "A makeshift knife made poorly by ghetto folks."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "shagger"
	item_state = "knife"
	applies_material_colour = FALSE
	unbreakable = TRUE
	drawsound = 'sound/items/unholster_knife.ogg'
	force_divisor = 0.4

/obj/item/weapon/material/kitchen/utensil/knife/fish
	name = "fish knife"
	desc = "A rather medium knife."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "fishknife"
	item_state = "knife"
	applies_material_colour = FALSE
	unbreakable = TRUE
	drawsound = 'sound/items/unholster_knife.ogg'
	force_divisor = 0.5

/obj/item/weapon/material/kitchen/utensil/knife/fish/silver
	default_material = "silver"

/obj/item/weapon/material/kitchen/utensil/knife/tacticalknife
	name = "tactical knife"
	desc = "A rather tactical knife."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "tacticalknife"
	item_state = "knife"
	applies_material_colour = FALSE
	unbreakable = TRUE
	drawsound = 'sound/items/unholster_knife.ogg'
	force_divisor = 0.6

/obj/item/weapon/material/kitchen/utensil/knife/blackknife
	name = "black knife"
	desc = "A rather large knife."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "blackknife"
	item_state = "knife"
	applies_material_colour = FALSE
	unbreakable = TRUE
	drawsound = 'sound/items/unholster_knife.ogg'
	force_divisor = 0.6

/obj/item/weapon/material/kitchen/utensil/knife/military
	name = "military knife"
	desc = "A rather large knife."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "militaryknife"
	item_state = "knife"
	applies_material_colour = FALSE
	unbreakable = TRUE
	drawsound = 'sound/items/unholster_knife.ogg'
	force_divisor = 0.9

/obj/item/weapon/material/kitchen/utensil/knife/military/iron
	default_material = "iron"

/obj/item/weapon/material/kitchen/utensil/knife/shadowdagger
	name = "shadow dagger"
	desc = "A tactical knife."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "smolknife"
	item_state = "knife"
	applies_material_colour = FALSE
	unbreakable = TRUE
	drawsound = 'sound/items/unholster_knife.ogg'
	force_divisor = 0.6

/obj/item/weapon/material/kitchen/utensil/knife/shadowdaggersal
	name = "shadow dagger"
	desc = "A tactical knife."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "salamon"
	item_state = "knife"
	applies_material_colour = FALSE
	unbreakable = TRUE
	drawsound = 'sound/items/unholster_knife.ogg'
	force_divisor = 0.6

/obj/item/weapon/material/kitchen/utensil/knife/bread
	name = "bread knife"
	desc = "A rather large knife."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "breadknife"
	item_state = "knife"
	applies_material_colour = FALSE
	unbreakable = TRUE
	drawsound = 'sound/items/unholster_knife.ogg'
	force_divisor = 0.2

/obj/item/weapon/material/kitchen/utensil/knife/survival
	name = "survival knife"
	desc = "A small compact survival knife."
	icon = 'icons/obj/weapons.dmi'
	icon_state = "survivalknife"
	item_state = "knife"
	applies_material_colour = FALSE
	unbreakable = TRUE
	drawsound = 'sound/items/unholster_knife.ogg'
	force_divisor = 0.4

/obj/item/weapon/material/kitchen/utensil/knife/bone
	name = "tribal bone knife"
	desc = "A small knife with a bone blade and ridged handle."
	icon = 'icons/obj/kitchen.dmi'
	icon_state = "boneknife"
	item_state = "knife"
	applies_material_colour = FALSE
	unbreakable = TRUE
	drawsound = 'sound/items/unholster_knife.ogg'
	force_divisor = 0.1
	default_material = "bone"

/obj/item/weapon/material/kitchen/utensil/knife/bone/New()
	..()
	name = "bone knife"

/obj/item/weapon/material/kitchen/utensil/knife/circumcision
	name = "circumcision knife"
	desc = "A small knife with a bone handle, used to perform circumcisions."
	icon = 'icons/obj/kitchen.dmi'
	icon_state = "circumcision"
	item_state = "knife"
	applies_material_colour = FALSE
	unbreakable = TRUE
	drawsound = 'sound/items/unholster_knife.ogg'
	force_divisor = 0.1

/obj/item/weapon/material/kitchen/utensil/knife/circumcision/New()
	..()
	name = "circumcision knife"

/obj/item/weapon/material/kitchen/utensil/knife/circumcision/attack(target as mob, mob/living/user as mob)
	if (istype(target, /mob/living/human))
		var/mob/living/human/H = target
		if (user.a_intent == I_HELP && H.gender == MALE)
			if (H.circumcised)
				to_chat(user, "<span class = 'notice'>[H] is already circumcised!</span>")
				return
			else
				visible_message("<span class = 'notice'>[user] starts to circumcise [H]...</span>")
				if (do_after(user, 90, H) && !H.circumcised)
					visible_message("<span class = 'notice'>[user] successfully circumcises [H].</span>")
					H.circumcised = TRUE
					return
				else
					return ..()
		else
			return ..()
	else
		return ..()

/obj/item/weapon/material/kitchen/utensil/knife/attack(target as mob, mob/living/user as mob)
	return ..()

/obj/item/weapon/material/kitchen/utensil/knife/iron
	default_material = "iron"

/obj/item/weapon/material/kitchen/utensil/knife/bronze
	default_material = "bronze"

/obj/item/weapon/material/kitchen/utensil/knife/steel
	default_material = "steel"

/obj/item/weapon/material/kitchen/utensil/knife/wood
	default_material = "wood"

/obj/item/weapon/material/kitchen/utensil/knife/hook
	name = "meat hook"
	desc = "A sharp, metal hook what sticks into things."
	icon_state = "hook_knife"
	item_state = "hook_knife"

/obj/item/weapon/material/kitchen/utensil/knife/butcher
	name = "butcher's cleaver"
	icon = 'icons/obj/kitchen.dmi'
	icon_state = "butch"
	desc = "A huge knife used for chopping and chopping up meat."
	edge = FALSE
	force_divisor = 0.25 // 15 when wielded with hardness 60 (steel)
	attack_verb = list("cleaved", "slashed", "sliced", "torn", "ripped", "diced", "cut")
	drawsound = 'sound/items/unholster_knife.ogg'
	unbreakable = TRUE

/obj/item/weapon/material/kitchen/utensil/knife/tanto
	name = "tanto"
	desc = "A knife used by the japanese for centuries. Made to slice and slash, not chop or saw. Often the tool of choice for ritual suicide."
	icon_state = "tanto"
	item_state = "tanto"
	block_chance = 10
	force_divisor = 0.4 // 42 when wielded with hardness 60 (steel)
	thrown_force_divisor = 0.8 // 10 when thrown with weight 20 (steel)
	value = 60
	cooldownw = 6



/*
 * Rolling Pins
 */

/obj/item/weapon/material/kitchen/rollingpin
	name = "rolling pin"
	desc = "Used to knock out the Bartender."
	icon_state = "rolling_pin"
	attack_verb = list("bashed", "battered", "bludgeoned", "thrashed", "whacked")
	default_material = "wood"
	force_divisor = 0.7 // 10 when wielded with weight 15 (wood)
	thrown_force_divisor = TRUE // as above
	hitsound = "swing_hit"
	flammable = TRUE
/obj/item/weapon/material/kitchen/rollingpin/attack(mob/living/M as mob, mob/living/user as mob)
	return ..()
