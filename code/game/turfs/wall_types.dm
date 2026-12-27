/* Wall Types */
/* Generic & Mineral*/

/turf/wall/diamond/New(var/newloc)
	..(newloc,"diamond")
/turf/wall/gold/New(var/newloc)
	..(newloc,"gold")
/turf/wall/silver/New(var/newloc)
	..(newloc,"silver")
/turf/wall/iron/New(var/newloc)
	..(newloc,"iron")
/turf/wall/iron/low/New(var/newloc)
	..(newloc,"iron")
	opacity = FALSE

/* Building Material*/

/* Clay Walls*/
/turf/wall/brick
	name = "brick wall"
	desc = "It seems to be a brick wall."
	icon_state = "new_brick0"
	initial_material = "brick"
	explosion_resistance = 5
	hitsound = 'sound/weapons/genhit.ogg'
/turf/wall/brick/New(var/newloc)
	..(newloc,"brick")

/turf/wall/tiles
	name = "concrete wall"
	desc = "It seems to be a concrete wall."
	icon = 'icons/turf/walls.dmi'
	icon_state = "tiles0"
	initial_material = "concrete"
	explosion_resistance = 5
	hitsound = 'sound/weapons/genhit.ogg'
/turf/wall/tiles/New(var/newloc)
	..(newloc,"concrete")

/turf/wall/generic_wall
	name = "concrete wall"
	desc = "It seems to be a concrete wall."
	icon_state = "generic0"
	initial_material = "concrete"
	explosion_resistance = 5
	hitsound = 'sound/weapons/genhit.ogg'
turf/wall/generic_wall/New(var/newloc)
	..(newloc,"concrete")

/turf/wall/cement
	name = "concrete wall"
	desc = "It seems to be a concrete wall."
	icon_state = "cement_wall0"
	initial_material = "concrete"
	explosion_resistance = 5
	hitsound = 'sound/weapons/genhit.ogg'
/turf/wall/cement/New(var/newloc)
	..(newloc,"concrete")

/turf/wall/concrete_blocks
	name = "concrete wall"
	desc = "It seems to be a concrete wall."
	icon = 'icons/turf/walls.dmi'
	icon_state = "horizontal_concrete_blocks0"
	initial_material = "concrete"
	explosion_resistance = 5
	hitsound = 'sound/weapons/genhit.ogg'
/turf/wall/concrete_blocks/New(var/newloc)
	..(newloc,"concrete")
/turf/wall/concrete_blocks/vertical
	icon = 'icons/turf/walls.dmi'
	icon_state = "vertical_concrete_blocks0"
/turf/wall/concrete_blocks/vertical/New(var/newloc)
	..(newloc,"concrete")

/* Wood Walls*/
/turf/wall/wood
	name = "hardwood wall"
	desc = "It seems to be a hardwood wall."
	icon_state = "wood0"
	initial_material = "hardwood"
	explosion_resistance = 2
	hitsound = 'sound/effects/woodhit.ogg'
/turf/wall/wood/New(var/newloc)
	..(newloc,"hardwood")
/turf/wall/wood/low
	opacity = FALSE
/turf/wall/wood/low/New(var/newloc)
	..(newloc,"hardwood")
	opacity = FALSE
/turf/wall/wood/straw
	name = "straw wall"
	desc = "It seems to be a straw wall."
	initial_material = "straw"
/turf/wall/wood/straw/New(var/newloc)
	..(newloc,"straw")
/turf/wall/wood/soft
	name = "wood wall"
	desc = "It seems to be a wood wall."
	initial_material = "wood"
/turf/wall/wood/soft/New(var/newloc)
	..(newloc,"wood")
/turf/wall/abashiri
	icon = 'icons/turf/walls.dmi'
	icon_state = "abashiri0"
	mergewith = list(/obj/structure/window/classic/abashiri,/obj/structure/window_frame/abashiri,/turf/wall/abashiri,/obj/covers/wood_wall/abashiri)

/turf/wall/abashiri/update_icon()
	..()
	check_relatives(1,1)
/turf/wall/abashiri/New()
	..()
	check_relatives(1,1)
/turf/wall/abashiri/Destroy()
	check_relatives(0,1)
	..()
/turf/wall/abashiri/can_join_with(var/atom/W)
	if (istype(W,src))
		return TRUE
	for (var/i in mergewith)
		if (istype(W,i))
			return TRUE
/* Stone Walls */

/turf/wall/old_stone
	icon = 'icons/turf/walls.dmi'
	icon_state = "old_stone_wall"

/turf/wall/old_stone/New()
	return
/turf/wall/old_stone/update_icon()
	return
/turf/wall/sandstone
	name = "sandstone wall"
	desc = "It seems to be a sandstone wall."
	icon_state = "stone_block_wall0"
	initial_material = "sandstone"
	explosion_resistance = 5
	hitsound = 'sound/weapons/genhit.ogg'
/turf/wall/sandstone/New(var/newloc)
	..(newloc,"sandstone")
/turf/wall/stone
	name = "stone wall"
	desc = "It seems to be a stone wall."
	icon_state = "stone_block_wall0"
	initial_material = "stone"
	explosion_resistance = 5
	hitsound = 'sound/weapons/genhit.ogg'
/turf/wall/stone/New(var/newloc)
	..(newloc,"stone")
/turf/wall/stone/stonebrick
	name = "stone wall"
	desc = "It seems to be a stone wall."
	icon_state = "new_stonebrick0"
	initial_material = "stonebrick"
	explosion_resistance = 5
	hitsound = 'sound/weapons/genhit.ogg'
/turf/wall/stone/stonebrick/New(var/newloc)
	..(newloc,"stonebrick")
/turf/wall/fortress
	icon = 'icons/turf/walls.dmi'
	icon_state = "fortress_brickwall"
	flags = TURF_HAS_EDGES | SMOOTH_ONLY_WITH_ITSELF

/turf/wall/stone/marble
	name = "marble block wall"
	desc = "A marble block wall."
	icon_state = "marble_block_wall0"
	icon = 'icons/turf/walls.dmi'
	flags = TURF_HAS_EDGES | SMOOTH_ONLY_WITH_ITSELF
/turf/wall/stone/marble/New(var/newloc)
	..(newloc,"marble")
/turf/wall/indestructable
	icon = 'icons/turf/walls.dmi'
	icon_state = "black" // so we look better on the map
	layer=10
/turf/wall/indestructable/black
	color = "#000000"
	density = TRUE
	opacity = TRUE
	layer=10
/turf/wall/indestructable/New(var/newloc)
	icon_state = initial(icon_state)
	..(newloc,"indestructable")
/turf/wall/indestructable/ex_act(severity)
	return FALSE
/turf/wall/silvergold/New(var/newloc)
	..(newloc,"silver","gold")
