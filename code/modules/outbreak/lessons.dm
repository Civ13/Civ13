// The county's own lessons, after the basics every newcomer is shown
// (client/player_tutorial.dm): one house, one of the dead, one noise. They are
// done on the player's real character, in the house they start in. The deeds
// themselves report back: ground_open(), the death of a walker and noise().

/obj/map_metadata/nomads/outbreak/tutorial_lessons()
	return list("dead_house", "dead_one", "dead_noise")

/// A scenario has a clock running: nobody is taught there.
/obj/map_metadata/nomads/outbreak/scenario/tutorial_lessons()
	return null

/obj/map_metadata/nomads/outbreak/tutorial_lesson_text(id, brief)
	switch (id)
		if ("dead_house")
			if (brief)
				return "Search the house: open a cupboard, a fridge or a wardrobe."
			return "Food, tools and clothes are in the cupboards of ordinary houses. Click a <b>cupboard, fridge or wardrobe</b> to open it and take what you need. Close doors behind you: the dead have to break them down. A house can become your <b>safehouse</b> from the Safehouse display (IC tab)."
		if ("dead_one")
			if (brief)
				return "Kill one of the dead: shove it over (Disarm, 2), then stamp on it (Harm, 4)."
			return "One of the dead is coming your way. On <b>Disarm</b> (press 2) click it to shove it over, then on <b>Harm</b> (press 4) stamp on it until it stops moving. A weapon is quicker, and a blow from behind before it notices you does far more. Don't let it bite you, and walk away from two or more. One that can't see you soon loses you."
		if ("dead_noise")
			if (brief)
				return "Make a noise: press T and say something ending in an exclamation mark."
			return "The dead come to noise. Press <b>T</b> and say something ending in <b>!</b> to shout. Shots, car engines, alarms and breaking glass carry much further. Then lower your <b>stance</b> on the HUD to crouch and creep away: they go to where the noise was, not to where you are now."

/// The lesson on the dead needs one of them.
/obj/map_metadata/nomads/outbreak/tutorial_lesson_begun(id, mob/living/human/H)
	if (id == "dead_one" && H)
		outbreak()?.dead.bring_one(H)
