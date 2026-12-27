/mob/living/human/proc/togglerace(targetraceinput)
	to_chat(src, "<span> You start to change....</span>")
	spawn(4000)
		if (src && orc+goblin+ant+crab+wolfman+lizard+gorillaman<=0)
			switch(targetraceinput)
				if ("orc")
					orc = 1
				if ("goblin")
					goblin = 1
				if ("ant")
					ant = 1
				if ("crab")
					crab = 1
				if ("wolfman")
					wolfman = 1
				if ("lizard")
					lizard = 1
				if ("gorillaman")
					gorillaman = 1
				if ("droid")
					droid = 1
/mob/living/human/proc/checkrace()
	if(!orc && !goblin && !ant && !wolfman && !lizard && !gorillaman && !crab && !droid && can_mutate)
		return TRUE
	else
		return FALSE
/mob/living/human/rad_act()
	..()
	if (inducedSSD)
		return
	if (map && map.ID == MAP_LANDING_PARTY)
		return
	if(radiation >= 300 && checkrace()) //If you are super irradiated, and somehow still alive.
		if (prob(15))
			if (prob(15))
				to_chat(src, "<span> You feel yourself getting more muscular and angry!</span>")
			else
				to_chat(src, "<span> Your skin starts to turn a greenish hue!</span>")
			togglerace("orc")
			radiation -= radiation/8 //Reduce radiation a little.
		else if (prob(10))
			if (prob(10))
				to_chat(src, "<span> You feel yourself getting smaller and faster!</span>")
			else
				to_chat(src, "<span> Your skin starts to turn a greenish!</span>")
			togglerace("goblin")
			radiation -= radiation/8 //Reduce radiation a little.
		else if (prob(15))
			if (prob(50))
				to_chat(src, "<span> Your skin starts to get covered with an exoskeleton!</span>")
			else
				to_chat(src, "<span> You feel something sprout from your head!</span>")
			togglerace("ant")
			radiation -= radiation/8 //Reduce radiation a little.
		else if (prob(15))
			if (prob(50))
				to_chat(src, "<span> You start to grow a shell!</span>")
			else
				to_chat(src, "<span> Your hands turn into claws!</span>")
			togglerace("crab")
			radiation -= radiation/8 //Reduce radiation a little.
		else if (prob(10))
			if (prob(50))
				to_chat(src, "<span> You start to grow fur all over your body!</span>")
			else
				to_chat(src, "<span> You suddenly feel the urge to howl!</span>")
			togglerace("wolfman")
			radiation -= radiation/4 //Reduce radiation because you ain't resistant.
		else if (prob(10))
			if (prob(50))
				to_chat(src, "<span> Your skin starts to grow out scales!</span>")
			else
				to_chat(src, "<span> Your tongue becomes forked and long!</span>")
			togglerace("lizard")
			radiation -= radiation/4 //Reduce radiation because you ain't resistant.
		else if (prob(10))
			if (prob(50))
				to_chat(src, "<span> You feel yourself craving bananas!</span>")
			else
				to_chat(src, "<span> You notice dark fur spreading across your body!</span>")
			togglerace("gorillaman")
			radiation -= radiation/4 //Reduce radiation because you ain't resistant.
	if(radiation >= 350) //Corpse gotta be pretty bad tbh.
		if(stat == DEAD) //if dead.
			if(!istype(get_area(src), /area/caribbean/admin)) //To prevent people from mutating into zombies in the sleepzone.
				if (prob(30)) //decent chance.
					strip(loc, TRUE) //dump all carried and worn items on the ground, keeping organs with the body
					var/mob/living/simple_animal/hostile/human/zombie/playerzombie //make a var for the zombie
					playerzombie = new /mob/living/simple_animal/hostile/human/zombie/ //make a zombie!
					//transferring vars.
					playerzombie.loc = loc
					playerzombie.name = real_name
					playerzombie.desc = "A zombie... looks like they were once someone."
					playerzombie.harm_intent_damage = 14 * getStatCoeff("strength")
					playerzombie.melee_damage_lower = 8 * getStatCoeff("strength")
					playerzombie.melee_damage_upper = 14 * getStatCoeff("strength")
					playerzombie.move_to_delay = 12 / getStatCoeff("dexterity")
					playerzombie.maxHealth = maxHealth //set health
					playerzombie.health = maxHealth //heal
					if(prob(1))
						playerzombie.desc = "A zombie... looks like it still remembers its faction."
						playerzombie.faction = faction
					qdel(src) //bye bye old body!
	return