// ============================================================
// Deck lockers: stowage under a boat's deck boards
// ------------------------------------------------------------
// A small boat or a ship without a hold can still stow things below: a deck
// locker is a hatch in her deck over the space between her beams. It is a
// closet, so whatever is in it sails, saves and crosses the sea with her
// like a chest does (craft_cargo.dm, ship_crossing.dm), and players with the
// storage window open it without tipping it out (closet_storage.dm).
// Unlike a chest it lies flat in the deck: people walk over it, open or
// shut, and nobody can be shut inside. It has the cargo hatch's coaming over
// plain boards with one ring pull, and a shallow planked box when open
// (tests/sprites/create_vessel_openings.py).
// ============================================================

/obj/structure/closet/deck_locker
	name = "deck locker"
	desc = "A small hatch in a deck over a locker between the beams, for stowing gear below where it is out of the way. People walk over it."
	icon = 'icons/obj/vessel_openings.dmi'
	icon_state = "deck_locker"
	icon_closed = "deck_locker"
	icon_opened = "deck_locker_open"
	density = FALSE
	anchored = TRUE
	not_movable = TRUE
	wall_mounted = TRUE // never solid: walked over open or shut
	store_mobs = FALSE
	layer = TURF_LAYER + 0.2
	storage_capacity = 24
	open_sound = 'sound/effects/lever.ogg'
	close_sound = 'sound/effects/lever.ogg'

/obj/structure/closet/deck_locker/open()
	. = ..()
	density = FALSE

/obj/structure/closet/deck_locker/close()
	. = ..()
	density = FALSE
