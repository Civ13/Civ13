//Going here till I find a better place for it.

/// Tries to dodge an incoming attack when the defense intent is dodge. Returns TRUE if it dodged.
/mob/living/proc/attempt_dodge() //Handle parry is an object proc and it's, its own thing.
	if((defense_intent == I_DODGE) && !lying) //Todo, make use of the check_shield_arc proc to make sure you can't dodge from behind.
		if (ishuman(src))
			var/mob/living/human/H_user = src
			var/prob1 = min(25 * H_user.getStatCoeff("dexterity"), 75)
			if (H_user.tactic == "defend")
				prob1 *= 1.2
			// The ordinary dodge is free. Extra footwork buys one bounded attempt.
			if (H_user.stamina_weight("Footwork") == "Push" && H_user.exert_stamina("Footwork", 4))
				prob1 = min(95, prob1 + 20)
			if(prob(prob1))
				do_dodge()
				return TRUE
		else
			return FALSE

/// Makes this mob step in a random direction to dodge, with a sound.
/mob/living/proc/do_dodge()
	var/lol = pick(cardinal) //get a direction.
	playsound(loc, 'sound/weapons/punchmiss.ogg', 80, 1) //play a sound
	step(src,lol) //move them
	var/mob/living/human/H = src
	H.adaptStat("dexterity", 2)
	visible_message("<font color='yellow'><big><b>[src.name] dodges out of the way!</b></big></font>") //send a message
	//be on our way