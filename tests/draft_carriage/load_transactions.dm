// Exercise the production completion step against changed load eligibility.
/proc/carriage_check_load_transactions(obj/structure/vehicle/carriage/C, mob/living/human/loader)
	// State changes during a timed load must not move refused cargo or passengers.
	var/mob/living/human/carriage_probe/passenger = carriage_person(C.x + 2, C.y + 1, "Waiting passenger")
	var/turf/passenger_origin = passenger.loc
	var/obj/structure/bed/chair/chair = new(passenger_origin)
	carriage_check(chair.buckle_mob(passenger), "the waiting passenger buckles into the adjacent chair")
	carriage_check(!C.complete_load(passenger, loader) && passenger.loc == passenger_origin && passenger.buckled == chair && chair.buckled_mob == passenger, "loading preserves a passenger's other seat")
	chair.unbuckle_mob()
	passenger.anchored = TRUE
	carriage_check(!C.complete_load(passenger, loader) && passenger.loc == passenger_origin, "loading leaves an anchored passenger in place")
	qdel(chair)
	qdel(passenger)
	var/list/extra_cargo = list()
	// Load through the same completion step for both arrivals, without a client wait.
	for (var/seat = 1 to C.seats.len)
		if (C.seats[seat])
			continue
		var/obj/structure/closet/crate/extra = new(locate(C.x + 2, C.y, C.z))
		extra_cargo += extra
		carriage_check(C.complete_load(extra, loader) && C.seats[seat] == extra, "cargo takes available seat [seat]")
	carriage_check(!C.free_seat(), "the first completions leave no free seat for waiting cargo")
	var/obj/structure/closet/crate/waiting = new(locate(C.x + 2, C.y, C.z))
	var/turf/cargo_origin = waiting.loc
	carriage_check(!C.complete_load(waiting, loader) && waiting.loc == cargo_origin && !(waiting in C.seats) && !waiting.anchored, "a full carriage leaves refused cargo at its origin")
	qdel(waiting)
	for (var/obj/structure/closet/crate/loaded in extra_cargo)
		C.let_off(loaded)
		qdel(loaded)

// The side load is cargo, not the existing hitch action at the rear wheels.
/proc/carriage_hitched_load_checks()
	var/obj/structure/vehicle/carriage/coach = new(locate(20, 20, 1))
	var/turf/cart_tile = locate(19, 20, 1)
	var/obj/structure/closet/crate/cart/wooden/cart = new(cart_tile)
	var/mob/living/simple_animal/horse/draft_horse = new(locate(19, 19, 1))
	var/mob/living/human/carriage_probe/loader = carriage_person(19, 21, "Cart loader")
	carriage_check(coach.Adjacent(loader) && coach.Adjacent(cart) && loader.Adjacent(cart) && cart.Adjacent(draft_horse), "the player can reach both the cart and the side of the carriage")
	draft_horse.MouseDrop_T(cart, loader)
	carriage_check(cart.hitched_to == draft_horse && draft_horse.hitched_cart == cart, "the normal hitch action attaches the cart to the horse")
	var/datum/agent_character/transcript = new
	transcript.body = loader
	agent_characters[loader] = transcript
	coach.MouseDrop_T(cart, loader)
	agent_characters -= loader
	var/heard_unhitch = FALSE
	for (var/list/message in transcript.messages)
		if (findtext(message["text"], "Unhitch") && findtext(message["text"], "before loading"))
			heard_unhitch = TRUE
	carriage_check(heard_unhitch, "the player is told to unhitch the cart before loading it")
	carriage_check(cart.loc == cart_tile && !(cart in coach.seats) && cart.hitched_to == draft_horse, "the side load leaves a hitched cart beside its horse")
	if (cart in coach.seats)
		coach.let_off(cart, cart_tile)
	carriage_check(!coach.complete_load(cart, loader) && cart.loc == cart_tile && !(cart in coach.seats), "a cart hitched during a load is also refused at completion")
	if (cart in coach.seats)
		coach.let_off(cart, cart_tile)
	cart.unhitch()
	coach.MouseDrop_T(cart, loader)
	carriage_check((cart in coach.seats) && cart.loc == coach.loc && !cart.hitched_to, "after unhitching, the normal side load takes the cart aboard")
