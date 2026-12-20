// Art of the Deal concealment (Val, 2026-12-19): as in Sub Rosa, a payment is only
// what it looks like once someone opens it. Combination briefcases hide what they
// carry until unlocked, and counterfeit bills pass for real ones until checked.

/////////////////// COMBINATION BRIEFCASE ///////////////////

/obj/item/weapon/storage/briefcase/combination
	name = "combination briefcase"
	desc = "A hard briefcase with a three-digit combination lock."
	/// The combination, or null until its owner sets one.
	var/combination = null
	/// While locked, nobody can see inside, take anything out or put anything in.
	var/locked = FALSE

/obj/item/weapon/storage/briefcase/combination/storage_contents_accessible()
	return !locked

/obj/item/weapon/storage/briefcase/combination/examine(mob/user)
	..()
	to_chat(user, locked ? "It is locked." : "It is unlocked.")

/obj/item/weapon/storage/briefcase/combination/attack_self(mob/user)
	if (locked)
		to_chat(user, SPAN_WARNING("\The [src] is locked."))
		return
	return ..()

/obj/item/weapon/storage/briefcase/combination/secondary_attack_self(mob/living/human/user)
	if (!istype(user) || user.stat || user.restrained())
		return
	if (!locked)
		if (isnull(combination))
			var/chosen = WWinput(user, "Choose a three-digit combination (000-999).", "Set Combination", 0, "num")
			if (!isnum(chosen) || user.get_active_hand() != src)
				return
			combination = clamp(round(chosen), 0, 999)
			to_chat(user, SPAN_NOTICE("You set the combination to [num2text(combination, 3)]."))
		close_all()
		locked = TRUE
		playsound(get_turf(src), 'sound/machines/click.ogg', 50, TRUE)
		to_chat(user, SPAN_NOTICE("You lock \the [src]."))
		return
	var/guess = WWinput(user, "Enter the combination.", "Unlock", 0, "num")
	if (!isnum(guess) || user.get_active_hand() != src || !locked)
		return
	if (round(guess) != combination)
		to_chat(user, SPAN_WARNING("The lock doesn't open."))
		return
	locked = FALSE
	playsound(get_turf(src), 'sound/machines/click.ogg', 50, TRUE)
	to_chat(user, SPAN_NOTICE("You unlock \the [src]."))

/obj/item/weapon/storage/briefcase/combination/ceo/New()
	..()
	new /obj/item/weapon/pen/counterfeit_detector(src)

/////////////////// COUNTERFEIT BILLS ///////////////////

/// Bills that look like five dollar notes and are worth nothing to any machine, safe or bank.
/obj/item/stack/money/dollar/counterfeit

/obj/item/stack/money/dollar/counterfeit/New()
	..()
	value = 0.01

/// Returns TRUE when a money stack is counterfeit.
/proc/is_counterfeit_money(obj/item/stack/money/M)
	return istype(M, /obj/item/stack/money/dollar/counterfeit)

/obj/item/weapon/pen/counterfeit_detector
	name = "counterfeit detector pen"
	desc = "Its iodine ink stays pale on real bank notes and turns dark on fakes. Use it on bills to check them."

/obj/item/weapon/pen/counterfeit_detector/afterattack(atom/target, mob/user, proximity_flag, params)
	if (!proximity_flag || !istype(target, /obj/item/stack/money))
		return ..()
	if (is_counterfeit_money(target))
		to_chat(user, SPAN_WARNING("The ink turns dark: these bills are counterfeit."))
	else
		to_chat(user, SPAN_NOTICE("The ink stays pale: these bills are real."))
