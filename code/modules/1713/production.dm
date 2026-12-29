//TO DO TODO: CHECK ALL attack_by it MUST return TRUE or FALSE if we don't want after_atttack call

//var/const/MOOD_LOSS_PER_DECISECOND_OF_MENTAL_WORK = 0.1 //it's good values, but if no restoration of mood by resting - no way to use it
//var/const/MOOD_LOSS_PER_DECISECOND_OF_PHYSICAL_WORK = 0.05
/var/const/MOOD_LOSS_PER_DECISECOND_OF_MENTAL_WORK = 0 //setting it to 0, because have no normal mood restoration TO DO TODO: make some mood restoration on resting and sleeping, also make meditation (religion?)
/var/const/MOOD_LOSS_PER_DECISECOND_OF_PHYSICAL_WORK = 0 //setting it to 0, because have no normal mood restoration
//TO DO TODO: Make some normalization of mood to normal state (not 100, but 50 for full water and food lvl) with time depending on the state: rest, sleep, awake
/var/const/STAMINA_LOSS_BASE_PER_DECISECOND_SDS_OF_WORK = 0 //(summ of used strength, dexterity and stamina itself in deciseconds)
/var/const/TIME_TO_DRY = 1200 //TO DO: Add dry_transform() procedure, which will replace the old mechanics of items with the mechanics of changing reagents in dried items.
//TO DO TODO: Make this proc global using
/mob/living/human/var/tmp/last_mood_check = 0

/mob/living/human/proc/in_mood(no_mood_check_treshold = 38)
	return TRUE //This is temporary! TO DO TODO: Return this function after reworking mood restoration and mood buff/debuff system
/*
	//checking mood for doing anything
	if (world.timeofday<src.last_mood_check) //prevent mood check spam
		src.mood -= 0.25
		to_chat(src, "<span class='warning'>You are far too upset to work, restore your mood first! Wait 5 seconds at minimum before trying again.</span>")
		return FALSE
	if (src.mood > no_mood_check_treshold)
		return TRUE
	if (prob(src.mood * 1.5))
		return TRUE
	else
		to_chat(src, "<span class='warning'>You are not in the mood to do this. Relax first.</span>")
		src.last_mood_check = world.timeofday + 45
		return FALSE
*/

// TO DO TODO: Make this universal proc for all experience gains
/mob/living/human/proc/give_exp(var/list/exp_skills_list, var/list/exp_skills_percent = list(), work_amount = 10, no_emotes = FALSE, no_msg = FALSE, change_mood_coefficient = 1, EUREKA_chance = 0.5, breakthrough_chance = 5 , fail_chance = 0, EPIC_fail_chance = 0)
	// returns 0 - nothing happens, 1 - breaktrough, 2 - EUREKA, -1 - fail, -2 - EPIC fail
	// exp_skills_list - list of skills how it declared in human_defines.dm, f.e. list("swords","strength","dexterity","stamina") or empty list if you want simply generate chance
	// exp_skills_percent - list of percent distribution of gain experience, f.e. list(85,5,5,5) or empty list, if you want equal distribution in skills experience
	// 		if you want to give more experience for any reason, then you can exceed 100% of the total experience (this will work wor mood gains too), f.e. list(130,5,5,5)
	// work_amount - in deciseconds work amount
	// no_emotes - set it to TRUE if no emotes when procedure work
	// no_msg - set it to TRUE if no messages to user when procedure work
	// change_mood_coefficient - set this multiplicator not 1 if you want greater or less effect to mood
	// EUREKA_chance, breakthrough_chance, fail_chance, EPIC_fail_chance - in percents, by default they are 0.5, 5, 5 and 0.5 ||Shinobi|| not anymore, no fails
	var/equal_distribution = 0
	var/exp_gain = work_amount/10/2 //1 exp for every 2 seconds of work
	var/e_c = EUREKA_chance * 100
	var/b_c = breakthrough_chance * 100
	var/f_c = fail_chance * 100
	var/c_c = EPIC_fail_chance * 100
	var/s_c = rand(1,10000)
	var/need_calc = work_amount && exp_skills_list.len
	var/result
	var/this_exp
	if (s_c <= e_c) // EUREKA!
		if (!no_emotes)
			src.emote(pick("laugh","dance"))
		result = 2
	else if (s_c <= e_c+b_c) // breaktrough
		if (!no_emotes)
			src.emote("giggle")
		result = 1
	else if (s_c >= 10000-c_c) // EPIC fail
		if (!no_emotes)
			src.emote(pick("cry", "scream"))
		result = -1
	else if (s_c >= 10000-c_c-f_c) // fail
		if (!no_emotes)
			src.emote("sigh")
		result = -2
	else // all as usual
		result = 0
	if (need_calc)
		if (exp_skills_list.len < exp_skills_percent) //equal distribution
			equal_distribution = 100 / exp_skills_list.len
		for (var/I=1, I<exp_skills_list.len+1, I++)
			if (equal_distribution>0)
				this_exp = exp_gain*equal_distribution/100
			else
				this_exp = exp_gain*exp_skills_percent[I]/100
			switch (result)
				if (2) // EUREKA!
					if (exp_skills_list[I] in list ("strength", "dexterity", "stamina"))
						src.adaptStat(exp_skills_list[I],this_exp) //no boost for physical stats
						src.adjust_mood(this_exp * change_mood_coefficient / 5, "learning new skills") //mood busted as usual too
						continue
					src.adaptStat(exp_skills_list[I],this_exp*20) //20 times more than usual. EUREKA!
					src.adjust_mood(this_exp * change_mood_coefficient * 2, "learning new skills") //10 times more than usual
					if(!no_msg)
						if (exp_skills_list[I] in list ("crafting", "swords", "bows", "farming", "throwing", "magic", "philosophy"))
							to_chat(src, "<span class='good'>EUREKA!</span> <span class='notice'>You have learned much more about [exp_skills_list[I]].</span>")
						if (exp_skills_list[I] in list ("rifle", "pistol", "machinegun"))
							to_chat(src, "<span class='good'>EUREKA!</span> <span class='notice'>You have learned much more about [exp_skills_list[I]]s.</span>")
						if (exp_skills_list[I] == "medical")
							to_chat(src, "<span class='good'>EUREKA!</span> <span class='notice'>You have learned much more about medicine.</span>")
				if (1) // breaktrough
					if (exp_skills_list[I] in list ("strength", "dexterity", "stamina"))
						src.adaptStat(exp_skills_list[I],this_exp) //no boost for physical stats
						src.adjust_mood(this_exp * change_mood_coefficient / 5, "learning new skills") //mood busted as usual too
						continue
					src.adaptStat(exp_skills_list[I],this_exp*3) //3 times more than usual.
					src.adjust_mood(this_exp * change_mood_coefficient / 5 * 2, "learning new skills") //2 times more than usual
					if(!no_msg)
						if (exp_skills_list[I] in list ("crafting", "swords", "bows", "farming", "throwing", "magic", "philosophy"))
							to_chat(src, "<span class='notice'>You learned little more about [exp_skills_list[I]].</span>")
						if (exp_skills_list[I] in list ("rifle", "pistol", "machinegun"))
							to_chat(src, "<span class='notice'>You learned little more about [exp_skills_list[I]]s.</span>")
						if (exp_skills_list[I] == "medical")
							to_chat(src, "<span class='notice'>You learned little more about medicine.</span>")
				if (-1) // fail
					src.adaptStat(exp_skills_list[I],this_exp/2) //small mood decreasing, 1/2 exp gain
					src.adjust_mood(-(this_exp * change_mood_coefficient / 5), "failed work")
				if (-2) // EPIC fail
					if (exp_skills_list[I] in list ("strength", "dexterity", "stamina"))
						src.adjust_mood(-(this_exp * change_mood_coefficient / 5), "failed work") //small mood decreasing for physical stats
						continue
					src.adaptStat(exp_skills_list[I],-this_exp*3) //3 times skill anti-boost
					src.adjust_mood(-(this_exp * change_mood_coefficient / 5 * 5), "failed work") //5x mood decreasing for intellectual skills
					if(!no_msg)
						if (exp_skills_list[I] in list ("crafting", "swords", "bows", "farming", "throwing", "magic", "philosophy"))
							to_chat(src, "<span class='notice'>You've lost a bit of [exp_skills_list[I]] skill.</span>")
						if (exp_skills_list[I] in list ("rifle", "pistol", "machinegun"))
							to_chat(src, "<span class='notice'>You've lost a bit of [exp_skills_list[I]]s skill.</span>")
						if (exp_skills_list[I] == "medical")
							to_chat(src, "<span class='notice'>You've lost a bit of medicine skill.</span>")
				else // all as usual
					src.adaptStat(exp_skills_list[I],this_exp)
					src.adjust_mood(this_exp * change_mood_coefficient / 5, "learning new skills") //small happiness boost, when succeeded (1*coefficient for each 10 seconds of work)
	return result

//TO DO TODO: make this procedure global using
/// Lets H fasten or unfasten the structure with a wrench, unless cables are still attached.
/obj/structure/proc/wrench_action(var/mob/living/human/H)
	if (powersource)
		to_chat(H, SPAN_NOTICE("Remove the cables first."))
		return
	if(!not_movable)
		if (bolts_down(H)) // firm_hold.dm
			return
		playsound(src.loc, 'sound/items/Ratchet.ogg', 100, TRUE)
		H.visible_message(
			"<span class='notice'>You can see how [H.name] [anchored ? "un" : ""]fasten [src].</span>",
			"<span class='notice'>You [anchored ? "un" : ""]fasten [src].</span>",
			"<span class='notice'>Somebody fasten or unfasten something.</span>")
		anchored = !anchored
		anchor_toggled()
	else
		to_chat(H, "<span class='warning'>\The [src] is not movable.</span>")

//TO DO TODO: make this procedure global using
/// Lets H dismantle the structure with weapon W, taking work_amount time and returning components in quantities.
/obj/structure/proc/hammer_action(var/mob/living/human/H, var/obj/item/weapon/W, var/work_amount = 50, var/list/components = list(), var/list/quantities = list())
	// Dismantling procedure
	// Good: when set work_amount as time of creation, quantities as 75% of used items
	if(!not_disassemblable)
		if (!H.in_mood())
			return
		var/I = work_amount*(0.85/H.getStatCoeff("crafting") + 0.05/H.getStatCoeff("strength") + 0.05/H.getStatCoeff("dexterity") + 0.05/H.getStatCoeff("stamina"))
		if (istype(W,/obj/item/weapon/hammer/tribalhammer))
			I *= 1.5
		if (istype(W,/obj/item/weapon/hammer/modern))
			I /= 1.5
		I = clamp(I, 10, 300)
		if (H.stats["stamina"][1]<H.stats["stamina"][2])
			if (H.stats["stamina"][1]<I*STAMINA_LOSS_BASE_PER_DECISECOND_SDS_OF_WORK)
				to_chat(H, "<span class='warning'>You must restore your stamina before dismantling [src].</span>")
				return
		playsound(src.loc, 'sound/items/Screwdriver.ogg', 75, TRUE)
		H.visible_message(
			"<span class='notice'>You can see how [H.name] begin dismantling \the [src].</span>",
			"<span class='notice'>You begin dismantling \the [src].</span>",
			"<span class='notice'>Somebody dismantling something.</span>")
		if (do_after(H, I , src))
			H.stats["stamina"][1] -= I*STAMINA_LOSS_BASE_PER_DECISECOND_SDS_OF_WORK*0.15
			H.adjust_mood(-(I*MOOD_LOSS_PER_DECISECOND_OF_PHYSICAL_WORK*0.15), "hard work")
			H.adjust_mood(-(I*MOOD_LOSS_PER_DECISECOND_OF_MENTAL_WORK*0.85), "hard work")
			H.visible_message(
				"<span class='notice'>You can see how [H.name] dismantled \the [src].</span>",
				"<span class='notice'>You dismantle \the [src].</span>",
				"<span class='notice'>Somebody dismantled something.</span>")
			H.give_exp(list("crafting","strength","dexterity","stamina"), list(85,5,5,5), I)
			I = 1
			machine_drop_fitted_parts(src)
			for (var/P in components)
				new P(src.loc, quantities[I])
				I++
			for (var/obj/item/P in contents)
				P.loc = src.loc
			qdel(src)
		else
			H.visible_message(
				"<span class='notice'>You can see how [H.name] stops dismantling \the [src].</span>",
				"<span class='notice'>You stops dismantling \the [src].</span>",
				"<span class='notice'>The ratchetting sounds are gone.</span>")
	else
		to_chat(H, "<span class='warning'>\The [src] is not dissasemblable.</span>")

////////////////////////////////////////////////////////////////////////
//  Loom  //////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////
/obj/structure/loom
	needs_world_init = TRUE
	name = "loom"
	desc = "Use cotton or retted fabric on the anchored loom to weave cloth. The loom also handles wool, yarn and other prepared fibres."
	icon = 'icons/obj/structures.dmi'
	icon_state = "loom"
	anchored = TRUE
	density = TRUE
	flammable = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/tmp/obj/item/stack/current_work = null // owned
	var/tmp/obj/item/stack/current_material = null
	var/tmp/mob/living/human/current_user = null
	var/tmp/work_time_amount = 0

/// Finishes the loom's current weave and gives the product to the user.
/obj/structure/loom/proc/finish_work()
	if (current_work)
		current_user.visible_message(
			"<span class='notice'>You can see how [current_user.name] made [current_work.name] on \a [src.name].</span>",
			"<span class='notice'>You finish producing \the [current_work.name].</span>",
			"<span class='notice'>The sounds of \the [src.name] were gone.</span>")
		icon_state = "loom"
		qdel(current_material)
		var/cloth_amount = current_work.amount
		if (current_user.give_exp(list("crafting","dexterity"), list(67,33), work_time_amount) == -2)
			var/reduced_amount = clamp(ceil(cloth_amount/2+rand(1,ceil(cloth_amount/2))),ceil(cloth_amount/2),cloth_amount)
			if (reduced_amount < cloth_amount)
				to_chat(current_user, "<span class='bad'>You produced [cloth_amount - reduced_amount] less [current_work.name].</span>")
				cloth_amount = reduced_amount
		var/turf/output_site = get_turf(current_user)
		var/stack_limit = current_work.max_amount
		// Keep the original yield, but publish only stacks that fit the cloth limit.
		for (var/remaining = cloth_amount; remaining > 0; remaining -= stack_limit)
			var/obj/item/stack/product = new current_work.type(output_site, min(remaining, stack_limit), FALSE)
			product.update_icon()
			if (remaining == cloth_amount)
				current_user.put_in_active_hand(product)
		qdel(current_work)
		current_user.adjust_mood(-(work_time_amount*MOOD_LOSS_PER_DECISECOND_OF_MENTAL_WORK*0.67), "hard work")
		current_user.adjust_mood(-(work_time_amount*MOOD_LOSS_PER_DECISECOND_OF_PHYSICAL_WORK*0.33), "hard work")
		current_user.stats["stamina"][1] -= work_time_amount*STAMINA_LOSS_BASE_PER_DECISECOND_SDS_OF_WORK*0.33
	current_work = null
	current_material = null
	current_user = null
	work_time_amount = 0

/// Starts H weaving material W on the loom to make product P.
/obj/structure/loom/proc/produce(var/obj/item/stack/W, var/mob/living/human/H, var/obj/item/stack/P)
	if (!H.in_mood())
		return
	if(!anchored)
		to_chat(H, "<span class='warning'>\The [src] needs to be fixed in place before anything can be woven.</span>")
		return
	if (current_work)
		to_chat(H, "<span class='warning'>\The [src.name] is busy, wait for the weaver to finish work.</span>")
		return
	current_work = new P(null, W.amount * loom_yield(W), FALSE) //in fact for information purpose only we really need new object (spinning.dm: yarn weaves two)
	current_material = W
	current_user = H
	H.visible_message(
		"<span class='notice'>You can see how [H.name] began to weave [W.name] on \a [src.name].</span>",
		"<span class='notice'>You start to produce \the [current_work.name].</span>",
		"<span class='notice'>You hear someone begin to weave on \the [src.name].</span>")
	icon_state = "loom1"
	work_time_amount = round(1000/(W.amount*3+47)) //The efficiency increases with the amount of material. For 1 material we get 20 deciseconds, for 50 material - 254 deciseconds.
	work_time_amount = work_time_amount*(0.67/H.getStatCoeff("crafting") + 0.33/H.getStatCoeff("dexterity"))
	work_time_amount = machine_work_time(src, work_time_amount)
	var/obj/item/stack/job = current_work
	var/completed = do_after(H, work_time_amount, src.loc)
	if (!current_work || current_work != job)
		return
	if (completed)
		finish_work()
	else
		icon_state = "loom"
		switch (rand(1,100)) //here are another algorithm because we don't know how much work was really done
			if (1 to 20) //20% with no penalty... almost
				H.visible_message(
					"<span class='notice'>You see how [H.name] pulls [W.name] out of [src.name], stopping work.</span>",
					"<span class='notice'>You safely pull \the [W.name] from \the [src.name], stopping work.</span>",
					"<span class='notice'>The sounds of \the [src.name] gone.</span>")
				if (prob(25)) //5% to lose or gain some skill
					if (prob(80)) //4% to lose
						H.emote("sigh")
						to_chat(H, "<span class='notice'>You've lost a bit of crafting skill.</span>")
						H.adaptStat("crafting", -1)
					else //1% to gain
						H.emote("giggle")
						to_chat(H, "<span class='notice'>You learned a little more about the craft.</span>")
						H.adaptStat("crafting", 1)
			if (21 to 50) //30% little mood decreasing
				H.visible_message(
					"<span class='notice'>You see how [H.name] sighs and pulls [W.name] out of [src.name], stopping work.</span>",
					"<span class='notice'>You pull \the [W.name] from \the [src.name], stopping work. You are a little upset.</span>",
					"<span class='notice'>You hear an irritated murmur. The sounds of \the [src.name] gone.</span>")
				H.adjust_mood(-(2), "interrupted work")
			if (51 to 75) //25% nervously
				H.visible_message(
					"<span class='notice'>You see how [H.name] nervously plucks [W.name] from \the [src.name], stopping work.</span>",
					"<span class='notice'>You nervously pluck \the [W.name] from \the [src.name], stopping work. You are a some upset.</span>",
					"<span class='notice'>The sounds of \the [src.name] gone.</span>")
				H.emote("sigh")
				H.adjust_mood(-(4), "interrupted work")
			if (76 to 90) //15% losing some material
				H.visible_message(
					"<span class='notice'>You see how [H.name] plucks [W.name] from \the [src.name], stopping work and losing some [W.name].</span>",
					"<span class='notice'>You pull \the [W.name] from \the [src.name], stopping work. You are upset.</span>",
					"<span class='notice'>The sounds of \the [src.name] gone.</span>")
				W.amount = round(W.amount/2 + W.amount/10*rand(1,10))
				to_chat(H, "<span class='bad'>You lose [current_work.amount - W.amount] [W.name]].</span>")
				H.emote("cry")
				H.adjust_mood(-(8), "interrupted work")
				if (prob(33)) //5% to lose or gain some skill
					if (prob(80)) //4% to gain
						to_chat(H, "<span class='notice'>You learned a little more about the craft.</span>")
						H.adaptStat("crafting", rand(1, clamp(current_work.amount-W.amount,1,5)))
					else //1% to lose
						to_chat(H, "<span class='notice'>You've lost a bit of crafting skill.</span>")
						H.adaptStat("crafting", -1)
			else //10% to lose all material
				H.visible_message(
					"<span class='notice'>You see how [H.name] plucks [W.name] from \the [src.name], stopping work and losing some [W.name].</span>",
					"<span class='notice'>You pull \the [W.name] from \the [src.name], stopping work. You are very upset.</span>",
					"<span class='notice'>The sounds of \the [src.name] gone.</span>")
				if (prob(50)) //5% to breakthrough
					if (prob(10)) //0.5% EUREKA!
						to_chat(H, "<span class='notice'>But...</span> <span class='good'>EUREKA!</span> <span class='notice'>You have learned several times more about the craft.</span>")
						H.adaptStat("crafting", current_work.amount*2) //20 times more than usual. EUREKA!
					else // 4.5% breakthrough
						to_chat(H, "<span class='notice'>But... You learned a little more about the craft.</span>")
						H.adaptStat("crafting", rand(1, clamp(current_work.amount-W.amount,1,20))) //In fact three times more.
				W.amount = 0
				qdel(W)
				H.emote("scream")
				H.adjust_mood(-(16), "interrupted work")
		qdel(current_work)
		current_work = null
		current_material = null
		current_user = null

/obj/structure/loom/attackby(var/obj/item/stack/W as obj, var/mob/living/human/H as mob)
	if (istype(W, /obj/item/stack/material/cotton) || istype(W, /obj/item/stack/material/rettedfabric))
		produce(W, H, /obj/item/stack/material/cloth)
		return
	if (istype(W, /obj/item/stack/yarn)) // spinning.dm
		var/obj/item/stack/yarn/Y = W
		produce(W, H, Y.cloth_type)
		return
	if (istype(W, /obj/item/stack/material/preparedkevlar))
		produce(W, H, /obj/item/stack/material/kevlar)
		return
	if (istype(W, /obj/item/stack/material/wool))
		produce(W, H, /obj/item/stack/material/woolcloth)
		return
	if (istype(W, /obj/item/stack/silk_thread)) // silk.dm
		produce(W, H, /obj/item/stack/material/silk)
		return
	if (istype(W, /obj/item/stack/nylon_thread)) // nylon.dm
		produce(W, H, /obj/item/stack/material/nylon)
		return
	if (istype(W, /obj/item/stack/material/glass) && W.type == /obj/item/stack/material/glass) // fiberglass.dm
		produce(W, H, /obj/item/stack/material/glass_cloth)
		return
	if (is_tool(W, TOOL_WRENCH))
		wrench_action(H)
		return
	if (is_tool(W, TOOL_HAMMER))
		hammer_action(H, W, 150, list("/obj/item/stack/material/woodplank"), list(6))
		return
	..(W, H)

/obj/structure/loom/initialize()
	. = ..()
	finish_work()

/obj/structure/loom/after_load()
	. = ..()
	finish_work()

/obj/structure/loom/before_save()
	. = ..()
	finish_work()

////////////////////////////////////////////////////////////////////////
//  Mills  /////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////
/obj/structure/mill
	needs_world_init = TRUE
	name = "mill"
	desc = "A small mill, used to grind cereals into flour."
	icon = 'icons/obj/structures.dmi'
	icon_state = "flour_mill"
	anchored = TRUE
	density = FALSE
	flammable = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/tmp/obj/item/weapon/reagent_containers/current_work = null // owned
	var/tmp/complete_percent = 0 //for manual mills
	var/tmp/list/workers_list = list() //mostly for team work possibility in manual mills
	var/tmp/list/workers_work = list() // worker -> deciseconds of work on the current batch
	var/tmp/batch_id = 0 // advanced when a batch ends, so workers still waiting stop
	var/tmp/work_epoch = 0 // movement or unfastening interrupts the current interval only
	var/tmp/obj/item/weapon/reagent_containers/current_material = null

/obj/structure/mill/Move()
	var/atom/previous = loc
	. = ..()
	if (loc != previous)
		work_epoch++

/obj/structure/mill/forceMove(atom/destination, special_event, list/throw_hop_token = null)
	var/atom/previous = loc
	. = ..()
	if (loc != previous)
		work_epoch++

/obj/structure/mill/wrench_action(mob/living/human/H)
	var/was_anchored = anchored
	. = ..()
	if (was_anchored && !anchored)
		work_epoch++

/// Returns TRUE when the hand mill still holds its input material.
/obj/structure/mill/proc/has_hand_mill_input()
	return !QDELETED(current_material) && current_material.loc == src

/// Cancels a hand mill batch, rewarding workers for completed intervals and clearing the work.
/obj/structure/mill/proc/cancel_hand_mill_batch()
	// Only completed intervals earn XP. A hammer has already released contents.
	for (var/mob/living/human/worker in workers_list)
		if (!QDELETED(worker) && workers_work[worker])
			worker.give_exp(list("strength", "stamina", "dexterity"), list(40, 40, 20), workers_work[worker], TRUE, TRUE, 1, 0, 0, 0, 0)
	qdel(current_work)
	current_work = null
	current_material = null
	complete_percent = 0
	batch_id++
	workers_list.Cut()
	workers_work.Cut()
	icon_state = "flour_mill"

/obj/structure/mill/Destroy()
	if (!istype(src, /obj/structure/mill/large))
		cancel_hand_mill_batch()
	else
		if (current_material?.loc == src)
			current_material.forceMove(get_turf(src)) // the unground grain is left behind
		current_material = null
		QDEL_NULL(current_work)
	return ..()

/obj/structure/mill/examine(mob/user, distance)
	..(user, distance)
	if (in_range(user, src) || isghost(user))
		if (current_material)
			var/msg = "<span class='notice'>There is [current_material.name] here and it's ground into [current_work.name]"
			if (istype(src, /obj/structure/mill/large))
				msg += ".</span>"
			else
				switch (complete_percent)
					if (0 to 24)	msg += " less than a quarter"
					if (25 to 33)	msg += " less than a third"
					if (34 to 45)	msg += " less than a half"
					if (46 to 54)	msg += " about a half"
					if (55 to 65)   msg += " more than a half"
					if (66 to 74)	msg += " more than a two thirds"
					if (75 to 85)	msg += " more than a three quarters"
					else			msg += " and need a bit of work to complete"
				msg += ".</span>"
			to_chat(user, msg)
		else
			to_chat(user, "<span class='notice'>It's empty.</span>")
	else
		if (current_material)
			to_chat(user, "<span class='notice'>Some grain are in.</span>")

/// Finishes the mill's current grinding and produces its output.
/obj/structure/mill/proc/finish_work()
	if (current_work)
		if (!istype(src, /obj/structure/mill/large) && !has_hand_mill_input())
			cancel_hand_mill_batch()
			return
		if (istype(src, /obj/structure/mill/large))
			icon_state = "mill_large"
			visible_message("<span class='notice'>You can see how [src.name] finish grind [current_material.name] to [current_work.name]</span>",
				"<span class='notice'>The grinding sounds are gone.</span>")
		else
			icon_state = "flour_mill"
			visible_message("<span class='notice'>You can see how [english_list(workers_list, src.name)] finish grind [current_material.name] in [src.name] to [current_work.name]</span>",
				"<span class='notice'>The grinding sounds are gone.</span>")
			for(var/mob/living/human/H in workers_list)
				H.give_exp(list("strength", "stamina", "dexterity"), list(40, 40, 20), workers_work[H], TRUE, TRUE, 1, 0, 0, 0, 0)
		qdel(current_material)
		new current_work.type(src.loc) //deleting and creating for sterilization effect (we need really new object)
		qdel(current_work)
	current_work = null
	current_material = null
	complete_percent = 0
	batch_id++
	workers_list.Cut()
	workers_work.Cut()

/// Starts H grinding material W in the mill to make product P.
/obj/structure/mill/proc/produce(var/obj/item/weapon/reagent_containers/W, var/mob/living/human/H, var/obj/item/weapon/reagent_containers/P)
	if (!istype(H) || !crafting_recipe_allowed(H, "[type]")) return
	if(!anchored)
		to_chat(H, "<span class='warning'>\The [src] needs to be locked in place before anything can be ground.</span>")
		return
	if (!istype(src, /obj/structure/mill/large))
		if (!isturf(loc) || !in_range(H, src))
			return
		if (current_work && !has_hand_mill_input())
			cancel_hand_mill_batch()
			return
		if (H.stats["stamina"][1] < H.stats["stamina"][2]*0.1)
			to_chat(H, "<span class='warning'>You must restore your stamina before mill on [src].</span>")
			return
		if (!H.in_mood())
			return
	if (current_work)
		if (istype(src, /obj/structure/mill/large))
			to_chat(H, "<span class='warning'>\The [src.name] is busy, wait for [src.name] finish work.</span>")
			return
		if (H in workers_list)
			to_chat(H, "<span class='warning'>You are already grinding at \the [src.name].</span>")
			return
		if (workers_list.len == 0)
			H.visible_message(
				"<span class='notice'>You can see how [H.name] continue grind [current_work.name] in \the [src.name].</span>",
				"<span class='notice'>You continue produce \a [current_work.name].</span>",
				"<span class='notice'>You hear how someone starts to grind something in [src].</span>")
		else
			H.visible_message(
				"<span class='notice'>You can see how [H.name] started to help grind [current_work.name] in \the [src.name].</span>",
				"<span class='notice'>You started helping produce \a [current_work.name].</span>",
				"<span class='notice'>The grinding sounds became more frequent.</span>")
	else
		if (!H.transfer_held_item_to(W, src) || QDELETED(W) || W.loc != src)
			return
		current_material = W
		current_work = new P(null)
		H.visible_message(
			"<span class='notice'>You can see how [H.name] began to grind [current_work.name] [istype(src, /obj/structure/mill/large) ? "on" : "in"] \the [src.name].</span>",
			"<span class='notice'>You [istype(src, /obj/structure/mill/large) ? "put [current_work.name] to [src] for" : "start to"] produce \a [current_work.name].</span>",
			"<span class='notice'>You hear how someone starts to grind something in [src].</span>")
	if (istype(src, /obj/structure/mill/large))
		icon_state = "mill_large1"
		// The scheduled finish belongs only to this paid batch.
		schedule_large_mill_finish(batch_id)
	else
		var/total_work = 0
		// Credit is keyed by worker, so another worker leaving cannot shift it.
		workers_list += H
		workers_work[H] = 0
		var/my_batch = batch_id
		var/some_work_done = FALSE
		var/is_tired = FALSE
		var/is_mentally_tired = FALSE
		icon_state = "flour_mill1"
		while (complete_percent<100)
			if (H.stats["stamina"][1] < H.stats["stamina"][2]*0.1)
				some_work_done = TRUE
				is_tired = TRUE
				break
			if (!H.in_mood())
				some_work_done = TRUE
				is_mentally_tired = TRUE
				break
			var/interval_epoch = work_epoch
			var/finished_work = do_after(H, 10, src, TRUE, FALSE)
			if (QDELETED(src))
				return // Destroy already settled completed work.
			if (batch_id != my_batch)
				return // This batch ended during the wait and already settled completed work.
			if (!has_hand_mill_input())
				cancel_hand_mill_batch()
				return
			if (finished_work && interval_epoch == work_epoch && anchored && isturf(loc) && in_range(H, src) && crafting_recipe_allowed(H, "[type]"))
				complete_percent += (6*H.getStatCoeff("strength") + 6*H.getStatCoeff("stamina") + 3*H.getStatCoeff("dexterity")) * machine_performance(src)
				total_work += 10
				workers_work[H] = total_work
				H.stats["stamina"] -= STAMINA_LOSS_BASE_PER_DECISECOND_SDS_OF_WORK*10
				H.adjust_mood(-(MOOD_LOSS_PER_DECISECOND_OF_PHYSICAL_WORK*10), "hard work")
			else
				some_work_done = TRUE
				break
		if (some_work_done)
			if (total_work && !QDELETED(H))
				H.give_exp(list("strength", "stamina", "dexterity"), list(40, 40, 20), total_work, TRUE, TRUE, 1, 0, 0, 0, 0)
			workers_list -= H
			workers_work -= H
			if (QDELETED(H))
				if (!workers_list.len)
					icon_state = "flour_mill"
				return
			var/reason = "stopped"
			if (is_mentally_tired) reason = "not in mood to"
			if (is_tired) reason = "tired to"
			if (workers_list.len == 0)
				icon_state = "flour_mill"
				H.visible_message(
					"<span class='notice'>You can see that [H.name] stops grinding [current_work.name] in [src.name].</span>",
					"<span class='notice'>You [reason] grind \a [current_work.name].</span>",
					"<span class='notice'>The grinding sounds are gone.</span>")
			else
				H.visible_message(
					"<span class='notice'>You can see that [H.name] stops helping to grind [current_work.name] in [src.name].</span>",
					"<span class='notice'>You [reason] helping grind \a [current_work.name].</span>",
					"<span class='notice'>The grinding sounds have become more rare.</span>")
		if (complete_percent>=100)
			finish_work()

/obj/structure/mill/attack_hand(mob/user)
	if (current_work) //continue or help to work
		produce(current_material, user, current_work)
		return
	..()

/obj/structure/mill/attackby(var/obj/item/W as obj, var/mob/living/human/H as mob)
	if (istype(W, /obj/item/weapon/reagent_containers/food/snacks/grown/wheat))
		produce(W, H, /obj/item/weapon/reagent_containers/food/condiment/flour)
		return
	if (istype(W, /obj/item/weapon/reagent_containers/food/snacks/grown/oat))
		produce(W, H, /obj/item/weapon/reagent_containers/food/condiment/flour/oatflour)
		return
	if (istype(W, /obj/item/weapon/reagent_containers/food/snacks/grown/barley))
		produce(W, H, /obj/item/weapon/reagent_containers/food/condiment/flour/barleyflour)
		return
	if (istype(W, /obj/item/weapon/reagent_containers/food/snacks/grown/rice))
		produce(W, H, /obj/item/weapon/reagent_containers/food/snacks/rice)
		return
	if (is_tool(W, TOOL_WRENCH))
		wrench_action(H)
		return
	if (is_tool(W, TOOL_HAMMER))
		hammer_action(H, W, 90, list("/obj/item/stack/material/woodplank"), list(3))
		return
	..(W, H)

/obj/structure/mill/large
	name = "mill"
	desc = "A millstone that is used to grind grain into flour."
	icon = 'icons/obj/structures.dmi'
	icon_state = "mill_large"
	flammable = TRUE
	not_movable = TRUE
	not_disassemblable = TRUE

/obj/structure/mill/initialize()
	. = ..()
	finish_work()

/obj/structure/mill/after_load()
	. = ..()
	finish_work()

/obj/structure/mill/before_save()
	. = ..()
	finish_work()

////////////////////////////////////////////////////////////////////////
// Dehydrator //////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////
// Accepts items with the dry_type path set, converting them to that path after the drying process is complete.
// Dehydrator have 3x4 size, or 3 columns on 4 rows.
// By default dry_size=2 - this means that the item will take up two slots from left to right in the first empty space on the dehydrator.
// With dry_size values of 1, 2 and 3, an item will take up the corresponding number of slots. For dry_size=4 only turned position will be used, better use dry_size=13 (see below).
// Values of +4 will occupy two rows, for example 6 will occupy 2 slots of 2 rows (2x2); 5: 1x2; 6: 2x2; 7: 3x2; 8 will fit only rotated 2x4, better use dry_size=14 (see below).
// Values +8 will occupy three rows, and +12 all four rows. 9: 1x3; 10: 2x3; 11: 3x3; 12 - will fit only rotated, better use dry_size=15 (see below).
// Values +12 will occipy all four rows 13: 1x4; 14: 2x4; 15: 3x4 (full dehydrator); dry_size>15 will never fit to dehydrator.
// Algorithm will try to rotate item if not empty space are found. For example 1x3 item (dry_size=9) not found a place, but dehydrator have free row, and item will placed 3x1 (as dry_size=3).
// ====================================================================
// Items must have an icon in 'icons/obj/food/dryer.dmi' named the same as icon_state of drying product
// Items must have an icon in 'icons/obj/food/dryer.dmi' named as icon_state of drying product with additional "R" at end. For example "rawcutletR"
// Product (dried and ready) items must have an icons with normal and rotated states in 'icons/obj/food/dryer.dmi'
// Items with size of 4 rows (dry_size=13..15) or equal side sizes (1x1, 2x2, 3x3) may not have an icon with additional "R".
// For optimization try don't use dry_size 4, 8 and 12. Use instead 13, 14 and 15. Also, this will save you from having to draw two icons: straight and rotated; it will be enough to draw only one straight icon.
// If dehydrator will be dismantled or destroyed all items are dryed will be drop at place, where dehydrator was.
// Ready dried products may have another dry_type (for example, a half-dried item as the dry_type of a fresh item may have a fully dried item as the dry_type)
// ====================================================================
// TO DO: Add dry_transform() procedure, which will replace the old mechanics of items with the mechanics of changing reagents in dried items.
/obj/structure/dehydrator
	needs_world_init = TRUE
	name = "dehydrator"
	desc = "A wood structure used to dry meat, fish, tobacco, and so on."
	icon = 'icons/obj/food/dryer.dmi'
	icon_state = "empty"
	anchored = TRUE
	density = TRUE
	flammable = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/tmp/obj/item/slots[4][3] //[row][slot in row] - food/snacks item list which dries
	var/tmp/obj/item/weapon/storage/internal/storage // carried: storage for dryed raw items (for algorithm purpose)
	var/tmp/current_process_id = "" //for control of only one process at time to one dehydrator

/obj/structure/dehydrator/persistence_runtime_var(key)
	return (key in list("slots", "storage", "current_process_id")) || ..()

/// Makes sure the dehydrator has its internal storage, rebuilding or reusing it after a load.
/obj/structure/dehydrator/proc/ensure_runtime_storage()
	// Load_Entry replaces constructor contents. Reuse a legacy restored wrapper,
	// or rebuild an absent one, without retaining the detached constructor child.
	if (!storage || storage.loc != src)
		storage = null
		for (var/obj/item/weapon/storage/internal/candidate in contents)
			if (candidate.loc == src)
				storage = candidate
				break
		if (!storage)
			storage = new/obj/item/weapon/storage/internal(src)
	storage.master_item = src
	storage.merges_stacks = FALSE // each slot owns its own bundle and progress
	storage.storage_slots = 12
	storage.max_storage_space = 120000
	// before_save drops the paid inputs to their turf; this empty wrapper is runtime state.
	storage.should_save = FALSE
	return storage

/obj/structure/dehydrator/update_icon()
	var/icon/I = new('icons/obj/food/dryer.dmi')
	for (var/L in overlays)
		overlays -= L
	icon_state = "empty"
	for (var/R=1,R<5,R++)
		for (var/P=1,P<4,P++)
			if (isobj(slots[R][P]))
				var/obj/item/I_slot = slots[R][P]
				if (QDELETED(I_slot) || !storage || I_slot.loc != storage)
					continue // only draw what the rack actually holds
				var/state = dehydrator_overlay_state(I_slot)
				if (state)
					overlays += image(I, src, state, OBJ_LAYER+0.1, NORTH, 4+5*P, 1-6*R)

// The rack sprite for a hung item, or null when dryer.dmi has none. A missing
// state would draw the DMI's default frame, which is the whole rack again.
/proc/dehydrator_overlay_state(obj/item/I)
	var/static/list/rack_states
	if (!rack_states)
		rack_states = icon_states('icons/obj/food/dryer.dmi')
	var/suffix = findtext(I.name, "_ROTATED_") ? "R" : ""
	for (var/base in list(I.icon_state, initial(I.icon_state)))
		if ("[base][suffix]" in rack_states)
			return "[base][suffix]"
		if (suffix && (base in rack_states))
			return base
	return null

/// Returns the rack width and height for an item of dry size from_int, swapped when is_rotated.
/obj/structure/dehydrator/proc/split_size(from_int, is_rotated = FALSE)
	var/rows = from_int % 4
	if (rows==0)
		rows = 4
	var/columns = round((from_int - rows) / 4) + 1
	if (is_rotated)
		return list(columns, rows)
	return list(rows, columns)

/// Places item W in the dehydrator storage at pos with size sizeHV. Returns TRUE on success.
/obj/structure/dehydrator/proc/put_in_place(var/obj/item/W, var/list/pos = list(1, 1), var/list/sizeHV = list(1, 1), is_rotated = FALSE, init = FALSE)
	// Take custody before publishing a slot, so a slot never names an item the rack lacks.
	if (!storage.handle_item_insertion(W, TRUE) || QDELETED(W) || W.loc != storage)
		return FALSE
	if (!init)
		if (istype(W, /obj/item/weapon/reagent_containers/food))
			var/obj/item/weapon/reagent_containers/food/D = W
			D.name = "[D.name]ON_DEHYDRATOR[is_rotated ? "_ROTATED_" : "_STRAIGHT_"]DECAY_[num2text(D.decay, 8, 10)]POS_[num2text(pos[1]+(pos[2]-1)*4, 1, 16)]TIMER_00000000"
			D.food_age() // charge its age so far before the rack pauses it
			D.decay = 0 //stop decaying when on dehydrator
			D.food_decay()
		else
			W.name = "[W.name]ON_DEHYDRATOR[is_rotated ? "_ROTATED_" : "_STRAIGHT_"]DECAY_[num2text(0, 8, 10)]POS_[num2text(pos[1]+(pos[2]-1)*4, 1, 16)]TIMER_00000000"
	W.mouse_opacity = initial(W.mouse_opacity) // a save drop hid the encoded name from hover
	slots[pos[1]][pos[2]] = W
	for (var/P=0, P<sizeHV[1], P++)
		for (var/R=0, R<sizeHV[2], R++)
			if (P==0)
				if (R==0)
					continue
			slots[pos[1]+R][pos[2]+P] = "busy"+num2text(pos[1],1)+num2text(pos[2],1)
	update_icon()
	return TRUE

/// Clears the slot at slot_row and slot_pos along with its busy markers.
/obj/structure/dehydrator/proc/clean_by(slot_row, slot_pos)
	for (var/R=1, R<5, R++)
		for (var/P=1, P<4, P++)
			if (slots[R][P] == "busy"+num2text(slot_row,1)+num2text(slot_pos,1))
				slots[R][P] = null
	slots[slot_row][slot_pos] = null

/// Clears every rack slot occupied by the item at slot_row and slot_pos.
/obj/structure/dehydrator/proc/clean_from(slot_row, slot_pos)
	var/obj/item/I = slots[slot_row][slot_pos]
	var/list/sizeHV = split_size(I.dry_size, !!findtext(I.name, "_ROTATED_"))
	for (var/W=0, W<sizeHV[1], W++)
		for (var/H=0, H<sizeHV[2], H++)
			slots[slot_row+H][slot_pos+W] = null

/// Finds free room on the rack for item D, trying both orientations, and hangs it. Returns TRUE when hung.
/obj/structure/dehydrator/proc/hang_on(var/obj/item/D, var/list/sizeHV = list())
	var/is_rotated = TRUE
	var/place_found = FALSE
	if (sizeHV.len == 0)
		sizeHV = split_size(D.dry_size)
		is_rotated = FALSE //first call, not rotated
	for (var/R=1, R<5, R++)
		if (place_found)
			break
		for (var/P=1, P<4, P++)
			if (slots[R][P]==null)
				place_found = TRUE
				for (var/W=0, W<sizeHV[1], W++)
					if (P+W>3)
						place_found = FALSE
						break
					if (!place_found)
						break
					for (var/H=0, H<sizeHV[2], H++)
						if (W==0)
							if (H==0)
								continue
						if (R+H>4)
							place_found = FALSE
							break
						if (slots[R+H][P+W])
							place_found = FALSE
							break
				if (place_found)
					if (!istype(D, /obj/item/stack) || D.amount == 1)
						return put_in_place(D, list(R, P), sizeHV, is_rotated)
					var/obj/item/stack/S0 = D
					var/obj/item/stack/S1 =	S0.split(1)
					if (!S1)
						return FALSE
					S0.update_icon()
					if (put_in_place(S1, list(R, P), sizeHV, is_rotated))
						return TRUE
					// Refused: the split leaf goes back onto the bundle it came from.
					if (!QDELETED(S1))
						S1.transfer_to(S0)
						S0.update_icon()
					return FALSE
	if (place_found)
		return TRUE
	else
		if (is_rotated)
			return FALSE
		else
			sizeHV.Swap(1, 2)
			return hang_on(D, sizeHV) //trying to hang this item rotated

/// Returns a text describing how dry the item I is.
/obj/structure/dehydrator/proc/dry_as_text(var/obj/item/I)
	switch(get_dry_timer(I)/TIME_TO_DRY)
		if (0 to 0.15) return "drying"
		if (0.15 to 0.4) return "quarter dried"
		if (0.4 to 0.6) return "half dried"
		if (0.6 to 0.85) return "three quarters dried"
		if (1 to INFINITY)
			if (!findtext(normal_item_name(I),"dried")) // Look at normal_item_name()
				if (!findtext(normal_item_name(I),"dry")) //two if for optimization purpose (This breaks because the name "dried" is in the final product, and so it bugs out and adds an extra space before the dry_as_text descriptor.)
					return "dried"
			else
				return ""
		else
			return "almost dried"

/obj/structure/dehydrator/examine(mob/user, distance)
	..(user, distance)
	var/list/dryed_now = list()
	var/additional_info = in_range(user, src) || isghost(user)
	if (storage.contents.len>0)
		for(var/obj/item/I in storage.contents)
			dryed_now += "[additional_info ? "[dry_as_text(I)]" : ""] [normal_item_name(I)]"
		to_chat(user, SPAN_NOTICE("There hangs \a [english_list(dryed_now, and_text = " and a ")].")) // \a because we need "there hangs an almost dried..."

/// Returns the item's real name without the dehydrator marker.
/obj/structure/dehydrator/proc/normal_item_name(var/obj/item/I)
	return copytext(I.name, 1, findtext(I.name, "ON_DEHYDRATOR"))

/// Returns the drying timer value stored in the item's name.
/obj/structure/dehydrator/proc/get_dry_timer(var/obj/item/I)
	return text2num(copytext(I.name, findtext(I.name,"TIMER_")+6, findtext(I.name,"TIMER_")+14))

/// Stores new_timer as the drying timer in the item's name.
/obj/structure/dehydrator/proc/set_dry_timer(var/obj/item/I, new_timer)
	I.name = splicetext(I.name, findtext(I.name,"TIMER_")+6, findtext(I.name,"TIMER_")+14, num2text(new_timer, 8, 10))

/obj/structure/dehydrator/attackby(var/obj/item/W, var/mob/living/human/H as mob, icon_x, icon_y)
	if (is_tool(W, TOOL_WRENCH))
		if (H)
			wrench_action(H)
			return TRUE
	if (is_tool(W, TOOL_HAMMER))
		if (H)
			hammer_action(H, W, 110, list("/obj/item/stack/material/wood"), list(4))
			return TRUE
	if (!W.dried_type)
		if (H)
			to_chat(H, SPAN_WARNING("\The [W.name] cannot be dried."))
		return TRUE//This can't be dryed
	if (!W.dry_size)
		return TRUE//ERROR
	if (istype(W, /obj/item/weapon/reagent_containers/food))
		var/obj/item/weapon/reagent_containers/food/D = W
		if (D.rotten)
			if (H)
				to_chat(H, SPAN_WARNING("\The [W.name] is rotten!"))
			return TRUE
	if (W.dry_size>15)
		if (H)
			to_chat(H, SPAN_WARNING("\The [W.name] does not fit here!"))
		return TRUE
	if (!hang_on(W))
		if (H)
			to_chat(H, "<span class='warning'>There is not enough room for \the [W.name]!</span>")
		return TRUE
	if (H)
		H.visible_message(
			"<span class='notice'>You can see how [H.name] hangs \a [normal_item_name(W)] to dry.</span>",
			"<span class='notice'>You hang \a [normal_item_name(W)] to dry.")
		return TRUE
	..(W, H, icon_x, icon_y)

/obj/structure/dehydrator/attack_hand(mob/H, icon_x, icon_y)
	var/obj/item/S = take_product_by_x_y(icon_x, icon_y, H)
	if (S)
		if (!H.put_in_any_hand_if_possible(S, FALSE, TRUE, TRUE, TRUE))
			H.drop_from_inventory(S, get_turf(H))
		H.visible_message(
			"<span class='notice'>You can see how [H.name] removes \a [S.name] from \the [src].</span>",
			"<span class='notice'>You remove \a [S.name] from \the [src].")
	else
		update_icon() // nothing hangs here; drop any overlay left from an item that already left
	return TRUE

// Refill can restore encoded inputs without going through attackby admission.
// Leave unsafe inputs owned by the rack; never manufacture a fresh replacement.
// Drying time each 15-second pass; a loft dries faster (storey_stores.dm).
/// Returns the number of ticks added to drying each step.
/obj/structure/dehydrator/proc/dry_step()
	return 150

/// Returns TRUE when the input is safe to dry, so not rotten food.
/obj/structure/dehydrator/proc/drying_input_is_safe(obj/item/input)
	if (!istype(input, /obj/item/weapon/reagent_containers/food))
		return TRUE
	var/obj/item/weapon/reagent_containers/food/F = input
	if (F.rotten || !isnum(F.food_age()))
		return FALSE
	var/marker = findtext(F.name, "DECAY_")
	if (!marker)
		return FALSE
	var/offset = marker + 6
	var/original_decay = text2num(copytext(F.name, offset, offset + 8))
	if (!isnum(original_decay) || original_decay < 0)
		return FALSE
	// A zero encoded limit means the original food did not decay.
	if (original_decay > 0 && (F.decaytimer >= original_decay || (F.rots && F.decaytimer >= original_decay / 2)))
		return FALSE
	return TRUE

/// Runs the dehydrator's repeating drying pass over its hung items.
/obj/structure/dehydrator/proc/dry_process(var/this_process = null)
	var/list/pos
	var/obj/item/P
	var/obj/item/I
	var/dry_timer
	var/list/sizeHV
	var/is_rotated
	if (!isturf(src.loc)) //if dehydrator location is gone, or dehydrator is gone, process must die
		return
	if (this_process==null) //initial call
		this_process = current_process_id
	if (this_process<>current_process_id) //only one process for one dehydrator and this process must die
		return
	spawn(150) //one tick at 15 seconds will be enough
		// Ownership can change during the wait; obsolete callbacks must not mutate current inputs.
		if (this_process != current_process_id || !isturf(loc) || !storage || storage.loc != src || storage.master_item != src)
			return
		if (storage.contents.len>0)
			for (I in storage.contents.Copy())
				if (QDELETED(I) || I.loc != storage)
					continue
				if (I.dried_type)
					if (!drying_input_is_safe(I))
						continue
					dry_timer = get_dry_timer(I)
					dry_timer += dry_step()
					set_dry_timer(I, dry_timer)
					if (dry_timer >= TIME_TO_DRY)
						pos = split_size(text2num(copytext(I.name, findtext(I.name,"POS_")+4, findtext(I.name,"POS_")+5), 16))
						P = new I.dried_type(null)
						if (istype(I, /obj/item/weapon/reagent_containers/food) && istype(P, /obj/item/weapon/reagent_containers/food))
							var/obj/item/weapon/reagent_containers/food/input_food = I
							var/obj/item/weapon/reagent_containers/food/output_food = P
							// Preserve hunger value while allowing recipes to convert protein into nutriment.
							if (istype(input_food, /obj/item/weapon/reagent_containers/food/snacks) && istype(output_food, /obj/item/weapon/reagent_containers/food/snacks))
								var/obj/item/weapon/reagent_containers/food/snacks/input_snack = input_food
								var/obj/item/weapon/reagent_containers/food/snacks/output_snack = output_food
								var/input_nutrition = input_snack.nutriments_value()
								var/output_nutrition = output_snack.nutriments_value()
								if (output_nutrition > input_nutrition)
									var/retained_fraction = max(0, input_nutrition) / output_nutrition
									for (var/datum/reagent/nutrient in output_food.reagents.reagent_list.Copy())
										if (istype(nutrient, /datum/reagent/nutriment) || istype(nutrient, /datum/reagent/drink))
											output_food.reagents.remove_reagent(nutrient.id, nutrient.volume * (1 - retained_fraction))
							var/decay_offset = findtext(I.name, "DECAY_") + 6
							var/original_decay = text2num(copytext(I.name, decay_offset, decay_offset + 8))
							if (istype(input_food, /obj/item/weapon/reagent_containers/food/snacks/rawcutlet) && istype(output_food, /obj/item/weapon/reagent_containers/food/snacks/driedmeat))
								var/obj/item/weapon/reagent_containers/food/snacks/input_meat = input_food
								var/obj/item/weapon/reagent_containers/food/snacks/output_meat = output_food
								if (input_meat.salted_meat)
									output_meat.mark_salted_meat()
							if (original_decay > 0 && output_food.decay > 0)
								output_food.decaytimer = max(output_food.food_age(), input_food.food_age() * output_food.decay / original_decay)
								output_food.food_decay()
						var/obj/item/I_s = slots[pos[1]][pos[2]]
						is_rotated = !!findtext(I_s.name, "_ROTATED_")
						sizeHV = split_size(I_s.dry_size, is_rotated)
						// Free the input slot in internal storage before inserting the product.
						if (!storage.remove_from_storage(I, get_turf(src)))
							qdel(P)
							continue
						if (!put_in_place(P, pos, sizeHV, is_rotated))
							// Keep the input and its progress when the product cannot be hung.
							if (!storage.handle_item_insertion(I, TRUE) || I.loc != storage)
								clean_by(pos[1], pos[2])
								I.clear_dehydrator_marker()
								update_icon()
							qdel(P)
							continue
						if (!P.dried_type)
							set_dry_timer(P, TIME_TO_DRY+1)
						qdel(I)
						P.visible_message(SPAN_WARNING("\The [normal_item_name(P)] on \the [src] finishes drying."))
						update_icon()
		dry_process(this_process)

/// Takes the product at the clicked icon position out of the dehydrator into new_location. Returns FALSE when none is there.
/obj/structure/dehydrator/proc/take_product_by_x_y(icon_x, icon_y, new_location)
	var/row = max(1,min(5-ceil((icon_y-3)/6),4))
	var/pos = max(1,min(ceil((icon_x-8)/5),3))
	var/real_row
	var/real_pos
	var/obj/item/S
	if (slots[row][pos] == null)
		return FALSE //no items here
	if (istext(slots[row][pos]) && findtext(slots[row][pos], "busy")) //drying object is in another slot
		real_row = text2num(copytext(slots[row][pos],5,6))
		real_pos = text2num(copytext(slots[row][pos],6,7))
	else
		real_row = row
		real_pos = pos
	S = remove_from_dehydrator(real_row, real_pos, new_location)
	clean_by(real_row, real_pos)
	update_icon()
	return S

/obj/structure/dehydrator/bullet_act(var/obj/item/projectile/P, def_zone)
	var/shoot_x = rand(1,32)
	var/shoot_y = rand(1,32)
	var/obj/item/S
	if (shoot_x>6 && shoot_x<26)
		if (shoot_y>3 && shoot_y<30) //in hitbox
			if (shoot_x==7 || shoot_x==8 || shoot_x==24 || shoot_x==25)
				return ..(P, def_zone) //hit to dehydrator vertical frame
			if (shoot_y==4 || shoot_y==5 || shoot_y==10 || shoot_y==11 || shoot_y==16 || shoot_y==17 || shoot_y==22 || shoot_y==23 || shoot_y==28 || shoot_y==29)
				return ..(P, def_zone) //hit to dehydrator horizontal frame
			//shoot throw slots, checking
			S = take_product_by_x_y(shoot_x, shoot_y, get_turf(src))
			if (S)
				S.visible_message("<span class = 'warning'>\The [S.name] gets pierced!</span>")
				P.do_bullet_act(S, def_zone) //bullet hit to product
				return FALSE
			else
				return PROJECTILE_CONTINUE //miss
	else if (shoot_y==3)
		if ((shoot_x>5 && shoot_x<9) || (shoot_x>23 && shoot_x<27))
			return ..(P, def_zone) //hit to dehydrator leg
	else if (shoot_y==2)
		if ((shoot_x>4 && shoot_x<7) || (shoot_x>25 && shoot_x<28))
			return ..(P, def_zone) //hit to dehydrator leg
	return PROJECTILE_CONTINUE //miss

// Unset in old saves. Zero explicitly identifies the ground-floor rack.
/obj/item/var/dehydrator_save_storey

/// Drops all rack items out of storage, to be restored on reinit.
/obj/structure/dehydrator/proc/clean_drop_slots() //Drop all items out without changing names, they will be restored on reinit()
	for (var/R=1, R<5, R++)
		for (var/P=1, P<4, P++)
			if (slots[R][P]<>null)
				if (!(istext(slots[R][P]) && findtext(slots[R][P], "busy")))
					var/obj/item/dropped_item = slots[R][P]
					storage.remove_from_storage(dropped_item)
					dropped_item.dehydrator_save_storey = storey_fitting
					if (storey_fitting)
						dropped_item.loft_item_put_up(storey_fitting)
					else
						dropped_item.loft_item_lift()
					// The encoded rack name must never show on hover or be clicked while it waits on the turf.
					dropped_item.mouse_opacity = 0
				slots[R][P] = null

/// Restores rack slots. Fresh racks can also hang nearby starting food.
/obj/structure/dehydrator/proc/refill(collect_loose_food = FALSE)
	var/is_rotated
	var/obj/item/weapon/reagent_containers/food/snacks/S
	var/T
	var/list/pos
	var/list/sizeHV
	var/list/displaced = list()
	clean_drop_slots()
	//place temporary dropped or saved items back in place
	for (var/obj/item/E in storey_contents(src.loc, src))
		if (findtext(E.name, "ON_DEHYDRATOR") && E.dehydrator_claimable_by(src))
			is_rotated = !!findtext(E.name, "_ROTATED_")
			T = findtext(E.name,"POS_") + 4
			T = text2num(copytext(E.name, T, T+1), 16)
			pos = split_size(T)
			sizeHV = split_size(E.dry_size, is_rotated)
			if (!dehydrator_area_free(pos, sizeHV))
				// The saved place is gone or already claimed: hand the item back as ordinary loose produce.
				E.clear_dehydrator_marker()
				displaced += E
				continue
			if (!put_in_place(E, pos, sizeHV, is_rotated, TRUE))
				E.clear_dehydrator_marker()
				displaced += E
				continue
			E.dehydrator_save_storey = null
			E.loft_item_lift()
	if (collect_loose_food)
		for (S in src.loc) // any storey: the storey is checked below
			if (!(S in displaced) && !findtext(S.name, "ON_DEHYDRATOR") && storey_of(S) == storey_fitting)
				attackby(S, null)
	update_icon()

/// Returns TRUE when the rack area at pos with size sizeHV is inside the rack and free.
/obj/structure/dehydrator/proc/dehydrator_area_free(list/pos, list/sizeHV)
	if (!islist(pos) || pos.len < 2 || !islist(sizeHV) || sizeHV.len < 2)
		return FALSE
	for (var/W=0, W<sizeHV[1], W++)
		for (var/H=0, H<sizeHV[2], H++)
			var/row = pos[1]+H
			var/column = pos[2]+W
			if (row < 1 || row > 4 || column < 1 || column > 3 || slots[row][column] != null)
				return FALSE
	return TRUE

// A live world save drops every hung item to the turf with its encoded rack state.
// Without a world restart nothing put them back, so the rack kept drawing them while
// players could walk off with "...ON_DEHYDRATOR..." items. Re-adopt once the save ends.
/// Waits for a save to end, then restores the dehydrator or reveals stray drops.
/obj/structure/dehydrator/proc/readopt_after_save(map_storage/save_storage)
	var/turf/drop_turf = get_turf(src)
	spawn(10)
		// No save-completion callback exists, so poll until this save ends, however long it takes.
		while (!gcDestroyed && (persistence_save_in_progress || persistence_save_active() || (save_storage && length(save_storage.saving_export_stack))))
			sleep(10)
		if (current_process_id == "SAVE_REPAIR_REQUIRED" || !isturf(loc) || gcDestroyed)
			reveal_dehydrator_drops(drop_turf) // let players pick strays up, which clears the encoding
			return
		reinit()

// Undo clean_drop_slots' hover hiding for items no rack will re-adopt.
/proc/reveal_dehydrator_drops(turf/T)
	if (!T)
		return
	for (var/obj/item/E in T) // any storey: this rack's encoded drops, found by name
		if (findtext(E.name, "ON_DEHYDRATOR"))
			E.mouse_opacity = initial(E.mouse_opacity)

/// Restarts the dehydrator's storage, slots and drying process after load.
/obj/structure/dehydrator/proc/reinit(collect_loose_food = FALSE)
	spawn(rand(5,15)) //To prevent too much load when starting the server and to slightly spread the processes of dehydrators loaded from the map in time.
		if (current_process_id == "SAVE_REPAIR_REQUIRED")
			return
		if (!isturf(loc))
			return
		ensure_runtime_storage()
		refill(collect_loose_food)
		current_process_id = "[time2text(world.realtime,"DDhhmmss")]-[num2text(rand(1,99999),5,10)]" //New value will kill old process on next Call
		dry_process()

/obj/structure/dehydrator/New()
	. = ..()
	ensure_runtime_storage()
	var/collect_loose_food = !restoring
	spawn(rand(5,15))
		reinit(collect_loose_food)

/// Removes the item at row and pos from the dehydrator to new_location and restores its decay.
/obj/structure/dehydrator/proc/remove_from_dehydrator(row, pos, new_location)
	var/obj/item/S
	var/T
	S = slots[row][pos]
	storage.remove_from_storage(S, new_location) //placing item from dehydrator storage to turf or into user
	if (istype(S, /obj/item/weapon/reagent_containers/food))
		var/obj/item/weapon/reagent_containers/food/D = S
		T = findtext(S.name,"DECAY_") + 6
		D.decay = text2num(copytext(S.name, T, T+8)) //restoring decay value
		spawn(600+rand(1, 50)) //in order not to create a duplicate process, we wait until the old process dies
			if (D)
				D.food_decay() //restarting decay process
	S.name = normal_item_name(S)
	return S

/obj/structure/dehydrator/Destroy()
	current_process_id = "" //To kill process
	for (var/R=1, R<5, R++)
		for (var/P=1, P<4, P++)
			if (slots[R][P]<>null)
				if (!(istext(slots[R][P]) && findtext(slots[R][P], "busy")))
					remove_from_dehydrator(R, P, src.loc)
	qdel(storage)
	storage = null
	..()

/obj/structure/dehydrator/initialize() //on new map start from .dmm
	var/collect_loose_food = !restoring
	spawn(50+rand(50,100))
		if(current_process_id=="") // for preventing double initialisation from new() and set autoinit
			reinit(collect_loose_food)
	. = ..()

/obj/structure/dehydrator/after_load() //after load from map save
	current_process_id = "" //Invalidate callbacks from before restoration.
	ensure_runtime_storage()
	spawn(50+rand(50,100))
		reinit()
	..()

/obj/structure/dehydrator/before_save() //before save to map
	//Don't know which algorithm will be used, but we have reinit() and may safely drop all items to ground without changes
	clean_drop_slots()
	update_icon() // the dropped items are no longer on the rack
	..()

/obj/structure/dehydrator/before_save_context(map_storage/save_storage, datum/save_export_frame/frame)
	// Only declare actual paid children. Busy strings reserve layout cells, and
	// one item may occupy several cells; neither adds a second transfer identity.
	var/list/paid_items = list()
	for (var/row = 1, row <= 4, row++)
		for (var/column = 1, column <= 3, column++)
			var/slot = slots[row][column]
			if (isnull(slot) || (istext(slot) && findtext(slot, "busy")))
				continue
			if (!istype(slot, /obj/item))
				throw EXCEPTION("Dehydrator save contains an invalid paid slot")
			paid_items |= slot
	var/obj/item/weapon/storage/internal/origin = storage
	if (!origin || origin.loc != src || origin.master_item != src || paid_items.len > 12 || origin.contents.len > 12)
		throw EXCEPTION("Dehydrator save has invalid paid-child ownership")
	for (var/obj/item/item in paid_items)
		if (item.loc != origin)
			throw EXCEPTION("Dehydrator save paid child left its storage")
	// An adopted wrapper can contain paid food before queued refill builds slots.
	// It is excluded from saves, so never let undeclared children disappear.
	for (var/atom/movable/child in origin.contents)
		if (!(child in paid_items))
			throw EXCEPTION("Dehydrator save has an unrepresented storage child")
	if (!paid_items.len)
		return before_save()
	if (!save_storage)
		throw EXCEPTION("Dehydrator save has no export context")
	var/turf/destination = get_turf(src)
	// The serializer rejects unsupported discovery or parent ownership before
	// the production hook clears slots or moves any paid child.
	var/datum/save_transfer/ticket = save_storage.prepare_save_transfer(frame, origin, destination, paid_items)
	if (!ticket)
		throw EXCEPTION("Dehydrator save transfer was not admitted")
	try
		before_save()
		save_storage.commit_save_transfer(ticket)
		readopt_after_save(save_storage)
	catch (var/exception/error)
		// Keep real paid items and encoded progress. Delayed refill could reclaim
		// an item whose ownership changed while sleeping; leave failure quiescent.
		current_process_id = "SAVE_REPAIR_REQUIRED"
		reveal_dehydrator_drops(get_turf(src))
		throw EXCEPTION("Dehydrator save failed; rack ownership requires repair: [error]")

// Restores an item that left a rack without going through remove_from_dehydrator().
// Mirrors that proc: plain name, encoded decay limit back, decay loop restarted.
/// Strips the dehydrator marker from the item's name and restores its decay. Returns FALSE if it had none.
/obj/item/proc/clear_dehydrator_marker(restart_delay = 600)
	var/marker = findtext(name, "ON_DEHYDRATOR")
	if (!marker)
		return FALSE
	var/decay_offset = findtext(name, "DECAY_", marker)
	var/original_decay = decay_offset ? text2num(copytext(name, decay_offset + 6, decay_offset + 14)) : null
	name = copytext(name, 1, marker)
	dehydrator_save_storey = null
	mouse_opacity = initial(mouse_opacity)
	if (istype(src, /obj/item/weapon/reagent_containers/food))
		var/obj/item/weapon/reagent_containers/food/D = src
		if (D.decay == 0 && isnum(original_decay) && original_decay > 0)
			D.decay = original_decay
			spawn(restart_delay+rand(1, 50)) //in order not to create a duplicate process, we wait until the old process dies
				if (D && !D.gcDestroyed && D.decay > 0 && !findtext(D.name, "ON_DEHYDRATOR"))
					D.food_decay()
	return TRUE

/// Checks whether this rack can recover a staged item on its tile.
/obj/item/proc/dehydrator_claimable_by(obj/structure/dehydrator/rack)
	if (!isturf(loc) || !rack || QDELETED(rack) || rack.loc != loc)
		return FALSE
	if (!isnull(dehydrator_save_storey))
		return rack.storey_fitting == dehydrator_save_storey
	var/known_storey = storey_of(src)
	if (known_storey)
		return rack.storey_fitting == known_storey
	// Old staged items had no floor. Only restore when the rack is unambiguous.
	for (var/obj/structure/dehydrator/other in loc)
		if (other != rack && !QDELETED(other))
			return FALSE
	return TRUE

/// Returns TRUE when the item carries a dehydrator marker but is no longer held by any rack.
/obj/item/proc/dehydrator_marker_orphaned()
	if (!findtext(name, "ON_DEHYDRATOR"))
		return FALSE
	if (istype(loc, /obj/item/weapon/storage/internal))
		var/obj/item/weapon/storage/internal/holder = loc
		if (istype(holder.master_item, /obj/structure/dehydrator))
			return FALSE
	if (isturf(loc))
		for (var/obj/structure/dehydrator/rack in storey_contents(loc, src))
			if (dehydrator_claimable_by(rack))
				return FALSE
	return TRUE

/obj/item/pickup(mob/user)
	if (findtext(name, "ON_DEHYDRATOR"))
		clear_dehydrator_marker()
	. = ..()

// /obj/item/weapon/pickup() does not call its parent, so food needs its own hook.
/obj/item/weapon/pickup(mob/user)
	if (findtext(name, "ON_DEHYDRATOR"))
		clear_dehydrator_marker()
	. = ..()

/obj/item/on_enter_storage(obj/item/weapon/storage/S)
	if (dehydrator_marker_orphaned())
		clear_dehydrator_marker()
	. = ..()

/obj/item/after_load()
	..()
	if (findtext(name, "ON_DEHYDRATOR"))
		// Repair items from older saves that a rack dropped and a player carried off.
		// Wait out the constructor decay callback so restoration starts only one loop.
		spawn(rand(650, 700))
			if (!gcDestroyed && dehydrator_marker_orphaned())
				clear_dehydrator_marker(0)

////////////////////////////////////////////////////////////////////////
//  Fermentation jar  //////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////
// TO DO TODO: Rework this vague mechanism into a chemical reaction, and remake the jar itself into reagents_container like a large beaker, but with much less accurate transfer amounts
// At this time it's infinity yeast generator... o_O ... yes.
/obj/item/weapon/starterjar
	needs_world_init = TRUE
	name = "fermentation starter jar"
	icon = 'icons/obj/drinks.dmi'
	desc = "A glass jar, used to multiply yeast."
	icon_state = "jar0"
	item_state = "beaker"
	var/fermenting = 0
	var/fermenting_timer = 0
	var/fermenting_contents = 0
	// One pending callback per loop; runtime only, so a loaded jar starts clean.
	var/tmp/ferment_loop = FALSE
	var/tmp/growth_loop = FALSE
	var/tmp/growth_generation = 0
	flags = FALSE

/obj/item/weapon/starterjar/attackby(obj/O as obj, mob/living/human/user as mob)
	if (fermenting != 0)
		to_chat(user, "<span class='warning'>This jar already has a starter culture inside!</span>")
		return
	if (istype(O, /obj/item/weapon/reagent_containers/food/condiment/flour))
		user.visible_message("<span class='notice'>[user.name] adds some flour to the jar.</span>",
			"<span class='notice'>You add [O.name] to the jar.</span>")
		fermenting = 1
		icon_state = "jarF"
		fermenting_timer = world.time + 1600 + rand(0,200)
		qdel(O)
		fermenting_process()
		return
	if (istype(O, /obj/item/weapon/reagent_containers/food/snacks/grown/wheat) || istype(O, /obj/item/weapon/reagent_containers/food/snacks/grown/oat) || istype(O, /obj/item/weapon/reagent_containers/food/snacks/grown/rice) || istype(O, /obj/item/weapon/reagent_containers/food/snacks/grown/barley))
		user.visible_message("<span class='notice'>[user.name] adds some grain to the jar.</span>",
			"<span class='notice'>You add [O.name] to the jar.</span>")
		fermenting = 1
		icon_state = "jarG"
		fermenting_timer = world.time + 1000 + rand(0,1400) //wild yeast have more variety
		qdel(O)
		fermenting_process()
		return
	else if (istype(O, /obj/item/weapon/reagent_containers/food/condiment/enzyme))
		user.visible_message("<span class='notice'>[user.name] adds [O.name] to the jar.</span>",
			"<span class='notice'>You add [O.name] to the jar.</span>")
		fermenting = 2
		fermenting_contents++
		icon_state = "jar1"
		qdel(O)
		yeast_growth()
		return
	else if (is_tool(O, TOOL_HAMMER) || istype(O,/obj/item/weapon/hammer/modern))
		playsound(loc, 'sound/weapons/smash.ogg', 75, 1)
		to_chat(user, "<span class='notice'>You begin smashing apart \the [src].</span>")
		if (do_after(user, 25, src))
			to_chat(user, "<span class='notice'>You smash apart \the [src].</span>")
			new /obj/item/weapon/material/shard/glass(loc)
			qdel(src)
	else
		..()

/// Advances the starter jar's flour fermentation once it is ready.
/obj/item/weapon/starterjar/proc/fermenting_process()
	if (ferment_loop || fermenting != 1)
		return
	if (world.time>=fermenting_timer)
		visible_message("The flour in the jar ferments.")
		fermenting = 2
		fermenting_contents = 1
		icon_state = "jar1"
		yeast_growth()
	else
		ferment_loop = TRUE
		spawn(100)
			ferment_loop = FALSE
			fermenting_process()

/// Cancels the starter jar's pending yeast growth.
/obj/item/weapon/starterjar/proc/cancel_yeast_growth()
	growth_generation++
	growth_loop = FALSE

/// Schedules the next yeast growth step of the starter jar.
/obj/item/weapon/starterjar/proc/yeast_growth()
	if (growth_loop || fermenting_contents <= 0)
		return
	growth_loop = TRUE
	var/generation = growth_generation
	spawn(1500+rand(0,400))
		finish_yeast_growth_tick(generation)

/// Finishes a yeast growth step for the given generation, growing the culture.
/obj/item/weapon/starterjar/proc/finish_yeast_growth_tick(generation)
	// A stale callback must not clear the replacement culture's guard.
	if (gcDestroyed || generation != growth_generation)
		return
	growth_loop = FALSE
	if (fermenting != 2 || fermenting_contents <= 0)
		return
	if (fermenting_contents < 5)
		fermenting_contents++
		icon_state = "jar[fermenting_contents]"
	yeast_growth()

/obj/item/weapon/starterjar/attack_self(var/mob/living/human/user as mob)
	if (fermenting==2 && fermenting_contents>0)
		to_chat(user, "You take some yeast out of the jar.")
		var/obj/item/weapon/reagent_containers/food/condiment/enzyme/Y = new/obj/item/weapon/reagent_containers/food/condiment/enzyme(null)
		if (!user.put_in_any_hand_if_possible(Y))
			Y.loc = usr.loc
		fermenting_contents--
		icon_state = "jar[fermenting_contents]"
		if (fermenting_contents==0)
			fermenting = 0
			cancel_yeast_growth()
	else
		..()

/// Restores the jar's fermentation state from its icon state after a load.
/obj/item/weapon/starterjar/proc/restore_from_icon_state()
	if (fermenting==0 && icon_state<>"jar0")
		switch(icon_state)
			if ("jarF", "jarG")
				fermenting = 1
				restart_fermentation_wait()
			else
				fermenting = 2
				fermenting_contents = text2num(copytext(icon_state,4,5))
				yeast_growth()

/obj/item/weapon/starterjar/initialize()
	. = ..()
	restore_from_icon_state()

// A saved jar keeps its state but not its timer or pending callback: restart
// whichever loop the saved state needs, with a fresh fermentation wait.
/// Resumes the jar's fermentation or yeast growth.
/obj/item/weapon/starterjar/proc/resume_fermentation()
	if (fermenting == 1 && !ferment_loop)
		restart_fermentation_wait()
	else if (fermenting == 2)
		yeast_growth()

/// Restarts the jar's fermentation wait timer.
/obj/item/weapon/starterjar/proc/restart_fermentation_wait()
	fermenting_timer = world.time + (icon_state == "jarG" ? 1200 : 900)
	fermenting_process()

/obj/item/weapon/starterjar/after_load()
	. = ..()
	ferment_loop = FALSE
	cancel_yeast_growth()
	restore_from_icon_state()
	resume_fermentation()

/obj/item/weapon/starterjar/get_saved_vars()
	var/list/saved = ..()
	saved -= list("ferment_loop", "growth_loop", "growth_generation")
	return saved

////////////////////////////////////////////////////////////////////////
//  Seed collector  ////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////
// TO DO TODO: If seeds genetics will be implemented, then seeds collector MUST be reworked as production collector
// TO DO TODO: save-load mechanics MUST be in storage.dm - check it and fix it if needs.
/obj/item/weapon/storage/seed_collector
	name = "seed collector"
	icon = 'icons/obj/storage.dmi'
	desc = "To store your seeds."
	icon_state = "seed_collector"
	item_state = "backpack"
	w_class = ITEM_SIZE_LARGE
	flags = FALSE
	slot_flags = SLOT_BACK
	max_storage_space = 50000 //we don't worry that, yes, all calculated by slots
	storage_slots = 21 //we need stop the mess of seeds in one bag
	can_hold = list(/obj/item/stack/farming/seeds)
	flammable = TRUE

/obj/item/weapon/storage/seed_collector/attack_self(var/mob/living/human/user as mob, var/target_loc = null)
	if (src == target_loc)
		return FALSE
	var/collected
	var/some_not_collected = FALSE
	var/some_collected = FALSE
	if (!target_loc)
		target_loc = user.loc
	for (var/obj/item/stack/farming/seeds/G in target_loc)
		collected = FALSE
		for (var/obj/item/stack/farming/seeds/S in contents)
			if (S.type == G.type && S.stack_compatible(G) && G.stack_compatible(S))
				if (S.amount+G.amount<=S.max_amount)
					S.amount += G.amount
					S.update_icon()
					to_chat(user, "<span class='notice'>You put \the [S.name] into [src][S.amount==S.max_amount ? " to full stack" : ""].</span>")
					qdel(G)
					collected = TRUE
					some_collected = TRUE
					break
				else if (S.amount < S.max_amount)
					G.amount -= S.max_amount - S.amount
					S.amount = S.max_amount
					some_collected = TRUE
					to_chat(user, "<span class='notice'>You put \the [S.name] into [src] to full stack.</span>")
		if (!collected)
			if (can_be_inserted(G, TRUE))
				to_chat(user, "<span class='notice'>You put \the [G.name] into [src], starting new stack[G.amount==G.max_amount ? " to full stack" : ""].</span>")
				handle_item_insertion(G,TRUE)
				some_collected = TRUE
			else
				some_not_collected = TRUE
	if (some_not_collected)
		to_chat(user, "<span class='warning'>Some seeds not fit into [src], make some space.</span>")
	if (src == user.s_active)
		orient2hud(user)
	return some_collected || some_not_collected

/obj/item/weapon/storage/seed_collector/afterattack(atom/target, mob/user, proximity_flag, params)
	if (proximity_flag)
		if (user.a_intent <> I_HARM)
			var/to_loc = target.loc
			if (isturf(target))
				to_loc = target
			if (!attack_self(user, to_loc))
				return
	..(target, user, proximity_flag, params)

/obj/item/stack/farming/seeds/AltClick(mob/living/user)
	..(user)
	if (istype(src.loc, /obj/item/weapon/storage/seed_collector))
		var/obj/item/weapon/storage/seed_collector/L = src.loc
		L.orient2hud(user)

/obj/item/weapon/storage/seed_collector/slot_orient_objs(rows, cols, list/obj/item/display_contents, Xcord, Ycord)
	..()
	for (var/obj/item/stack/farming/seeds/S in contents)
		S.maptext = "<font style='text-color: white; font-size: 8pt; font-family: sans-serif; -dm-text-outline: 1px black; vertical-align: top; text-align: right'>[S.amount]</font><br>"
		S.maptext += "<font style='text-color: white; font-size: 6pt; font-family: arial narrow; -dm-text-outline: 1px black; vertical-align: bottom; text-align: center'>[S.plant]</font><br>"

////////////////////////////////////////////////////////////////////////
//  Ore collector  /////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////
// TO DO TODO: save-load mechanics MUST be in storage.dm - check it and fix it if needs.
// TO DO TODO: Maybe need dirt collector, cotton collector and so on? What about other raw materials collectors? But: think for balance before.
/obj/item/weapon/storage/ore_collector
	name = "ore collector"
	icon = 'icons/obj/storage.dmi'
	desc = "A leather bag, used to collect ores and raw stones."
	icon_state = "ore_collector"
	item_state = "backpack"
	w_class = ITEM_SIZE_LARGE
	slot_flags = SLOT_BACK
	max_storage_space = 50000 //we don't worry that, yes, all calculated by slots
	storage_slots = 7 //we need stop the mess of ores in one bag
	can_hold = list(
		/obj/item/stack/ore,
		/obj/item/stack/material/stone,
		/obj/item/stack/material/sandstone,
		/obj/item/stack/material/obsidian,
		/obj/item/stack/material/marble
	)
	flammable = TRUE

/obj/item/weapon/storage/ore_collector/attack_self(var/mob/living/human/user as mob, var/target_loc = null)
	if (src == target_loc)
		return FALSE
	var/collected
	var/some_not_collected = FALSE
	var/some_collected = FALSE
	var/list/not_collected = list()
	if (!target_loc)
		target_loc = user.loc
	for (var/obj/item/stack/G in target_loc)
		if (!is_type_in_list(G, can_hold))
			continue
		collected = FALSE
		for (var/obj/item/stack/S in contents)
			if (S.type==G.type)
				if (S.amount+G.amount<=S.max_amount)
					S.amount += G.amount
					S.update_icon()
					to_chat(user, "<span class='notice'>You put \the [S.name] into [src][S.amount==S.max_amount ? " to full stack" : ""].</span>")
					qdel(G)
					collected = TRUE
					some_collected = TRUE
					break
				else if (S.amount < S.max_amount)
					G.amount -= S.max_amount - S.amount
					S.amount = S.max_amount
					some_collected = TRUE
					to_chat(user, "<span class='notice'>You put \the [S.name] into [src] to full stack.</span>")
		if (!collected)
			if (can_be_inserted(G, TRUE))
				to_chat(user, "<span class='notice'>You put \the [G.name] into [src], starting new stack[G.amount==G.max_amount ? " to full stack" : ""].</span>")
				handle_item_insertion(G,TRUE)
				some_collected = TRUE
			else
				some_not_collected = TRUE
				if (istype(G, /obj/item/stack/ore))
					if (!("ore" in not_collected))
						not_collected += "ore"
				else
					if (!("stone" in not_collected))
						not_collected += "stone"
	if (some_not_collected)
		to_chat(user, "<span class='warning'>Some [english_list(not_collected)] not fit into [src], make some space.</span>")
	if (src == user.s_active)
		orient2hud(user)
	return some_collected || some_not_collected

/obj/item/weapon/storage/ore_collector/afterattack(atom/target, mob/user, proximity_flag, params)
	if (proximity_flag)
		if (user.a_intent <> I_HARM)
			var/to_loc = target.loc
			if (isturf(target))
				to_loc = target
			if (!attack_self(user, to_loc))
				return
	..(target, user, proximity_flag, params)

/obj/item/stack/AltClick(mob/living/user)
	..(user)
	if (istype(src.loc, /obj/item/weapon/storage/ore_collector))
		var/obj/item/weapon/storage/ore_collector/L = src.loc
		L.orient2hud(user)

/obj/item/weapon/storage/ore_collector/slot_orient_objs(rows, cols, list/obj/item/display_contents, Xcord, Ycord)
	..()
	for (var/obj/item/stack/S in contents)
		var/short_name = lowertext(S.name)
		if (short_name == "mineral coal")
			short_name = "coal"
		else if (short_name == "pig iron")
			short_name = "pig iron"
		else if (findtext(short_name," "))
			short_name = copytext(short_name,1,findtext(short_name," "))
		S.maptext = "<font style='text-color: white; font-size: 8pt; font-family: sans-serif; -dm-text-outline: 1px black; vertical-align: top; text-align: right'>[S.amount]</font><br>"
		S.maptext += "<font style='text-color: white; font-size: 6pt; font-family: arial narrow; -dm-text-outline: 1px black; vertical-align: bottom; text-align: center'>[short_name]</font><br>"

////////////////////////////////////////////////////////////////////////
//  Produce basket (produce collector)  ////////////////////////////////
////////////////////////////////////////////////////////////////////////
/obj/item/weapon/storage/produce_basket
	name = "produce basket"
	icon = 'icons/obj/storage.dmi'
	desc = "A woven basket, used to collect fruits and vegetables."
	icon_state = "produce_basket"
	item_state = "produce_basket"
	w_class = ITEM_SIZE_LARGE
	flags = FALSE
	max_w_class = 3
	max_storage_space = 30
	storage_slots = 30
	display_contents_with_number = TRUE //visually stack unstackable!
	can_hold = list(/obj/item/weapon/reagent_containers/food/snacks/grown)
	flammable = TRUE
	var/tmp/next_usage = 0 //for prevent spam clicks

/obj/item/weapon/storage/produce_basket/attack_self(var/mob/living/human/user as mob, var/target_loc = null, var/obj/item/weapon/storage/from_storage=null)
	if (src == target_loc)
		return FALSE
	var/some_items = FALSE
	if (!target_loc)
		target_loc = user.loc
	for (var/obj/item/weapon/reagent_containers/food/snacks/grown/G in target_loc)
		some_items = TRUE
		if (can_be_inserted(G))
			if (from_storage)
				from_storage.remove_from_storage(G)
			handle_item_insertion(G)
	return some_items

/obj/item/weapon/storage/produce_basket/afterattack(atom/target, mob/user, proximity_flag, params)
	if (world.time >= next_usage)
		next_usage = world.time + 10
		if (proximity_flag)
			if (user.a_intent <> I_HARM)
				var/to_loc = target.loc
				var/obj/item/weapon/storage/to_storage = null
				if (isturf(target))
					to_loc = target
				if (istype(target, /obj/item/weapon/storage))
					to_storage = target
					to_loc = target.contents
				if (!attack_self(user, to_loc, to_storage))
					//no items here? try unloading!
					var/some_items = FALSE
					for (var/obj/item/weapon/reagent_containers/food/snacks/grown/G in contents)
						some_items = TRUE
						if (to_storage)
							if (to_storage.can_be_inserted(G))
								remove_from_storage(G)
								to_storage.handle_item_insertion(G)
							else
								break
						else
							remove_from_storage(G, to_loc)
					if (some_items)	//items was unloaded
						if (to_storage)
							to_storage.update_icon()
						if (src.loc <> user) //returning back in hand!
							user.put_in_active_hand(src)
						return
				else //after loading items
					if (to_storage)
						to_storage.update_icon()
					if (src.loc <> user) //returning back in hand!
						user.put_in_active_hand(src)
					return
	..(target, user, proximity_flag, params)

////////////////////////////////////////////////////////////////////////
//  Oil well  //////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////
//TO DO TODO: Add examine proc
//TO DO TODO: Some kind of mechanical energy must be needed to work.
//TO DO TODO: Check /obj/structure/oil_spring in code... it's need to be cleaned! BTW, all oil_fires.dm must be cleaned
//TO DO TODO: Make petroleum production more realistic.... maybe, or not
//TO DO TODO: Clean fuckups in oil_fires.dm
//TO DO TODO: Make different types of blood/oil (look at glass.dm)
//TO DO TODO: Clean fuckups with item/flashlight
/obj/structure/oilwell
	needs_world_init = TRUE
	name = "wooden oil well"
	desc = "An oil well, extracting petroleum to a barrel."
	icon = 'icons/obj/obj32x64.dmi'
	icon_state = "oilwell"
	anchored = TRUE
	density = TRUE
	flammable = TRUE
	var/tmp/obj/structure/oil_spring/base = null
	var/tmp/obj/item/weapon/reagent_containers/glass/barrel/work_barrel = null // carried
	var/tmp/extracting_now = FALSE
	var/tmp/extraction_pending = FALSE
	var/tmp/extraction_due = 0
	// Petroleum per two-minute batch: one well keeps one refinery fed
	// (it refines 10 crude a minute, modern_items.dm).
	var/batch_amount = 20
	not_movable = TRUE
	not_disassemblable = FALSE

/obj/structure/oilwell/New()
	. = ..()
	link_to_spring(FALSE)

/// Links the oil well to the spring on its tile and starts extraction.
/obj/structure/oilwell/proc/link_to_spring(load_floor_barrel = FALSE)
	base = null
	for (var/obj/structure/oil_spring/OS in storey_contents(src.loc, src))
		base = OS
		break
	load_barrel(load_floor_barrel)
	start_extraction()

/// Starts oil extraction when the well has a source and barrel.
/obj/structure/oilwell/proc/start_extraction()
	if (has_source() && work_barrel && work_barrel.loc == src && !extracting_now)
		extracting_now = TRUE
		extraction_due = world.time + 1200
		extract()

// The petroleum source this well draws from: the colocated spring here, a
// seabed oil field for offshore rigs (offshore_rig.dm).
/// Returns TRUE when the well sits on a spring that is flowing.
/obj/structure/oilwell/proc/has_source()
	return base && base.loc == loc && base.flows()

// One due batch into the work barrel.
/// Pumps one batch of petroleum from the spring into the well's barrel, using up spring supply.
/obj/structure/oilwell/proc/pump_batch()
	// The pump's shaft and bearing wear with every stroke (materials/machine_slots.dm).
	if (!machine_pump_batch_allowed(src))
		return
	if (base.counter > 0)
		var/amount = min(work_barrel.reagents.get_free_space(), batch_amount)
		if (land_oil_enabled())
			amount = land_oil_draw(get_turf(src), amount) // land_oil_fields.dm: the field runs down and moves on
		if (amount > 0)
			work_barrel.reagents.add_reagent("petroleum", amount)
		base.counter--
		base.update_icon()
	if (base.counter < 1 && base.timeout < world.time)
		base.timeout = world.time + 600
		base.refill()

/// Stops the well's oil extraction.
/obj/structure/oilwell/proc/stop_extraction()
	extracting_now = FALSE
	extraction_due = 0

/// Runs the well's repeating extraction, pumping oil while it has a source and room in its barrel.
/obj/structure/oilwell/proc/extract()
	if (!extracting_now || extraction_pending)
		return
	if (!isturf(loc) || !has_source() || !work_barrel || work_barrel.loc != src || !work_barrel.reagents || work_barrel.reagents.get_free_space() <= 0)
		if (base && base.loc != loc)
			base = null
		if (work_barrel && work_barrel.loc != src)
			work_barrel = null
		stop_extraction()
		return
	if (world.time >= extraction_due)
		pump_batch()
		extraction_due = world.time + 1200
		if (work_barrel.reagents.get_free_space() <= 0)
			stop_extraction()
			return
	// One short callback bounds retained state after stop, save or destruction.
	extraction_pending = TRUE
	spawn(20)
		extraction_pending = FALSE
		if (extracting_now)
			extract()

// The saved contents own the barrels; work_barrel is only a runtime link.
// Full barrels must remain reachable for removal, automation and pipe output.
/// Returns the well's working barrel, finding one inside it if needed.
/obj/structure/oilwell/proc/recover_barrel()
	if (work_barrel && work_barrel.loc == src)
		return work_barrel
	stop_extraction()
	work_barrel = null
	for (var/obj/item/weapon/reagent_containers/glass/barrel/contained in contents)
		if (contained.loc == src)
			work_barrel = contained
			break
	return work_barrel

/// Loads a barrel into the well, optionally taking one from the floor, and starts extraction.
/obj/structure/oilwell/proc/load_barrel(load_floor_barrel = TRUE)
	if (recover_barrel())
		start_extraction()
		return
	if (!load_floor_barrel)
		return
	for (var/obj/item/weapon/reagent_containers/glass/barrel/B in storey_contents(src.loc, src))
		if (B.reagents.total_volume<B.reagents.maximum_volume)
			work_barrel = B
			B.loc = src
			start_extraction()
			break

/// Stops extraction and drops the well's barrel onto its tile.
/obj/structure/oilwell/proc/unload_barrel()
	recover_barrel()
	stop_extraction()
	if (work_barrel && work_barrel.loc == src)
		work_barrel.loc = get_turf(src)
	work_barrel = null

/obj/structure/oilwell/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (istype(W, /obj/item/machine_part) && machine_install_part(src, W, user))
		return
	if (istype(W, /obj/item/weapon/reagent_containers/glass/barrel))
		var/mob/living/loader = user
		if (!istype(loader))
			return
		load_barrel(FALSE)
		if (!work_barrel)
			if (do_after(user, 35, src))
				if (QDELETED(src) || QDELETED(loader) || QDELETED(W))
					return
				load_barrel(FALSE)
				if (work_barrel || W.loc != user || user.z != z || !within_reach(user, src))
					return
				if (!W.reagents || W.reagents.get_free_space() <= 0)
					to_chat(user, SPAN_WARNING("The barrel has no room for oil."))
					return
				if (!loader.transfer_held_item_to(W, src))
					return
				load_barrel(FALSE)
				if (work_barrel != W || W.loc != src)
					return
				user.visible_message("<span class='notice'>[user] puts \the [W] in \the [src].</span>",
					"<span class='notice'>You put \the [W] in \the [src].</span>")
		else
			to_chat(user, "<span class='warning'>There is already a connected [work_barrel].</span>")
		return
	if (is_tool(W, TOOL_HAMMER))
		hammer_action(user, W, 270, list("/obj/item/stack/material/woodplank"), list(30))
		return
	..(W, user)

/obj/structure/oilwell/attack_hand(var/mob/living/human/H)
	load_barrel(FALSE)
	if (work_barrel)
		var/obj/item/weapon/reagent_containers/glass/barrel/removing = work_barrel
		to_chat(H, "You start taking \the barrel from \the [src]...")
		if (do_after(H, 35, src))
			if (work_barrel != removing || removing.loc != src)
				return
			H.visible_message("<span class='notice'>[H] removes \the [work_barrel] from \the [src].</span>",
				"<span class='notice'>You remove \the [work_barrel] from \the [src].</span>",)
			unload_barrel()
	else
		load_barrel()
		to_chat(H, work_barrel ? "You connect the nearby barrel to \the [src]." : "There is no nearby empty container to connect to \the [src].")

/obj/structure/oilwell/Destroy()
	unload_barrel()
	// Older saves can contain several barrels with no runtime link. Return all
	// original objects before parent destruction deletes the remaining contents.
	var/turf/T = get_turf(src)
	if (T)
		for (var/obj/item/weapon/reagent_containers/glass/barrel/contained in contents.Copy())
			if (contained.loc == src)
				contained.loc = T
	base = null
	. = ..()

/obj/structure/oilwell/initialize()
	. = ..()
	link_to_spring()

/obj/structure/oilwell/before_save()
	. = ..()
	stop_extraction()

/obj/structure/oilwell/after_load()
	. = ..()
	extraction_pending = FALSE
	stop_extraction()
	link_to_spring()

/obj/structure/oilwell/get_saved_vars()
	var/list/saved = ..()
	saved -= list("base", "work_barrel", "extracting_now", "extraction_pending", "extraction_due")
	return saved

////////////////////////////////////////////////////////////////////////
//  Printing press  ////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////
//TO DO TODO: FIX books at maps!
//TO DO TODO: Fix Chemistry-Reagents-Compounds.dm for compound reactions to books
//TO DO TODO: Fix books recipes. Book is book! Why is 15 wood for book? It's a house? WALL?
//TO DO TODO: Split research "books" to different items types. Stone must be stone. Scroll must be scroll. Paper must be paper. Wood must be wood... Yes, create another type of book: Waxed tablet.
//TO DO TODO: Make a parchments (paper from leather) ? Think about it wisely...
//TO DO TODO: Rework books crafting, they must be crafted from paper or parchments (if it is a book). Parchments book is a different item from paper book.
//TO DO TODO: Rework paper crafting. It's must be different from age to age.
//TO DO TODO: below are not completed rework of printing press... Complete it LATER, not now.
//TO DO TODO: languages for text... many work at /obj/item/weapon/pen , languages for books, languages for all what may be wroten.

//below are untouched original code of printing press... mostly untouched
////////////////////PRINTING/PRESS///////////////////////////
/obj/structure/printingpress
	name = "printing press"
	desc = "Used to copy books, papers and maps. Driven by a mill wheel, windmill, engine or line shaft beside it, it prints faster."
	icon = 'icons/obj/structures.dmi'
	icon_state = "printingpress0"
	anchored = TRUE
	density = TRUE
	flammable = TRUE
	var/list/obj/item/base = list()
	var/list/obj/item/copy = list()
	var/copying = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE

// Driven by a mill wheel, windmill, engine or line shaft next to it
// (mechanical_power.dm), the press prints in the drive's share of the time
// (machine_work_time()).
/obj/structure/printingpress
	drive_draw = 1
	drive_torque_min = 200

/obj/structure/printingpress/persistence_runtime_var(key)
	return key == "copying" || ..()

/obj/structure/printingpress/after_load()
	..()
	copying = FALSE
	icon_state = "printingpress0"

/obj/structure/printingpress/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (copying)
		return
	if(istype(W, /obj/item/weapon/book/node_book))
		return print_recipe_manual(W, user)
	if(istype(W, /obj/item/weapon/book/node_compendium))
		to_chat(user, SPAN_WARNING("Print individual manuals before binding them into a compendium."))
		return
	if (istype(W, /obj/item/weapon/paper_bin) && map && map.book_research_enabled())
		return load_paper_bin(W, user)
	if (istype(W, /obj/item/weapon/paper_bundle) && length(bundle_blank_sheets(W)) && map && map.book_research_enabled())
		return load_paper_bundle(W, user)
	if (blank_writing_sheet(W) && W.loc == user && map && map.book_research_enabled())
		var/use = WWinput(user, "Load this sheet as printing paper for books, or as a document copy?", "Printing Press", "Cancel", list("Printing paper", "Document copy", "Cancel"))
		if (use == "Printing paper")
			return load_printing_sheet(W, user)
		if (use != "Document copy")
			return
	if (istype(W, /obj/item/weapon/paper))
		return insert_copy_paper(W, user)
	if (istype(W, /obj/item/weapon/book) || istype(W, /obj/item/weapon/cartography_map))
		return insert_press_book_or_map(W, user)

	if (is_tool(W, TOOL_WRENCH))
		toggle_anchor(user)
	else if (is_tool(W, TOOL_HAMMER) || istype(W,/obj/item/weapon/hammer/modern))
		playsound(loc, 'sound/items/Screwdriver.ogg', 75, TRUE)
		to_chat(user, "<span class='notice'>You begin dismantling \the [src].</span>")
		if (do_after(user,60,src))
			to_chat(user, "<span class='notice'>You dismantle \the [src].</span>")
			for (var/i=1, i<=5, i++)
				new /obj/item/stack/material/woodplank(loc) //5 out of 12 planks to craft
			machine_drop_fitted_parts(src)
			qdel(src)

	else
		..()

/// Lets user feed a book or map into the printing press to copy it. Returns TRUE on success.
/obj/structure/printingpress/proc/insert_press_book_or_map(obj/item/weapon/document, mob/living/user)
	var/client/session = user ? user.client : null
	if (copying || !paper_document_copy_actor_valid(user, session, src) || QDELETED(document) || document.loc != user || user.get_active_hand() != document || !islist(base) || !islist(copy))
		return FALSE
	var/list/choices = list("Cancel")
	if (!base.len)
		choices += "Original"
	if (!copy.len)
		choices += "Copy"
	if (choices.len == 1)
		to_chat(user, SPAN_WARNING("Both slots are full. Use Unload Printing Press to clear them."))
		return FALSE
	var/choice = WWinput(user, "Add to original or copy?", "Printing Press", "Cancel", choices)
	if (!(choice in choices) || choice == "Cancel" || QDELETED(src) || copying || !paper_document_copy_actor_valid(user, session, src) || QDELETED(document) || document.loc != user || user.get_active_hand() != document || !islist(base) || !islist(copy))
		return FALSE
	var/list/slot = choice == "Original" ? base : copy
	if (slot.len)
		to_chat(user, SPAN_WARNING("That slot is already occupied."))
		return FALSE
	if (istype(document, /obj/item/weapon/cartography_map))
		var/obj/item/weapon/cartography_map/M = document
		if (choice == "Original" ? !M.map_has_content() : !M.map_copy_blank())
			to_chat(user, SPAN_WARNING(choice == "Original" ? "There is nothing on [M] to print." : "The copy must be a blank map."))
			return FALSE
	if (istype(document, /obj/item/weapon/book/language_book))
		var/obj/item/weapon/book/language_book/LB = document
		if (choice == "Original" ? !LB.written : LB.written)
			to_chat(user, SPAN_WARNING(choice == "Original" ? "You can't copy an empty language book." : "You can't copy over a written language book."))
			return FALSE
	if (choice == "Copy" && press_prints_whole_book(document))
		var/obj/item/weapon/book/B = document
		if (!B.monk_copy_blank())
			to_chat(user, SPAN_WARNING("The copy must be a blank book."))
			return FALSE

	// Reserve before inventory callbacks, which can destroy the machine.
	slot += document
	copying = TRUE
	var/transferred = user.transfer_held_item_to(document, src)
	if (QDELETED(src))
		return FALSE
	copying = FALSE
	if (!transferred || QDELETED(document) || document.loc != src || !paper_document_copy_actor_valid(user, session, src) || slot != (choice == "Original" ? base : copy) || slot.len != 1 || slot[1] != document)
		slot -= document
		if (!QDELETED(document) && document.loc == src)
			document.forceMove(get_turf(src))
		return FALSE
	return TRUE

/obj/structure/printingpress/verb/unload_printing_press()
	set name = "Unload Printing Press"
	set category = null
	set src in oview(1)
	if (!isliving(usr) || copying || !paper_document_copy_actor_valid(usr, usr.client, src))
		return
	eject_press_documents(get_turf(src), usr)

/// Returns TRUE when the press still holds document D.
/obj/structure/printingpress/proc/press_retains_document(obj/item/D)
	return !QDELETED(D) && (D.loc == src || isnull(D.loc))

/obj/structure/printingpress/attack_hand(var/mob/living/human/H)
	var/client/session = H ? H.client : null
	if (copying || !paper_document_copy_actor_valid(H, session, src))
		return
	if (isemptylist(base) && isemptylist(copy))
		to_chat(H, "There is nothing inside the press.")
		return
	if (isemptylist(base) || isemptylist(copy))
		eject_press_documents(get_turf(src), H)
		return
	if (!isemptylist(base) && !isemptylist(copy))
		if (base.len != 1 || copy.len != 1 || !press_retains_document(base[1]) || !press_retains_document(copy[1]) || base[1] == copy[1])
			to_chat(H, SPAN_WARNING("The press can't use these slots. Use Unload Printing Press to recover the documents."))
			return
		if (base[1].type != copy[1].type)
			to_chat(H, "Both documents must be of the same type.")
			eject_press_documents(get_turf(src), H)
			return
		else
			if (istype(base[1], /obj/item/weapon/paper))
				return copy_paper_document(H)
			if (istype(base[1], /obj/item/weapon/cartography_map))
				return print_map(H)
			if (press_prints_whole_book(base[1]))
				return print_whole_book(H)
			// All remaining eligible inputs are legacy book variants.
			if (!istype(base[1], /obj/item/weapon/book))
				return
			var/spawntimer = 250
			var/obj/item/weapon/original = base[1]
			var/obj/item/weapon/stock = copy[1]
			copying = TRUE
			visible_message("Copying \the [base[1]]...")
			icon_state = "printingpress1"
			var/done = do_after(H, machine_work_time(src, spawntimer), src)
			if (QDELETED(src))
				return
			if (done && paper_document_copy_actor_valid(H, session, src))
				if (length(base) == 1 && length(copy) == 1 && base[1] == original && copy[1] == stock && press_retains_document(original) && press_retains_document(stock))
					visible_message("The printing press finishes copying.")
					icon_state = "printingpress0"
					for(var/obj/item/weapon/B in base)
						B.loc = get_turf(src)
						base -= B
						if (istype(B, /obj/item/weapon/book) && !istype(B, /obj/item/weapon/book/holybook) && !istype(B, /obj/item/weapon/book/research) && !istype(B, /obj/item/weapon/book/language_book))
							var/obj/item/weapon/book/NC = B
							var/obj/item/weapon/book/NB = new/obj/item/weapon/book(get_turf(src))
							NB.dat = NC.dat
							NB.due_date = NC.due_date
							NB.author = NC.author
							NB.unique = NC.unique
							NB.title = NC.title
						else if (istype(B, /obj/item/weapon/book/holybook))
							var/obj/item/weapon/book/holybook/NC = B
							var/obj/item/weapon/book/holybook/NB = new/obj/item/weapon/book/holybook(get_turf(src))
							NB.author = NC.author
							NB.title = NC.title
							NB.name = NC.name
							NB.desc = NC.desc
							NB.religion = NC.religion
							NB.religion_type = NC.religion_type
						else if (istype(B, /obj/item/weapon/book/research))
							var/obj/item/weapon/book/research/NC = B
							var/obj/item/weapon/book/research/NB = new/obj/item/weapon/book/research(get_turf(src))
							NB.author = NC.author
							NB.title = NC.title
							NB.name = NC.name
							NB.desc = NC.desc
							NB.completed = list()
							NB.k_class = "none"
							NB.k_level = 0
							NB.styleb = "scroll"
						else if (istype(B, /obj/item/weapon/book/language_book))
							var/obj/item/weapon/book/language_book/NC = B
							var/obj/item/weapon/book/language_book/NB = new/obj/item/weapon/book/language_book(get_turf(src))
							NB.written = TRUE
							NB.lang1 = NC.lang1
							NB.lang2 = NC.lang2
							NB.name = NC.name
							NB.desc = NC.desc
							/*
 							//These have no sense for research or not used anywhere in code
							NB.sum_a = NC.sum_a = 0
							NB.sum_b = NC.sum_b = 0
							NB.sum_c = NC.sum_c = 0
							NB.monk = NC.monk = FALSE //if the book was authored by a monk
							NB.religion = NC.religion = "none"
							*/
					for(var/obj/item/weapon/C in copy)
						copy -= C
						qdel(C)
					copying = FALSE
					return
			copying = FALSE
			icon_state = "printingpress0"
			return
	return

////////////////////////////////////////////////////////////////////////
//  Canning  ///////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////
//TO DO TODO: look to this code later, not now. Some fixes was implemented, but not detailed.
/obj/structure/canner
	name = "canner"
	desc = "A pressure tool used to seal cans."
	icon = 'icons/obj/cans.dmi'
	icon_state = "canner"
	anchored = TRUE
	density = FALSE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	flags = CONDUCT

// A seal in progress does not survive a reload: show the idle canner.
/obj/structure/canner/after_load()
	. = ..()
	icon_state = "canner"

/obj/structure/canner/attackby(var/obj/item/W as obj, var/mob/living/human/H as mob)
	if (istype(W, /obj/item/weapon/can))
		var/obj/item/weapon/can/C = W
		if (C.open && C.stored.len && C.loc == H)
			to_chat(H, "You start sealing \the [C]...")
			icon_state = "canner_active"
			if (do_after(H, 50, src) && !QDELETED(src) && !QDELETED(C) && C.loc == H && C.open && C.stored.len)
				to_chat(H, "You finish sealing \the [C].")
				C.open = FALSE
				C.sealed = TRUE
				C.update_icon()
				icon_state = "canner"
			else if (!QDELETED(src))
				icon_state = "canner"
		return
	if (is_tool(W, TOOL_WRENCH))
		toggle_anchor(H)
		return
	if (is_tool(W, TOOL_HAMMER))
		playsound(loc, 'sound/items/Screwdriver.ogg', 75, TRUE)
		to_chat(H, "<span class='notice'>You begin dismantling \the [src].</span>")
		if (do_after(H, 50, src))
			to_chat(H, "<span class='notice'>You dismantle \the [src].</span>")
			var/P = "/obj/item/stack/material/iron"
			new P(loc, 4) //4 out of 7 to craft
			qdel(src)

/obj/item/weapon/can
	name = "empty can"
	desc = "A tin can that can keep food good for a long time. Can fit 5 units."
	icon = 'icons/obj/cans.dmi'
	icon_state = "can_empty"
	var/base_icon = "can"
	w_class = ITEM_SIZE_SMALL
	flammable = FALSE
	slot_flags = null
	var/max_capacity = 5
	var/brand = ""
	var/list/obj/item/stored = list()
	var/open = TRUE
	var/sealed = FALSE
	var/customcolor1 = null
	var/customcolor2 = null
	basematerials = list("tin", 0.45)
	New()
		flags |= CONDUCT

/obj/item/weapon/can/small
	name = "empty small can"
	desc = "A tin can that can keep food good for a long time. Can fit 3 units."
	icon_state = "small_can_empty"
	base_icon = "small_can"
	w_class = ITEM_SIZE_TINY
	slot_flags = SLOT_POCKET
	max_capacity = 3
	basematerials = list("tin", 0.3)

/obj/item/weapon/can/large
	name = "empty large can"
	desc = "A tin can that can keep food good for a long time. Can fit 10 units."
	icon_state = "large_can_empty"
	base_icon = "large_can"
	w_class = ITEM_SIZE_NORMAL
	slot_flags = null
	max_capacity = 10
	basematerials = list("tin", 0.9)

/obj/item/weapon/can/update_icon()
	if (open)
		if (stored.len)
			icon_state = "[base_icon]_open"
		else
			icon_state = "[base_icon]_empty"
	else
		icon_state = "[base_icon]"

/obj/item/weapon/can/persistence_runtime_var(key)
	return key == "overlays" || ..()

/obj/item/weapon/can/after_load()
	..()
	update_icon()
	do_color()

/obj/item/weapon/can/attackby(var/obj/item/W as obj, var/mob/living/human/H as mob)
	if (istype(W, /obj/item/weapon/reagent_containers/food/snacks) && open)
		if (stored.len<max_capacity && !sealed)
			stored += W
			H.drop_from_inventory(W)
			W.forceMove(src)
			to_chat(H, "You put \the [W] in \the [src].")
			icon_state = "[base_icon]_open"
			if (stored.len==1)
				name = "[brand]canned [W]"
				name = replacetext(name, "the","")
			else
				if (!findtext(name, "[W]"))
					name = replacetext(name, " and ",", ")
					name = "[name] and [W]"
					name = replacetext(name, "the","")
			if (!findtext(W.name, "canned"))
				W.name = replacetext(W.name, "the","")
				W.name = "canned [W.name]"
			name = replacetext(name, "  "," ")
			var/obj/item/weapon/reagent_containers/food/snacks/S = W
			if (S.satisfaction > 0)
				S.satisfaction *= 0.5 //canned food doesn't taste as good
			else
				S.satisfaction *= 1.5 //food that is already bad will taste worse when canned
		else
			to_chat(H, "<span class='notice'>\the [src] is full!</span>")
		return
	if (is_tool(W, TOOL_KNIFE) || istype(W, /obj/item/weapon/attachment/bayonet))
		if (!open)
			open = TRUE
			update_icon()
			food_keeping_changed(src) // opened food starts to age
			to_chat(H, "You open \the [src].")
		return
	..()

/obj/item/weapon/can/attack_hand(mob/living/human/user)
	if (stored.len && user.has_empty_hand() && loc == user && open)
		for (var/obj/item/I in stored)
			I.loc = user.loc
			stored -= I
			user.put_in_active_hand(I)
			to_chat(user, "You remove \the [I] from \the [src].")
			if (!stored.len)
				name = "empty [brand]can"
				icon_state = "[base_icon]_empty"
			break //one item per time
	else
		..()

/// Applies the can's custom colour overlays.
/obj/item/weapon/can/proc/do_color()
	if (customcolor1)
		var/image/colorov1 = image("icon" = icon, "icon_state" = "[base_icon]_o1")
		colorov1.color = customcolor1
		overlays += colorov1
	if (customcolor2)
		var/image/colorov2 = image("icon" = icon, "icon_state" = "[base_icon]_o2")
		colorov2.color = customcolor2
		overlays += colorov2

/obj/item/weapon/can/filled
	var/list/randbrand = list(
		"Master Taislin", "Metsobeshi", "Old Man", "Welmert",
		"McDonohugh", "McKellen's Delight",	"Freeman", "Valithorento's Finest",
		"Slowman", "Pajeet Special", "Toyoda", "Uma Delicia",
		"Ooga's Cuisine", "Burner King", "Kenobi Kabosh"
	)
	var/list/custcolor = list(
		"#bb5865", "#66b985", "#f9e082", "#7694d0", "#f6a879", "#b88fd0", "#72cfcf", "#8b537a",
		"#bbdf8e", "#f5c5c5", "#5a8080", "#d4b4e8", "#b19f8a", "#f5f3d9", "#9c1414", "#9ed3b5",
		"#9e9f61", "#f6cfb5", "#282869", "#b3b3b3", "#f7f7f7", "#333333"
	)

	var/list/filllist = list(
		/obj/item/weapon/reagent_containers/food/snacks/grown/grapes, /obj/item/weapon/reagent_containers/food/snacks/grown/olives,
		/obj/item/weapon/reagent_containers/food/snacks/grown/mushroom,	/obj/item/weapon/reagent_containers/food/snacks/grown/watermelon,
		/obj/item/weapon/reagent_containers/food/snacks/grown/orange, /obj/item/weapon/reagent_containers/food/snacks/grown/apple,
		/obj/item/weapon/reagent_containers/food/snacks/grown/banana, /obj/item/weapon/reagent_containers/food/snacks/grown/coconut,
		/obj/item/weapon/reagent_containers/food/snacks/grown/tomato, /obj/item/weapon/reagent_containers/food/snacks/grown/beans,
		/obj/item/weapon/reagent_containers/food/snacks/grown/cabbage, /obj/item/weapon/reagent_containers/food/snacks/grown/carrot,
		/obj/item/weapon/reagent_containers/food/snacks/grown/corn
	)
	var/currspawn = null
	icon_state = "can"

/obj/item/weapon/can/filled/New()
	..()
	// The loader supplies the saved contents; an open can has the default access state.
	if (persistence_saved_atom_construction)
		return
	currspawn = pick(filllist)
	brand = "[pick(randbrand)]"
	stored = fill()
	open = FALSE
	sealed = TRUE
	customcolor1 = pick(custcolor)
	customcolor2 = pick(custcolor)
	name = "[brand]'s [stored[1].name]"
	spawn(1)
		do_color()

/// Fills the can with several canned items of one random food type.
/obj/item/weapon/can/filled/proc/fill()
	var/list/tlist = list()
	currspawn = pick(filllist)
	for (var/i=1, i <= rand(3,5), i++)
		var/obj/item/weapon/reagent_containers/food/snacks/grown/GS = new currspawn(src)
		GS.name = "canned [GS.name]"
		if (GS.satisfaction>0)
			GS.satisfaction *= 0.5 //canned food doesn't taste as good
		else
			GS.satisfaction *= 1.5 //food that is already bad will taste worse when canned
		tlist += GS
	return tlist

/obj/item/weapon/can/JPNMRE //I'm too sleep deprived and brain dead to figure out how to do this properly -kenobi
	var/list/randbrand = list(
		"IJA", "IJN"
	)
	var/list/custcolor = list(
		"#8F1313"
	)

	var/list/filllist = list(
		/obj/item/weapon/reagent_containers/food/snacks/boiledrice, /obj/item/weapon/reagent_containers/food/snacks/ramen,
		/obj/item/weapon/reagent_containers/food/snacks/driedsalmon,	/obj/item/weapon/reagent_containers/food/snacks/hardtack
	)
	icon_state = "can"
	var/currspawn = null
/obj/item/weapon/can/JPNMRE/New()
	..()
	if (persistence_saved_atom_construction)
		return
	currspawn = pick(filllist)
	brand = "[pick(randbrand)]"
	stored = fill()
	open = FALSE
	sealed = TRUE
	customcolor1 = pick(custcolor)
	customcolor2 = pick(custcolor)
	name = "[brand]'s [stored[1].name]"
	spawn(1)
		do_color()

/// Fills the ration can with several canned items of one random food type.
/obj/item/weapon/can/JPNMRE/proc/fill()
	var/list/tlist = list()
	currspawn = pick(filllist)
	for (var/i=1, i <= rand(3,5), i++)
		var/obj/item/weapon/reagent_containers/food/snacks/grown/GS = new currspawn(src)
		GS.name = "canned [GS.name]"
		if (GS.satisfaction>0)
			GS.satisfaction *= 0.5 //canned food doesn't taste as good
		else
			GS.satisfaction *= 1.5 //food that is already bad will taste worse when canned
		tlist += GS
	return tlist
////////////////////////////////////////////////////////////////////////
//  Compost bin  ///////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////
// TO DO TODO: Think about what if game continues after saving??? Yes, think it in details.
// TO DO TODO: Maybe a rough estimate of the quantity from the whole like in examine() make more global procedure?
/obj/structure/compost
	needs_world_init = TRUE
	name = "compost bin"
	desc = "A wood box, used to turn trash and scraps into fertilizer."
	icon = 'icons/obj/structures.dmi'
	icon_state = "compostbin"
	anchored = TRUE
	density = TRUE
	flammable = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	// Saved directly so a save of a running world leaves the stock in place (#5292).
	var/current = 0
	var/tmp/composting = FALSE

/obj/structure/compost/examine(mob/user)
	if (!..(user, TRUE))
		return
	if (nitrary_mode)
		nitrary_examine(user)
		return
	if (current==0)
		to_chat(user, "<span class='notice'>It's empty</span>")
	else if (current<1)
		to_chat(user, "<span class='notice'>There is mixed waste, but not enough to start the composting process.</span>")
	else if (current<2.5)
		to_chat(user, "<span class='notice'>The [src] is less than a quarter full, the composting process is in progress.</span>")
	else if (current<3.3)
		to_chat(user, "<span class='notice'>The [src] is less than a third full, the composting process is in progress.</span>")
	else if (current>=10)
		to_chat(user, "<span class='notice'>The [src] is full and the composting process is in progress.</span>")
	else if (current>7.5)
		to_chat(user, "<span class='notice'>The [src] is more than three-quarters full and the composting process is in progress.</span>")
	else if (current>6.6)
		to_chat(user, "<span class='notice'>The [src] is more than two-thirds full and the composting process is in progress.</span>")
	else if (current>5)
		to_chat(user, "<span class='notice'>The [src] is more than half full and the composting process is in progress.</span>")
	else
		to_chat(user, "<span class='notice'>The [src] is less than half full and the composting process is in progress.</span>")

// A load starts composting in after_load, once the saved stock is in. Here it
// would sweep saved waste lying nearby into a stock the load then overwrites.
/obj/structure/compost/New()
	..()
	if (!restoring)
		initialize()

// Only the save marker may restore a legacy balance above the input cap.
/// Adds amount_to_add of item W from H to the compost bin and consumes the item.
/obj/structure/compost/proc/add(obj/item/W, mob/living/human/H, amount_to_add, legacy_marker = FALSE)
	if (!legacy_marker && amount_to_add > 10 - current)
		return
	credit_compost(H, W.name, amount_to_add)
	qdel(W)

/obj/structure/compost/attackby(var/obj/item/W as obj, var/mob/living/human/H as mob)
	if (is_tool(W, TOOL_WRENCH))
		wrench_action(H)
		return TRUE
	if (is_tool(W, TOOL_HAMMER))
		hammer_action(H, W, 150, list("/obj/item/stack/material/woodplank"), list(7))
		return TRUE
	if (nitrary_mode)
		nitrary_feed(W, H)
		return TRUE
	if (current>=10)
		to_chat(H, "<span class='warning'>The compost bin is full!</span>")
		return
	if (istype(W, /obj/item/weapon/reagent_containers/food) || istype(W, /obj/item/stack/dung) || compost_stack_units_per_credit(W))
		H.drop_item(src.loc)
		auto_load(H)
		return TRUE
	to_chat(H, "<span class='warning'>\the [W] is not suitable for compost.</span>")

/// Loads compostable items on the bin's tile into it, warning H when it is full.
/obj/structure/compost/proc/auto_load(var/mob/living/human/H)
	if (nitrary_mode)
		return
	for (var/obj/item/W in storey_contents(src.loc, src))
		if (current>=10)
			if (H)
				to_chat(H, "<span class='warning'>The compost bin is full!</span>")
			break
		if (istype(W, /obj/item/weapon/reagent_containers/food/snacks/poo)) //poo and fertilizer not need compost, but we have now storage for poo
			if (istype(W, /obj/item/weapon/reagent_containers/food/snacks/poo/fertilizer))
				continue
			if (istype(W, /obj/item/weapon/reagent_containers/food/snacks/poo/animal))
				continue
			add(W, H, 0.75) //human poo is near fertilizer, but need composting first
			continue
		if (istype(W, /obj/item/stack/dung))
			continue
		if (W.type == /obj/item/stack/ore)
			add(W, H, W.amount * 10, legacy_marker = TRUE) // Old save marker, not an input material
			continue
		if (istype(W, /obj/item/weapon/reagent_containers/food))
			add(W, H, 0.5)
			continue
		var/units_per_compost = compost_stack_units_per_credit(W)
		if (units_per_compost)
			add_compost_stack(W, H, units_per_compost)

/// Returns how many units of the stack W make one unit of compost.
/obj/structure/compost/proc/compost_stack_units_per_credit(obj/item/W)
	if (istype(W, /obj/item/stack/material/leaf))
		return 18
	if (istype(W, /obj/item/stack/farming/seeds))
		return 10
	if (istype(W, /obj/item/stack/material/poppy) || istype(W, /obj/item/stack/material/tobacco_green) || istype(W, /obj/item/stack/material/tobacco) || istype(W, /obj/item/stack/material/coca) || istype(W, /obj/item/stack/material/cannabis_fresh) || istype(W, /obj/item/stack/material/cannabis))
		return 4
	if (istype(W, /obj/item/stack/material/flax) || istype(W, /obj/item/stack/material/hemp) || istype(W, /obj/item/stack/material/rettedfabric))
		return 4
	return 0

/// Runs the compost bin's composting cycle.
/obj/structure/compost/proc/compost()
	if (nitrary_mode)
		return
	if (!src)
		return
	if (!src.loc)
		return
	composting = TRUE
	if (current<1)
		spawn(rand(450,600))
			compost()
	else
		spawn(rand(800,1000))
			if (nitrary_mode)
				return
			visible_message("The composted material begins to degrade.")
			spawn(rand(800,1000))
				if (nitrary_mode)
					return
				current--
				new/obj/item/weapon/reagent_containers/food/snacks/poo/fertilizer(loc)
				compost()

/obj/structure/compost/initialize()
	. = ..()
	if (nitrary_mode)
		nitrary_last_tick = world.time
		processing_objects |= src
		return
	if (!composting)
		auto_load()
		composting = TRUE
		spawn(rand(25,100))
			compost()

/obj/structure/compost/after_load()
	. = ..()
	if (nitrary_mode)
		nitrary_last_tick = world.time
		processing_objects |= src
	else
		initialize()




////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
//////////////////////////PLANKAGE////////////////SAWMILLS//////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////////
/obj/structure/sawmill
	needs_world_init = TRUE
	name = "Primitive Saw Mill"
	desc = "A small saw mill. Insert sharpened flint as a blade, then use a log stack on it to keep cutting one plank per log until the stack runs out or you stop. The blade wears out."
	icon = 'icons/obj/plankage.dmi'
	icon_state = "primitive_sawmill"
	anchored = TRUE
	density = TRUE
	flammable = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/tmp/obj/item/stack/current_work = null // owned
	var/tmp/obj/item/stack/current_material = null
	var/tmp/mob/living/human/current_user = null
	var/tmp/work_time_amount = 0
	// The blade is consumed on installation; each use cuts one log.
	var/flint_blade_uses = 0
	var/tmp/primitive_busy = FALSE
	var/tmp/primitive_epoch = 0

/obj/structure/sawmill/large
	name = "Large Saw Mill"
	desc = "A large saw mill, used to cut logs into planks. This one produces 10 planks per log."
	icon = 'icons/obj/plankage_64.dmi'
	icon_state = "sawmill"
	bound_width = 64
	bound_height = 32

/obj/structure/sawmill/powered
	name = "Powered Saw Mill"
	desc = "A large powered saw mill, used to cut logs into planks. This one produces 12 planks per log."
	icon = 'icons/obj/plankage_64.dmi'
	bound_width = 64
	bound_height = 32
	icon_state = "sawmill_power"
	powerneeded = 1

// Only the primitive mill uses this blade. It cannot be removed and reinserted.
/// Returns TRUE when the sawmill is the primitive hand-cut kind.
/obj/structure/sawmill/proc/is_primitive_mill()
	return !istype(src, /obj/structure/sawmill/large) && !istype(src, /obj/structure/sawmill/powered)

/obj/structure/sawmill/persistence_runtime_var(key)
	return key == "primitive_busy" || key == "primitive_epoch" || ..()

/// Cancels any primitive sawmill work in progress.
/obj/structure/sawmill/proc/cancel_primitive_work()
	primitive_epoch++
	primitive_busy = FALSE
	mill_drawn()

/obj/structure/sawmill/wrench_action(mob/living/human/H)
	var/was_anchored = anchored
	. = ..()
	// A later re-anchor must not revive a cut started before unfastening.
	if (is_primitive_mill() && anchored != was_anchored)
		cancel_primitive_work()

/// Returns TRUE when H may work the primitive sawmill with item I.
/obj/structure/sawmill/proc/primitive_access(obj/item/I, mob/living/human/H)
	return !QDELETED(src) && !QDELETED(I) && !QDELETED(H) && !persistence_save_in_progress && !persistence_active_operation && !persistence_load_recovery_required && isturf(loc) && isturf(H.loc) && in_range(src, H) && I.loc == H && H.item_is_in_hands(I) && !H.incapacitated()

/// Installs a sharpened flint blade F into the primitive sawmill. Returns TRUE on success.
/obj/structure/sawmill/proc/install_flint(obj/item/weapon/flint/F, mob/living/human/H)
	if (primitive_busy || flint_blade_uses > 0 || !primitive_access(F, H) || !F.sharpened)
		to_chat(H, SPAN_WARNING("The mill needs an empty blade mount and sharpened flint held in your hand."))
		return FALSE
	if (!H.drop_from_inventory(F))
		return FALSE
	qdel(F)
	flint_blade_uses = 20 // Provisional balance: 20 logs per blade.
	inactive_blade_owner = H.persistence_owner_ckey
	to_chat(H, SPAN_NOTICE("You fit the sharpened flint blade into the saw mill."))
	return TRUE

// Like the stone crusher, keep cutting the held stack one log at a time until
// it runs out, the blade breaks, or the worker moves away or stops.
/// Cuts logs W into planks one by one for H until the blade or logs run out.
/obj/structure/sawmill/proc/cut_primitive_logs(obj/item/stack/material/wood/W, mob/living/human/H)
	var/cut = 0
	while (cut_primitive_log(W, H, cut > 0))
		cut++
		if (QDELETED(W) || W.amount < 1 || flint_blade_uses < 1)
			break
	if (cut > 1)
		to_chat(H, SPAN_NOTICE("You stop after cutting [cut] logs."))
	return cut

// continuing is set for the second and later logs of a loop: the loop ends
// quietly instead of repeating the refusal warning.
/// Cuts one log W into planks for H on the primitive sawmill. Returns TRUE when it was cut.
/obj/structure/sawmill/proc/cut_primitive_log(obj/item/stack/material/wood/W, mob/living/human/H, continuing = FALSE, datum/agent_character/inactive_slot/job)
	// The only defined log-to-plank material mapping is wood -> woodplank.
	// Refuse unknown material variants instead of silently changing their type.
	if (QDELETED(W) || W.default_type != "wood" || !W.material || W.material.name != "wood")
		if (!continuing)
			to_chat(H, SPAN_WARNING("This mill cannot process that kind of wood."))
		return FALSE
	if (primitive_busy || !anchored || flint_blade_uses < 1 || !(job ? job.can_cut_order(src, W) : primitive_access(W, H)) || !crafting_recipe_allowed(H, "[type]") || W.onfire || W.amount < 1 || !H.in_mood() || H.getStatCoeff("strength") <= 0)
		if (!continuing)
			to_chat(H, SPAN_WARNING("The mill must be anchored and idle, with a usable flint blade and a held log."))
		return FALSE
	primitive_busy = TRUE
	primitive_epoch++
	var/token = primitive_epoch
	var/generation = job?.queue_generation
	var/atom/mill_location = loc
	mill_drawn()
	if (!continuing)
		H.visible_message(SPAN_NOTICE("[H] starts cutting logs on [src]."))
	// Provisional balance: 20 ds at coefficient 1, versus the axe's 80 ds.
	var/completed = do_after(H, 20 / H.getStatCoeff("strength"), src, check_for_repeats = !job)
	if (QDELETED(src) || token != primitive_epoch)
		return FALSE
	if (completed && job)
		completed = job.verify_work_commit(generation)
		if (QDELETED(src) || token != primitive_epoch)
			return FALSE
	cancel_primitive_work()
	if (!completed || QDELETED(W) || loc != mill_location || !anchored || flint_blade_uses < 1 || !(job ? job.can_cut_order(src, W) : primitive_access(W, H)) || !crafting_recipe_allowed(H, "[type]") || W.onfire || W.amount < 1 || W.default_type != "wood" || !W.material || W.material.name != "wood")
		return FALSE
	var/wood_color = W.color
	var/wood_customcolor = W.customcolor
	var/wood_customcolor1 = W.customcolor1
	var/wood_customcolor2 = W.customcolor2
	var/wood_customname = W.customname
	// Material stacks' use() override discards its parent's return value.
	// Validate immediately before debit; omit H to avoid Production discounts.
	W.use(1)
	flint_blade_uses--
	if (job)
		job.store_cut_output(wood_color, wood_customcolor, wood_customcolor1, wood_customcolor2, wood_customname)
	else
		var/turf/site = get_turf(src)
		var/obj/item/stack/material/woodplank/P = new(site, 1, FALSE)
		P.color = wood_color
		P.customcolor = wood_customcolor
		P.customcolor1 = wood_customcolor1
		P.customcolor2 = wood_customcolor2
		P.customname = wood_customname
		// Looped cuts pile onto one matching plank stack instead of one stack per log.
		for (var/obj/item/stack/material/woodplank/existing in storey_contents(site, src))
			if (existing != P && !existing.onfire && existing.type == P.type && existing.amount < existing.max_amount && existing.color == P.color && existing.customcolor == P.customcolor && existing.customcolor1 == P.customcolor1 && existing.customcolor2 == P.customcolor2 && existing.customname == P.customname)
				P.merge(existing)
				break
		new /obj/item/stack/bark(site, 1)
	playsound(loc, 'sound/effects/woodfile.ogg', 100, TRUE)
	if (flint_blade_uses == 0)
		to_chat(H, SPAN_WARNING("The flint blade breaks. Fit another sharpened flint to continue."))
	else if (!continuing)
		to_chat(H, SPAN_NOTICE("You cut the log into a plank and collect its bark."))
	return TRUE

/// Returns TRUE when the sawmill has enough cable power, switching it on.
/obj/structure/sawmill/proc/check_power()
	if (!powersource || !powerneeded)
		return FALSE
	else
		if (draw_cable_power())
			if (!powered)
				powered = TRUE
			return TRUE
		else
			powered = FALSE
			return

/// Finishes the sawmill's current cut and produces its output.
/obj/structure/sawmill/proc/finish_work()
	check_power()
	if (current_work)
		current_user.visible_message(
			"<span class='notice'>You can see how [current_user.name] made [current_work.name] on \a [src.name].</span>",
			"<span class='notice'>You finish producing \the [current_work.name].</span>",
			"<span class='notice'>The sounds of \the [src.name] were gone.</span>")
		mill_drawn(FALSE)
		sawmill_sawdust(current_material) // particle_board.dm
		qdel(current_material)
		var/plank_amount = current_work.amount
		if (current_user.give_exp(list("crafting","dexterity"), list(67,33), work_time_amount) == -2)
			var/half = ceil(plank_amount / 2)
			var/reduced_amount = clamp(half + rand(1, half), half, plank_amount)
			if (reduced_amount < plank_amount)
				to_chat(current_user, "<span class='bad'>You produced [plank_amount - reduced_amount] less [current_work.name] due epic fail.</span>")
				plank_amount = reduced_amount
		var/turf/output_site = get_turf(current_user)
		var/stack_limit = current_work.max_amount
		for (var/remaining = plank_amount; remaining > 0; remaining -= stack_limit)
			var/obj/item/stack/pile = new current_work.type(output_site, min(remaining, stack_limit), FALSE)
			if (remaining != plank_amount || !current_user.put_in_active_hand(pile))
				pile.loft_item_settle(current_user)
		qdel(current_work)
		current_user.adjust_mood(-(work_time_amount*MOOD_LOSS_PER_DECISECOND_OF_MENTAL_WORK*0.67), "hard work")
		current_user.adjust_mood(-(work_time_amount*MOOD_LOSS_PER_DECISECOND_OF_PHYSICAL_WORK*0.33), "hard work")
		current_user.stats["stamina"][1] -= work_time_amount*STAMINA_LOSS_BASE_PER_DECISECOND_SDS_OF_WORK*0.33
	current_work = null
	current_material = null
	current_user = null
	work_time_amount = 0

/// Starts H cutting material W in the sawmill to make product P.
/obj/structure/sawmill/proc/produce(var/obj/item/stack/W, var/mob/living/human/H, var/obj/item/stack/P)
	if (!crafting_recipe_allowed(H, "[type]")) return
	check_power()
	if (!H.in_mood())
		return
	if(!anchored)
		to_chat(H, "<span class='warning'>\The [src] needs to be fixed in place before anything can be cut.</span>")
		return
	if(istype(src, /obj/structure/sawmill/powered) && powered == FALSE)
		to_chat(H, "<span class='warning'>\The [src] needs to be powered before anything can be cut.</span>")
		return
	if (current_work)
		to_chat(H, "<span class='warning'>\The [src.name] is busy, wait for the saw blade to finish cutting.</span>")
		return
	if (istype(src, /obj/structure/sawmill/large))
		current_work = new P(null, W.amount * 10, FALSE) //in fact for information purpose only we really need new object
		work_time_amount = round(0.1*(W.amount*8+47)) //The efficiency increases with the amount of material. For 1 material we get 20 deciseconds, for 50 material - 254 deciseconds.
	else if (istype(src, /obj/structure/sawmill/powered) && powered == TRUE)
		current_work = new P(null, W.amount * 12, FALSE) //in fact for information purpose only we really need new object
		work_time_amount = round(0.1*(W.amount*4+47)) //The efficiency increases with the amount of material. For 1 material we get 20 deciseconds, for 50 material - 254 deciseconds.
	else
		current_work = new P(null, W.amount * 4, FALSE) //in fact for information purpose only we really need new object
		work_time_amount = round(0.1*(W.amount*12+47)) //The efficiency increases with the amount of material. For 1 material we get 20 deciseconds, for 50 material - 254 deciseconds.
	current_material = W
	current_user = H
	mill_drawn()
	H.visible_message(
		"<span class='notice'>You can see how [H.name] began to cut [W.name] on \a [src.name].</span>",
		"<span class='notice'>You start to produce \the [current_work.name].</span>",
		"<span class='notice'>You hear someone begin to cut on \the [src.name].</span>")
	work_time_amount = work_time_amount*(0.67/H.getStatCoeff("crafting") + 0.33/H.getStatCoeff("dexterity"))
	work_time_amount = machine_work_time(src, work_time_amount)
	if (do_after(H, work_time_amount, src.loc))
		if (!crafting_recipe_allowed(H, "[type]"))
			qdel(current_work)
			current_work = null
			current_material = null
			current_user = null
			mill_drawn()
			return
		playsound(loc, 'sound/effects/woodfile.ogg', 100, TRUE)
		finish_work()
	else
		mill_drawn(FALSE)
		//20% - with no penalty, 30% - little mood decreasing, 25% - mood decreasing,
		//15% - to lose some material and mood decreasing, 10% to lose all material and great mood decreasing
		switch (rand(1,100)) //here are another algorithm because we don't know how much work was really done
			if (1 to 20) //20% with no penalty... almost
				H.visible_message(
					"<span class='notice'>You see how [H.name] pulls [W.name] out of [src.name], stopping work.</span>",
					"<span class='notice'>You safely pull \the [W.name] from \the [src.name], stopping work.</span>",
					"<span class='notice'>The sounds of \the [src.name] gone.</span>")
				if (prob(25)) //5% to lose or gain some skill
					if (prob(80)) //4% to lose
						H.emote("sigh")
						to_chat(H, "<span class='notice'>You've lost a bit of crafting skill.</span>")
						H.adaptStat("crafting", -1)
					else //1% to gain
						H.emote("giggle")
						to_chat(H, "<span class='notice'>You learned a little more about the craft.</span>")
						H.adaptStat("crafting", 1)
			if (21 to 50) //30% little mood decreasing
				H.visible_message(
					"<span class='notice'>You see how [H.name] sighs and pulls [W.name] out of [src.name], stopping work.</span>",
					"<span class='notice'>You pull \the [W.name] from \the [src.name], stopping work. You are a little upset.</span>",
					"<span class='notice'>You hear an irritated murmur. The sounds of \the [src.name] gone.</span>")
				H.adjust_mood(-(2), "interrupted work")
			if (51 to 75) //25% nervously
				H.visible_message(
					"<span class='notice'>You see how [H.name] nervously plucks [W.name] from \the [src.name], stopping work.</span>",
					"<span class='notice'>You nervously pluck \the [W.name] from \the [src.name], stopping work. You are a some upset.</span>",
					"<span class='notice'>The sounds of \the [src.name] gone.</span>")
				H.emote("sigh")
				H.adjust_mood(-(4), "interrupted work")
			if (76 to 90) //15% losing some material
				H.visible_message(
					"<span class='notice'>You see how [H.name] plucks [W.name] from \the [src.name], stopping work and losing some [W.name].</span>",
					"<span class='notice'>You pull \the [W.name] from \the [src.name], stopping work. You are upset.</span>",
					"<span class='notice'>The sounds of \the [src.name] gone.</span>")
				W.amount = round(W.amount/2 + W.amount/10*rand(1,10))
				to_chat(H, "<span class='bad'>You lose [current_work.amount - W.amount] [W.name]].</span>")
				H.emote("cry")
				H.adjust_mood(-(8), "interrupted work")
				if (prob(33)) //5% to lose or gain some skill
					if (prob(80)) //4% to gain
						to_chat(H, "<span class='notice'>You learned a little more about the craft.</span>")
						H.adaptStat("crafting", rand(1, clamp(current_work.amount-W.amount,1,5)))
					else //1% to lose
						to_chat(H, "<span class='notice'>You've lost a bit of crafting skill.</span>")
						H.adaptStat("crafting", -1)
			else //10% to lose all material
				H.visible_message(
					"<span class='notice'>You see how [H.name] plucks [W.name] from \the [src.name], stopping work and losing some [W.name].</span>",
					"<span class='notice'>You pull \the [W.name] from \the [src.name], stopping work. You are very upset.</span>",
					"<span class='notice'>The sounds of \the [src.name] gone.</span>")
				if (prob(50)) //5% to breakthrough
					if (prob(10)) //0.5% EUREKA!
						to_chat(H, "<span class='notice'>But...</span> <span class='good'>EUREKA!</span> <span class='notice'>You have learned several times more about the craft.</span>")
						H.adaptStat("crafting", current_work.amount*2) //20 times more than usual. EUREKA!
					else // 4.5% breakthrough
						to_chat(H, "<span class='notice'>But... You learned a little more about the craft.</span>")
						H.adaptStat("crafting", rand(1, clamp(current_work.amount-W.amount,1,20))) //In fact three times more.
				W.amount = 0
				qdel(W)
				H.emote("scream")
				H.adjust_mood(-(16), "interrupted work")
		qdel(current_work)
		current_work = null
		current_material = null
		current_user = null

/obj/structure/sawmill/attackby(var/obj/item/stack/W as obj, var/mob/living/human/H as mob, var/obj/item/I)
	if (is_primitive_mill() && istype(W, /obj/item/weapon/flint))
		install_flint(W, H)
		return
	if (is_primitive_mill() && istype(W, /obj/item/stack/material/wood))
		cut_primitive_logs(W, H)
		return
	check_power()
	if (istype(W, /obj/item/stack/material/wood))
		produce(W, H, /obj/item/stack/material/woodplank)
		return
	if (is_tool(W, TOOL_WRENCH))
		wrench_action(H)
		return
	if (is_tool(W, TOOL_HAMMER))
		hammer_action(H, W, 150, list("/obj/item/stack/material/wood"), list(6))
		return
	if (istype(W, /obj/item/stack/cable_coil))
		if (powersource)
			to_chat(H, "There's already a cable connected here! Split it further from the [src].")
			return
		var/obj/item/stack/cable_coil/CC = W
		SET_LAZY(powersource, CC.place_turf(get_turf(src), H, turn(get_dir(H,src),180)))
		if (!powersource)
			return
		powersource.connections += src
		var/opdir1 = 0
		var/opdir2 = 0
		if (powersource.tiledir == "horizontal")
			opdir1 = 4
			opdir2 = 8
		else if  (powersource.tiledir == "vertical")
			opdir1 = 1
			opdir2 = 2
		powersource.update_icon()

		if (opdir1 != 0 && opdir2 != 0)
			for(var/obj/structure/cable/NCOO in storey_contents(get_turf(get_step(powersource,opdir1)), src))
				if ((NCOO.tiledir == powersource.tiledir) && NCOO != powersource)
					if (!(powersource in NCOO.connections) && !list_cmp(powersource.connections, NCOO.connections))
						NCOO.connections += powersource
					if (!(NCOO in powersource.connections) && !list_cmp(powersource.connections, NCOO.connections))
						powersource.connections += NCOO
					to_chat(H, "You connect the two cables.")

			for(var/obj/structure/cable/NCOC in storey_contents(get_turf(get_step(powersource,opdir2)), src))
				if ((NCOC.tiledir == powersource.tiledir) && NCOC != powersource)
					if (!(powersource in NCOC.connections) && !list_cmp(powersource.connections, NCOC.connections))
						NCOC.connections += powersource
					if (!(NCOC in powersource.connections) && !list_cmp(powersource.connections, NCOC.connections))
						powersource.connections += NCOC
		to_chat(H, "You connect the cable to the [src].")
	else
		..()
	..(W, H)

/obj/structure/sawmill/initialize()
	. = ..()
	finish_work()

/obj/structure/sawmill/after_load()
	. = ..()
	if (is_primitive_mill())
		cancel_primitive_work()
	else
		finish_work()

/obj/structure/sawmill/before_save()
	. = ..()
	if (is_primitive_mill())
		cancel_primitive_work()
	else
		finish_work()

// Compost loading helpers (both input paths share credit and messaging).
/// Adds credit to the bin's compost level and tells H the item was composted.
/obj/structure/compost/proc/credit_compost(mob/living/human/H, item_name, credit)
	current += credit
	if (H)
		H.visible_message("<span class='warning'>[H] places \the [item_name] in \the [src], composting it.</span>",
			"<span class='notice'>You place \the [item_name] in \the [src], composting it.</span>")

/// Composts as much of stack S as fits in the bin, at units_per_compost units per credit.
/obj/structure/compost/proc/add_compost_stack(obj/item/stack/S, mob/living/human/H, units_per_compost)
	// DM round() floors. Only take whole stack units, without the crafting discount.
	var/units = min(S.amount, round(max(0, 10 - current) * units_per_compost + 0.00001))
	if (units <= 0)
		return
	var/item_name = S.name
	if (S.use(units))
		credit_compost(H, item_name, min(10 - current, units / units_per_compost))

// Large mills finish paid work at save time. Their sleeping callback must
// not finish any subsequent load that started after the save.
/obj/structure/mill/proc/schedule_large_mill_finish(automatic_batch)
	spawn(30+rand(1,30))
		if (!QDELETED(src) && batch_id == automatic_batch)
			finish_work()
