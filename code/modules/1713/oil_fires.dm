/obj/structure/oil_spring
	needs_world_init = TRUE
	name = "petroleum spring"
	desc = "A hole on the ground where petroleum reaches the surface. Sticky!"
	icon = 'icons/obj/watercloset.dmi'
	icon_state = "oil_spring1"
	anchored = TRUE
	var/counter = 1
	var/timeout = 0
	var/tmp/refill_pending = FALSE
	var/claims_field = TRUE // a spring players already used keeps a thin field (land_oil_fields.dm)
	flammable = TRUE
	not_movable = TRUE
	not_disassemblable = TRUE

// TRUE when the oil field under this spring still holds oil
// (continent_resources.dm, land_oil_fields.dm). A spring over a spent field
// runs dry until a field forms in its cell again. Nothing is judged while a
// save or load is under way.
/// Returns TRUE when the oil spring sits over a live oil field and can flow.
/obj/structure/oil_spring/proc/flows()
	if (persistence_admission_blocked())
		return TRUE
	if (claims_field && land_oil_enabled())
		land_oil_claim_spring(get_turf(src))
	if (continent_land_oil_at(get_turf(src)))
		return TRUE
	if (counter > 0)
		counter = 0
		update_icon()
	return FALSE

/obj/structure/oil_spring/initialize()
	. = ..()
	flows()

/obj/structure/oil_spring/examine(mob/user, distance = -1)
	. = ..()
	if (!flows())
		to_chat(user, SPAN_NOTICE("It has run dry: the oil field under it is spent. [continent_land_oil_text()]"))

/obj/structure/oil_spring/attackby(obj/item/O as obj, mob/living/user as mob)
	if (!flows())
		to_chat(user, SPAN_WARNING("\The [src] has run dry: the oil field under it is spent. [continent_land_oil_text()]"))
		return
	if (counter <= 0)
		to_chat(user, "<span class='warning'>\The [src] is dry!</span>")
		if (counter < 0)
			counter = 0
		refill() // a field that formed again here starts it filling
		return

	if (istype(O, /obj/item/weapon/reagent_containers))
		var/obj/item/weapon/reagent_containers/RG = O
		if (!istype(RG) || !RG.is_open_container() || !RG.reagents)
			return
		if (RG.reagents.total_volume >= RG.volume)
			to_chat(user, "<span class='warning'>\The [RG] is full.</span>")
			return
		if (do_after(user, 15, src, check_for_repeats = FALSE))
			var/free = RG.volume - RG.reagents.total_volume
			if (free <= 0 || !RG.is_open_container())
				to_chat(user, "<span class='warning'>\The [RG] has no room.</span>")
				return
			if (counter > 0)
				var/take = min(free, 10)
				if (land_oil_enabled())
					take = land_oil_draw(get_turf(src), take) // land_oil_fields.dm
				if (take <= 0)
					to_chat(user, SPAN_WARNING("\The [src] gives no more oil: the field under it is spent."))
					return
				RG.reagents.add_reagent("petroleum", take)
				user.visible_message("<span class='notice'>[user] fills \the [RG] using \the [src].</span>", "<span class='notice'>You fill \the [RG] using \the [src].</span>")
				playsound(loc, 'sound/effects/watersplash.ogg', 100, TRUE)
				user.setClickCooldown(20)
				counter--
				update_icon()
				timeout = world.time + 600
				refill()
				return

	else if (istype(O, /obj/item/flashlight/torch))
		var/obj/item/flashlight/torch/OO = O
		if (counter > 0 && OO.on)
			user.visible_message("<span class = 'red'>[user.name] sets \the [src] on fire!</span>", "<span class = 'red'>You set \the [src] on fire!</span>")
			counter = 0
			timeout = world.time + 1800
			refill()
			oil_explode()
			update_icon()
			qdel(O)
			return

/obj/structure/oil_spring/update_icon()
	..()
	if (counter > 0)
		icon_state = "oil_spring1"
	else
		icon_state = "oil_spring0"

/// Refills the oil spring's supply over time when it is flowing.
/obj/structure/oil_spring/proc/refill()
	if (refill_pending || !isturf(loc) || !flows())
		return
	if (world.time >= timeout)
		if (counter < 1)
			counter++
			update_icon()
			return
	else
		refill_pending = TRUE
		spawn(50)
			refill_pending = FALSE
			if (isturf(loc))
				refill()

/obj/structure/oil_spring/get_saved_vars()
	var/list/saved = ..()
	saved -= list("refill_pending", "timeout")
	return saved

/obj/structure/oil_spring/after_load()
	. = ..()
	refill_pending = FALSE
	if (counter < 1)
		timeout = world.time + 600
		refill()

/// Makes the oil spring explode, burning nearby mobs and spawning fire.
/obj/structure/oil_spring/proc/oil_explode()
	playsound(loc, 'sound/effects/Explosion2.ogg', 100, FALSE, 12)
	for (var/mob/living/LS1 in locate(x,y,z)) // any storey: fire_reaches() checks the storey
		if (!fire_reaches(LS1))
			continue
		LS1.adjustBurnLoss(35)
		LS1.fire_stacks += rand(8,10)
		LS1.IgniteMob()
	new/obj/effect/fire(locate(x,y,z))

	for (var/mob/living/LS2 in locate(x-1,y,z)) // any storey: fire_reaches() checks the storey
		if (!fire_reaches(LS2))
			continue
		LS2.adjustBurnLoss(35)
		LS2.fire_stacks += rand(5,7)
		LS2.IgniteMob()
	new/obj/effect/fire(locate(x-1,y,z))

	for (var/mob/living/LS3 in locate(x+1,y,z)) // any storey: fire_reaches() checks the storey
		if (!fire_reaches(LS3))
			continue
		LS3.adjustBurnLoss(35)
		LS3.fire_stacks += rand(5,7)
		LS3.IgniteMob()
	new/obj/effect/fire(locate(x+1,y,z))

	for (var/mob/living/LS21 in locate(x,y+1,z)) // any storey: fire_reaches() checks the storey
		if (!fire_reaches(LS21))
			continue
		LS21.adjustBurnLoss(35)
		LS21.fire_stacks += rand(8,10)
		LS21.IgniteMob()
	new/obj/effect/fire(locate(x,y+1,z))

	for (var/mob/living/LS22 in locate(x-1,y+1,z)) // any storey: fire_reaches() checks the storey
		if (!fire_reaches(LS22))
			continue
		LS22.adjustBurnLoss(35)
		LS22.fire_stacks += rand(5,7)
		LS22.IgniteMob()
	new/obj/effect/fire(locate(x-1,y+1,z))

	for (var/mob/living/LS23 in locate(x+1,y+1,z)) // any storey: fire_reaches() checks the storey
		if (!fire_reaches(LS23))
			continue
		LS23.adjustBurnLoss(35)
		LS23.fire_stacks += rand(5,7)
		LS23.IgniteMob()
	new/obj/effect/fire(locate(x+1,y+1,z))

	for (var/mob/living/LS31 in locate(x,y-1,z)) // any storey: fire_reaches() checks the storey
		if (!fire_reaches(LS31))
			continue
		LS31.adjustBurnLoss(35)
		LS31.fire_stacks += rand(8,10)
		LS31.IgniteMob()
	new/obj/effect/fire(locate(x,y-1,z))

	for (var/mob/living/LS32 in locate(x-1,y-1,z)) // any storey: fire_reaches() checks the storey
		if (!fire_reaches(LS32))
			continue
		LS32.adjustBurnLoss(35)
		LS32.fire_stacks += rand(5,7)
		LS32.IgniteMob()
	new/obj/effect/fire(locate(x-1,y-1,z))

	for (var/mob/living/LS33 in locate(x+1,y-1,z)) // any storey: fire_reaches() checks the storey
		if (!fire_reaches(LS33))
			continue
		LS33.adjustBurnLoss(35)
		LS33.fire_stacks += rand(5,7)
		LS33.IgniteMob()
	new/obj/effect/fire(locate(x+1,y-1,z))
	return


// Fire has no durable continuation codec. Save/import requires quiescence of
// these actual callback rows, including an executing or failed row whose fire
// was retired. Retirement makes pending rows inert before removing the guard.
var/global/list/nomads_fire_callbacks = list()
/datum/nomads_fire_callback
	should_save = FALSE
	var/obj/effect/fire/owner
	var/running = FALSE
	var/cancelled = FALSE
	var/failed = FALSE
/datum/nomads_fire_callback/New(obj/effect/fire/target)
	owner = target
	nomads_fire_callbacks[src] = TRUE
	owner.nomads_pending_callbacks[src] = TRUE
/datum/nomads_fire_callback/proc/complete()
	if(failed) return
	nomads_fire_callbacks -= src
	if(owner) owner.nomads_pending_callbacks -= src
	owner = null
/datum/nomads_fire_callback/proc/cancel()
	cancelled = TRUE
	if(!running && !failed) complete()
/datum/nomads_fire_callback/proc/schedule(delay, method, list/arguments)
	spawn(delay) invoke(method, arguments)
/datum/nomads_fire_callback/proc/invoke(method, list/arguments)
	if(failed) return
	while(!cancelled && owner && !isDeleted(owner) && persistence_save_in_progress && map && map.uses_durable_metadata())
		sleep(1)
	if(cancelled || !owner || isDeleted(owner))
		complete()
		return
	running = TRUE
	try
		call(owner, method)(arglist(arguments))
	catch(var/exception/E)
		running = FALSE
		failed = TRUE
		if(map && map.uses_durable_metadata()) map.durable_nomads_fail("fire callback failure")
		log_debug("Fire callback [method] requires recovery: [E]")
		return // Retain the failed row after retirement; do not admit a partial save.
	running = FALSE
	complete()

/obj/effect/fire
	name = "fire"
	icon = 'icons/effects/effects.dmi'
	icon_state = "burning_fire2"
	layer = TURF_LAYER+2.2
	anchored = TRUE
	density = FALSE
	var/timer = 180
	var/runonce = FALSE
	var/tmp/list/nomads_pending_callbacks = list()
// storey: the storey of its tile the fire burns on (fire_storeys.dm). Leave it
// out and the fire burns where whoever lit it stands; fire that spreads by
// itself passes its own storey.
/obj/effect/fire/New(newloc, storey = null)
	var/datum/nomads_fire_callback/construction = new(src)
	construction.running = TRUE
	try
		..()
		icon = 'icons/effects/effects.dmi'
		icon_state = "burning_fire2"
		alpha = 230
		// Up on a storey or down in a cellar: seen and felt there only.
		if (length(loft_pieces))
			fire_take_storey(storey)
		if (!isDeleted(src) && loc)
			fire_defer(30, "fire_start_burning")
			set_light(3)
			light_color = "#FF9900"
			fire_defer(timer, "fire_expire")
	catch(var/exception/E)
		construction.failed = TRUE
		construction.running = FALSE
		if(map && map.uses_durable_metadata()) map.durable_nomads_fail("fire construction failure")
		throw E
	construction.running = FALSE
	construction.complete()
/obj/effect/fire/persistence_runtime_var(key)
	return key == "nomads_pending_callbacks" || ..()
/obj/effect/fire/get_saved_vars()
	if(map && map.uses_durable_metadata()) throw EXCEPTION("Fire requires quiescence before durable export")
	return ..()
/obj/effect/fire/Destroy()
	for(var/datum/nomads_fire_callback/C in nomads_pending_callbacks.Copy()) C.cancel()
	return ..()
/// Schedules the named method on this fire after delay with the given arguments.
/obj/effect/fire/proc/fire_defer(delay, method, list/arguments = list())
	if(isDeleted(src) || !loc) return
	var/datum/nomads_fire_callback/C = new(src)
	C.schedule(delay, method, arguments)
/// Begins the fire's burning pass once.
/obj/effect/fire/proc/fire_start_burning()
	if(!runonce)
		burningproc_work()
		runonce = TRUE
/// Turns off the fire's light and deletes it.
/obj/effect/fire/proc/fire_expire()
	set_light(0)
	qdel(src)
/// Deletes the blood cleanable O if it exists.
/obj/effect/fire/proc/fire_blood_cleanup(obj/effect/decal/cleanable/blood/O)
	if(O) qdel(O)

// Water thrown on the fire: the odds scale with the amount (firefighting_water.dm).
/obj/effect/fire/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (istype(W, /obj/item/weapon/reagent_containers))
		return douse_fire_with_container(src, W, user)

/// Schedules the fire's burning work through a callback.
/obj/effect/fire/proc/burningproc()
	if(isDeleted(src) || !loc) return
	var/datum/nomads_fire_callback/C = new(src)
	C.invoke("burningproc_work", list())
// A tile fire burns on one storey of its tile, the ground unless it was lit
// on another (fire_storeys.dm): the floorboards of a loft keep a fire below
// from the people and things up there, and a fire up there from the room
// below. Free while the world has no loft pieces.
/// Returns TRUE when fire F (a ground fire when null) on A's tile reaches A.
/proc/fire_reaches(atom/A, obj/effect/fire/F = null)
	if (!length(loft_pieces))
		return TRUE
	var/level = F ? F.storey_fitting : 0
	// The roof burns from the top storey of its tile only.
	if (istype(A, /obj/roof))
		return storey_fire_under_roof(get_turf(A), level)
	// The floors and walls of a storey have no burning state yet.
	if (level && istype(A, /obj/structure/loft))
		return FALSE
	return storey_of(A) == level

// Fire spreads onto a tile unless a shut, rated fire door stands there. It
// spreads on the ground unless storey says otherwise.
/proc/fire_spread_to(T, storey = 0)
	var/turf/target = get_turf(T)
	if (!target || fire_blocked_at(target, storey))
		return null
	return new/obj/effect/fire(target, storey)

/// Adjusts fire spread probability from origin_t to target_t for the local wind vector (east, north in m/s).
/proc/fire_wind_spread_prob(base_prob, turf/origin_t, turf/target_t, wind_x, wind_y)
	if (!origin_t || !target_t)
		return base_prob
	var/speed = sqrt(wind_x * wind_x + wind_y * wind_y)
	if (speed < 1)
		return base_prob
	var/dx = target_t.x - origin_t.x
	var/dy = target_t.y - origin_t.y
	var/dist = sqrt(dx * dx + dy * dy)
	if (!dist)
		return base_prob
	// Cosine of angle between spread step and downwind vector: +1 downwind, 0 crosswind, -1 upwind.
	var/align = (dx * wind_x + dy * wind_y) / (dist * speed)
	var/strength = clamp((speed - 1) / 11, 0, 1)
	var/factor = 1
	if (align > 0)
		factor = 1 + align * strength * 1.2
	else if (align < 0)
		factor = 1 + align * strength * 0.75
	return clamp(round(base_prob * factor, 0.1), 1, 95)

/// Performs the fire's burning work. Overridden by fire subtypes.
/obj/effect/fire/proc/burningproc_work()
//this tile
	// The storey of its tile this fire burns on: 0 the ground (fire_storeys.dm).
	var/level = storey_fitting
	if (level && !storey_fire_floor(get_turf(src), level))
		// Its floor is gone from under it.
		qdel(src)
		return
	if (!level && prob(3))
		// A passing puff to look at. What hides the view is the smoke that builds up indoors (fire_smoke.dm).
		var/obj/effect/effect/smoke/puff = new(loc)
		puff.set_opacity(FALSE)
		// It was made opaque, which marked the tile as blocking light; clear that mark with it.
		var/turf/under = puff.loc
		if (istype(under))
			under.recalc_atom_opacity()
	var/area/A = get_area(get_turf(src))
	if (!A)
		return
	var/falling = weather_at(src)
	var/precip = (falling == WEATHER_WET || falling == WEATHER_EXTREME) ? weather_precip_at(src) : ""
	if (falling == WEATHER_WET && precip)
		if (rain_soaks_ground(A))
			if (prob(30))
				qdel(src)
	if (falling == WEATHER_EXTREME && precip)
		qdel(src)
	if(isDeleted(src) || !loc) return
	// Floodwater puts it out (flood_effects.dm).
	if (flood_douses(src))
		qdel(src)
		return

	for (var/mob/living/L in storey_contents(src.loc, src))
		if (!fire_reaches(L, src))
			continue
		L.adjustBurnLoss(rand(20, 40))
		if (prob(40))
			L.fire_stacks += rand(1,2)
		L.IgniteMob()

	for (var/obj/effect/decal/cleanable/blood/O in src.loc)
		if (storey_fire_decal_level(O) == level)
			fire_defer(50, "fire_blood_cleanup", list(O))

	for (var/obj/OB in src.loc)
		if (prob(35) && !istype(OB, /obj/effect/decal/cleanable/blood) && OB.flammable && fire_reaches(OB, src))
			OB.fire_act(1200)

	for (var/obj/effect/fire/OTH in src.loc)
		if (OTH != src && OTH.storey_fitting == level)
			qdel(OTH)

	for (var/obj/structure/oil_spring/OS in src.loc)
		if (level)
			break
		if (OS.counter > 0)
			OS.oil_explode()
			OS.counter = 0
			OS.timeout = world.time + 1800
			OS.update_icon()
			OS.refill()

	// Fusible links melt and rated fire doors spend their minutes (fire_doors.dm).
	fire_nearby_doors(src)
	// The fire fills its room with smoke (fire_smoke.dm). Smoke is kept on the
	// ground storey, so a fire on another storey makes none yet.
	if (!level)
		add_fire_smoke(get_turf(src), 2)

	// Along the boards of its storey, and up through the boards over it (fire_storeys.dm).
	storey_fire_spread()
	if (level)
		// The ground under a storey does not burn with it.
		for (var/obj/effect/decal/cleanable/blood/OL in orange(1, src))
			if (storey_fire_decal_level(OL) != level)
				continue
			if (istype(OL, /obj/effect/decal/cleanable/blood/oil) || (istype(OL, /obj/effect/decal/cleanable/blood/tracks) && OL.color == "#030303"))
				if (prob(35) && storey_fire_floor(get_turf(OL), level))
					fire_spread_to(OL.loc, level)
		fire_defer(50, "burningproc_work")
		return

//burn floors
	if (istype(get_turf(src), /turf/floor/grass))
		var/turf/T = get_turf(src)
		T.ChangeTurf(/turf/floor/dirt/burned)
		forage_note_burn(get_turf(src)) // wild_forage.dm: fire morels come up here later
	else if (istype(get_turf(src), /turf/floor/wood))
		var/turf/T = get_turf(src)
		T.ChangeTurf(/turf/floor/wood_broken)

//bordering tiles
	var/turf/here = get_turf(src)
	var/wind_x = 0
	var/wind_y = 0
	var/moisture_factor = 1
	if (here && A.location == AREA_OUTSIDE && !door_turf_indoors(here))
		var/list/wind = weather_wind_vector_at(here)
		if (islist(wind) && wind.len >= 2)
			wind_x = wind[1]
			wind_y = wind[2]
		var/soil_moisture = clamp(weather_soil_moisture_at(here), 0, 1)
		moisture_factor = 1 - 0.65 * soil_moisture

	for (var/obj/effect/decal/cleanable/blood/OL in orange(1, src))
		if (storey_fire_decal_level(OL))
			continue // spilt on another storey
		if (istype(OL, /obj/effect/decal/cleanable/blood/oil))
			if (prob(fire_wind_spread_prob(35, here, get_turf(OL), wind_x, wind_y) * moisture_factor))
				fire_spread_to(OL.loc)
		if (istype(OL, /obj/effect/decal/cleanable/blood/tracks) && OL.color == "#030303")
			if (prob(fire_wind_spread_prob(35, here, get_turf(OL), wind_x, wind_y) * moisture_factor))
				fire_spread_to(OL.loc)

	for (var/turf/floor/grass/GR in orange(1, src))
		var/blocked = 0
		for (var/obj/covers/CV in GR)
			if (CV.flammable == 0)
				blocked = 1
		for (var/obj/structure/vehicleparts/frame/F in GR)
			var/found = FALSE
			for (var/obj/structure/vehicleparts/frame/F2 in src.loc)
				found = TRUE
			if (!found)
				blocked = 1
		if (prob(fire_wind_spread_prob(10, here, GR, wind_x, wind_y) * moisture_factor) && !blocked)
			fire_spread_to(GR)

	for (var/turf/floor/wood/WF in orange(1, src))
		if (prob(fire_wind_spread_prob(21, here, WF, wind_x, wind_y) * moisture_factor))
			fire_spread_to(WF)
	for (var/obj/covers/repairedfloor/RF in orange(1, src))
		if (prob(fire_wind_spread_prob(12, here, get_turf(RF), wind_x, wind_y) * moisture_factor))
			fire_spread_to(RF)

//remove duplicates
	for (var/obj/effect/fire/OTH in src.loc)
		if (OTH != src && OTH.storey_fitting == level)
			qdel(OTH)
	fire_defer(50, "burningproc_work")
	return

/obj/effect/decal/cleanable/blood/oil
	name = "oil"
	desc = "It's black and greasy."
	basecolor="#030303"

/obj/effect/decal/cleanable/blood/oil/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (istype(W, /obj/item/flashlight/torch))
		var/obj/item/flashlight/torch/OO = W
		if (OO.on)
			user.visible_message("<span class = 'red'>[user.name] sets \the [src] on fire!</span>", "<span class = 'red'>You set \the [src] on fire!</span>")
			ignite_turf(src.loc, 18, 20, storey_fire_decal_level(src))
			return

/obj/effect/decal/cleanable/blood/oil/dry()
	return

/obj/effect/decal/cleanable/blood/oil/streak
	random_icon_states = list("mgibbl1", "mgibbl2", "mgibbl3", "mgibbl4", "mgibbl5")
	amount = 2
