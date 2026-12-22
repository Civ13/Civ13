// Animals three tiles wide: the mammoth and the tyrannosaur.
//
// The body fills the left of the picture when it faces right and the right of it
// when it faces left, so bound_x follows the facing. The engine files such an
// animal under the tile where its bounds start and keeps its step offset at minus
// bound_x. A plain Move(tile) sets that offset to 0, which put the animal bound_x
// further east: it jumped three tiles a step heading east and went east when told
// to go west. Every move and turn below keeps the offset, so the tiles it stands
// on stay the same when it turns and shift by one when it steps.

/mob/living/simple_animal
	/// For an animal three tiles wide: its bound_x when it faces north or west. Null for all others.
	var/wide_bound_left = null

/// Puts the bounds under the body as it is drawn now, on the tiles it already stands on. The carcasses are drawn facing right.
/mob/living/simple_animal/proc/wide_body_stand()
	if (isnull(wide_bound_left))
		return
	bound_x = (stat == DEAD || dir == SOUTH || dir == EAST) ? 0 : wide_bound_left
	step_x = -bound_x
	step_y = -bound_y

/mob/living/simple_animal/hostile/mammoth/New()
	..()
	wide_body_stand()

/mob/living/simple_animal/hostile/mammoth/set_dir()
	. = ..()
	if (.)
		wide_body_stand()

/mob/living/simple_animal/hostile/mammoth/death()
	. = ..()
	if (!isDeleted(src))
		wide_body_stand()

/mob/living/simple_animal/hostile/dinosaur/trex/New()
	..()
	wide_body_stand()

/mob/living/simple_animal/hostile/dinosaur/trex/set_dir()
	. = ..()
	if (.)
		wide_body_stand()

/mob/living/simple_animal/hostile/dinosaur/trex/death()
	. = ..()
	if (!isDeleted(src))
		wide_body_stand()
