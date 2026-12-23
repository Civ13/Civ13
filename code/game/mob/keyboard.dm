/// Verb bound to the spacebar: toggles a controlled drone, or makes a human look into the distance.
/mob/verb/on_press_spacebar()

	set category = null
	if (usr == src && client)
		client.agent_human_input()
	if (ishuman(src) && !src.stat)
		var/mob/living/human/H = src
		if (H.using_drone)
			using_drone.toggle_state()
		else
			H.look_into_distance(src)
		return
	return FALSE

/// Hidden verb that attacks in the direction given by a keybind.
/client/verb/attack_direction()
	set name = "attack-direction"
	set hidden = TRUE
	agent_human_input()
	var/mob/living/current_mob = mob
	if (istype(current_mob))
		current_mob.attack_ahead()

/// Clicks on the first living body on the tile this one faces.
/mob/living/proc/attack_ahead()
	if (stat != CONSCIOUS)
		return
	for(var/mob/living/L in storey_contents(get_step(src, dir), src))
		if(L.stat != DEAD)
			ClickOn(L)
			return
