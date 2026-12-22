// The listener, the creature of the Backrooms: an echofiend's hunting by sound
// in a body of its own. Art: tests/sprites/create_listener.py. The sheet's
// second "listener" state is the walk, which plays while it moves.
/mob/living/simple_animal/hostile/echofiend/listener
	name = "listener"
	desc = "It is far too tall, and its head is covered in the same paper as the walls. It has no eyes. It turns towards every sound."
	icon = 'icons/mob/monsters/listener.dmi'
	icon_state = "listener"
	icon_living = "listener"
	icon_dead = "listener_dead"
	icon_gib = "listener_dead"
	pixel_x = -8 // a 48-wide frame, centred on its tile
	flying = FALSE
	attack_verb = "tears at"

/mob/living/simple_animal/hostile/echofiend/listener/AttackingTarget()
	if (target_mob && Adjacent(target_mob) && !storey_out_of_reach(src, target_mob))
		set_dir(get_dir(src, target_mob))
		flick("listener_attack", src)
	return ..()
