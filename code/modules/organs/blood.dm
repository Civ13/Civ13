/****************************************************
				BLOOD SYSTEM
****************************************************/
//Blood levels. These are percentages based on the species blood_volume far.
var/const/BLOOD_VOLUME_SAFE =	85
var/const/BLOOD_VOLUME_OKAY =	75
var/const/BLOOD_VOLUME_BAD =	 60
var/const/BLOOD_VOLUME_SURVIVE = 20

/mob/living/human/var/datum/reagents/vessel // Container for blood and BLOOD ONLY. Do not transfer other chems here.
/mob/living/human/var/var/pale = FALSE		  // Should affect how mob sprite is drawn, but currently doesn't.

//Initializes blood vessels
/// Creates the mob's blood reagent holder sized to its species blood volume, if it has none.
/mob/living/human/proc/make_blood()

	if (vessel)
		return

	vessel = new/datum/reagents(species.blood_volume)
	vessel.my_atom = src

	if (species && species.flags & NO_BLOOD) //We want the var for safety but we can do without the actual blood.
		return

	vessel.add_reagent("blood",species.blood_volume)
	spawn(1)
		fixblood()

//Resets blood data
/// Refreshes the blood data in the vessel with this mob's donor, species and blood type details.
/mob/living/human/proc/fixblood()
	for (var/datum/reagent/blood/B in vessel.reagent_list)
		if (B.id == "blood")
			B.data = list(	"donor"=src,"viruses"=null,"species"=species.name,"blood_DNA"=dna.unique_enzymes,"blood_colour"= species.blood_color,"blood_type"=dna.b_type,	\
							"resistances"=null,"trace_chem"=null)
			B.color = B.data["blood_colour"]

/* takes care of blood loss and regeneration
 * it now takes ~10 minutes to bleed out with 100 brute damage and 10 minutes to recover all blood
 * bloodloss is capped to 4 per tick (2.5 minutes to bleed out) - Kachnov */

/mob/living/human/handle_blood()

	make_blood()

	if (!species.has_organ["heart"])
		return

	var/obj/item/organ/heart/H = internal_organs_by_name["heart"]

	if (!H)	// not having a heart is bad for health
		setOxyLoss(max(getOxyLoss(),60))
		adjustOxyLoss(10)

	var/obj/item/organ/lungs/L = internal_organs_by_name["lungs"]

	if (!L) // ditto for lungs
		adjustOxyLoss(10)
		if (prob(20))
			to_chat(src, "<span class = 'danger'>You're suffocating!</span>")
		if (prob(40))
			emote("gasp")


	//Bleeding out
	var/bloodloss = 0
	var/unclosed = FALSE // a wound held shut loses nothing, but blood only builds back once it has closed
	for (var/obj/item/organ/external/temp in organs)
		if (!(temp.status & ORGAN_BLEEDING))
			continue
		for (var/datum/wound/W in temp.wounds)
			if (W.bleeding())
				unclosed = TRUE
				var/bleeds = temp.bleeding_damage(W) // less with a hand or a tourniquet on it
				if (W.damage_type == PIERCE)
					bloodloss += bleeds / 200
				else if (W.damage_type == CUT)
					bloodloss += bleeds / 70
				else
					bloodloss += bleeds / 1000
		if (temp.open)
			++bloodloss  //Yer stomach is cut open
	if(istype(buckled, /obj/structure/cross))
		bloodloss = max(1.5,bloodloss*1.2)
	bloodloss = min(bloodloss, 4)

	if (bloodloss || unclosed) // we're bleeding
		drip(bloodloss)
		bleeding_hint()
	else // we're not bleeding, regenerate some blood (experimental) - Kachnov
		for (var/datum/reagent/blood/r in vessel.reagent_list)
			if (r.volume >= species.blood_volume)
				return // we're full on blood.
		vessel.add_reagent("blood", 1.00)

// Blood only builds back once every wound has stopped bleeding, and nothing
// said so: a deep cut bleeds until it is bandaged. Told at most every
// BLEEDING_HINT_GAP while the body is short of blood.
#define BLEEDING_HINT_GAP (2 MINUTES)
/mob/living/human/var/tmp/bleeding_hint_at = 0

/// Warns a bleeding player that blood will not rebuild until wounds are bandaged. Returns TRUE when it showed the hint.
/mob/living/human/proc/bleeding_hint()
	if (!client || stat || world.time < bleeding_hint_at || !species || !species.blood_volume)
		return FALSE
	if (vessel.get_reagent_amount("blood") >= species.blood_volume * 0.9)
		return FALSE
	bleeding_hint_at = world.time + BLEEDING_HINT_GAP
	to_chat(src, SPAN_WARNING("You are still bleeding, so your blood cannot build back. Bandage every wound; deep cuts do not close on their own."))
	return TRUE

//Makes a blood drop, leaking amt units of blood from the mob
/// Makes the mob lose amt blood as drips on the floor, unless it has no blood.
/mob/living/human/proc/drip(var/amt as num)
	if (offline_sleep_protected())
		return

	if (species && species.flags & NO_BLOOD) //TODO: Make drips come from the reagents instead.
		return

	if (!amt)
		return
	var/dmod = 1
	if (find_trait("Hemophilia"))
		dmod = 1.25
	vessel.remove_reagent("blood",amt*dmod)

	// don't splatter blood all the time
	if (prob(amt * 100))
		blood_splatter(src,src)


#define BLOOD_SPRAY_DISTANCE 2
/// Sprays amt blood from the mob over nearby turfs starting at sprayloc.
/mob/living/human/proc/blood_squirt(var/amt, var/turf/sprayloc)
	if(amt <= 0 || !istype(sprayloc))
		return
	var/spraydir = pick(alldirs)
	amt = ceil(amt/BLOOD_SPRAY_DISTANCE)
	var/bled = 0
	spawn(0)
		for(var/i = 1 to BLOOD_SPRAY_DISTANCE)
			sprayloc = get_step(sprayloc, spraydir)
			if(!istype(sprayloc) || sprayloc.density)
				break
			var/hit_mob
			for(var/thing in storey_contents(sprayloc, src))
				var/atom/A = thing
				if(!A.simulated)
					continue

				if(ishuman(A))
					var/mob/living/human/H = A
					if(!H.lying)
						H.bloody_body(src)
						H.bloody_hands(src)
						var/blinding = FALSE
						if(ran_zone() == "head")
							blinding = TRUE
							for(var/obj/item/I in list(H.head, H.wear_mask))
								if(I && (I.body_parts_covered & EYES))
									blinding = FALSE
									break
						if(blinding)
							H.eye_blurry = max(H.eye_blurry, 10)
							H.eye_blind = max(H.eye_blind, 5)
							to_chat(H, "<span class='danger'>You are blinded by a spray of blood!</span>")
						else
							to_chat(H, "<span class='danger'>You are hit by a spray of blood!</span>")
						hit_mob = TRUE

				if(hit_mob || !A.CanPass(src, sprayloc))
					break

			drip(amt, sprayloc, spraydir)
			bled += amt
			if(hit_mob) break
			sleep(1)
	return bled
#undef BLOOD_SPRAY_DISTANCE



/****************************************************
				BLOOD TRANSFERS
****************************************************/

//Gets blood from mob to the container, preserving all data in it.
/// Draws amount blood from this mob into container. Returns the blood taken, or null when the container holds another donor's blood.
/mob/living/human/proc/take_blood(obj/item/weapon/reagent_containers/container, var/amount)

	var/datum/reagent/B = get_blood(container.reagents)
	// Never top up another donor's blood: it would take this donor's type (#6239).
	if (B && (!B.data || B.data["donor"] != src))
		return null
	if (!B) B = new /datum/reagent/blood
	B.holder = container
	B.volume += amount

	//set reagent data
	B.data["donor"] = src
	B.data["blood_DNA"] = copytext(dna.unique_enzymes,1,0)
	B.data["blood_type"] = copytext(dna.b_type,1,0)

	// Putting this here due to return shenanigans.
	if (istype(src,/mob/living/human))
		var/mob/living/human/H = src
		B.data["blood_colour"] = H.species.blood_color
		B.color = B.data["blood_colour"]

	var/list/temp_chem = list()
	for (var/datum/reagent/R in reagents.reagent_list)
		temp_chem += R.id
		temp_chem[R.id] = R.volume
	B.data["trace_chem"] = list2params(temp_chem)
	// A sick person's blood carries their illness: one germ unit per ten of blood.
	if (ishuman(src) && container.reagents)
		var/mob/living/human/sick = src
		var/germ = sick.carried_germ()
		if (germ)
			container.reagents.add_reagent(germ, amount * 0.1)
	return B

//For humans, blood does not appear from blue, it comes from vessels.
/mob/living/human/take_blood(obj/item/weapon/reagent_containers/container, var/amount)

	if (species && species.flags & NO_BLOOD)
		return null

	if (vessel.get_reagent_amount("blood") < amount)
		return null

	. = ..()
	if (.)
		vessel.remove_reagent("blood",amount) // Removes blood if human

//Transfers blood from container ot vessels
/// Adds the injected blood to this mob, passing on its trace chemicals.
/mob/living/human/proc/inject_blood(var/datum/reagent/blood/injected, var/amount)
	if (!injected || !istype(injected))
		return
	var/list/chems = list()
	chems = params2list(injected.data["trace_chem"])
	for (var/C in chems)
		reagents.add_reagent(C, (text2num(chems[C]) / species.blood_volume) * amount)//adds trace chemicals to owner's blood
	reagents.update_total()

//Transfers blood from reagents to vessel, respecting blood types compatibility.
/mob/living/human/inject_blood(var/datum/reagent/blood/injected, var/amount)

	if (species.flags & NO_BLOOD)
		reagents.add_reagent("blood", amount, injected.data)
		reagents.update_total()
		return

	var/datum/reagent/blood/our = get_blood(vessel)

	if (!injected || !our)
		return
	if (blood_incompatible(injected.data["blood_type"],our.data["blood_type"],injected.data["species"],our.data["species"]) )
		reagents.add_reagent("toxin",amount * 0.5)
		reagents.update_total()
		if (client && !stat)
			to_chat(src, SPAN_DANGER("That blood does not match your own. It sickens you instead of helping."))
	else
		vessel.add_reagent("blood", amount, injected.data)
		vessel.update_total()
	..()

//Gets human's own blood.
/// Returns this mob's own blood reagent found in container, or null.
/mob/living/human/proc/get_blood(datum/reagents/container)
	var/datum/reagent/blood/res = locate() in container.reagent_list //Grab some blood
	if (res) // Make sure there's some blood at all
		if (res.data["donor"] != src) //If it's not theirs, then we look for theirs
			for (var/datum/reagent/blood/D in container.reagent_list)
				if (D.data["donor"] == src)
					return D
	return res

proc/blood_incompatible(donor,receiver,donor_species,receiver_species)
	if (!donor || !receiver) return FALSE

	// A body's own organs: the same blood type and the same species datum always match.
	if (donor == receiver && donor_species == receiver_species)
		return FALSE

	if (donor_species && receiver_species)
		// Compare by name: a body restored from a save holds a copy of its
		// species datum, while organs grown after the load hold the global one.
		if (blood_species_name(donor_species) != blood_species_name(receiver_species))
			return TRUE

	var/donor_antigen = copytext(donor,1,length(donor))
	var/receiver_antigen = copytext(receiver,1,length(receiver))
	var/donor_rh = (findtext(donor,"+")>0)
	var/receiver_rh = (findtext(receiver,"+")>0)

	if (donor_rh && !receiver_rh) return TRUE
	switch(receiver_antigen)
		if ("A")
			if (donor_antigen != "A" && donor_antigen != "O") return TRUE
		if ("B")
			if (donor_antigen != "B" && donor_antigen != "O") return TRUE
		if ("O")
			if (donor_antigen != "O") return TRUE
		//AB is a universal receiver.
	return FALSE

proc/blood_species_name(species)
	if (istype(species, /datum/species))
		var/datum/species/S = species
		return S.name
	return species

proc/blood_splatter(var/target,var/datum/reagent/blood/source,var/large)

	var/obj/effect/decal/cleanable/blood/B
	var/decal_type = /obj/effect/decal/cleanable/blood/splatter
	var/turf/T = get_turf(target)
	// Someone bleeding up on a loft or under the floorboards bleeds there (loft_storeys.dm).
	var/storey = isatom(target) ? storey_of(target) : 0

	if (istype(source,/mob/living/human))
		var/mob/living/human/M = source
		source = M.get_blood(M.vessel)

	// Are we dripping or splattering?
	var/list/drips = list()
	// Only a certain number of drips (or one large splatter) can be on a given turf.
	for (var/obj/effect/decal/cleanable/blood/drip/drop in T) // any storey: the storey is checked in the loop
		if (decal_storey(drop) != storey)
			continue
		drips |= drop.drips
		qdel(drop)
	if (!large && drips.len < 3)
		decal_type = /obj/effect/decal/cleanable/blood/drip

	// Find a blood decal on the same storey or create a new one.
	for (var/obj/effect/decal/cleanable/blood/found in T) // any storey: the storey is checked in the loop
		if (istype(found, decal_type) && decal_storey(found) == storey)
			B = found
			break
	if (!B)
		B = new decal_type(T)
		loft_decal_lay(B, storey)

	var/obj/effect/decal/cleanable/blood/drip/drop = B
	if (istype(drop) && drips && drips.len && !large)
		drop.overlays |= drips
		drop.drips |= drips

	// If there's no data to copy, call it quits here.
	if (!source)
		return B

	// Update appearance.
	if (source.data["blood_colour"])
		B.basecolor = source.data["blood_colour"]
		B.update_icon()

	// Update blood information.
	if (source.data["blood_DNA"])
		B.blood_DNA = list()
		if (source.data["blood_type"])
			B.blood_DNA[source.data["blood_DNA"]] = source.data["blood_type"]
		else
			B.blood_DNA[source.data["blood_DNA"]] = "O+"

	B.fluorescent  = FALSE
	B.invisibility = FALSE
	loft_decal_lay(B, storey)
	return B


//Percentage of maximum blood volume.
/// Returns the blood volume as a percentage of the species normal.
/mob/living/human/proc/get_blood_volume()
	// Reagent amounts are looked up by id; a type path always read 0.
	return round((vessel.get_reagent_amount("blood")/species.blood_volume)*100)

//Percentage of maximum blood volume, affected by the condition of circulation organs
/// Returns the blood circulation level, taking the heart and recent pumping into account.
/mob/living/human/proc/get_blood_circulation()
	var/obj/item/organ/heart/heart = internal_organs_by_name["heart"]
	var/blood_volume = get_blood_volume()
	if(!heart)
		return 0.25 * blood_volume

	var/recent_pump = LAZYACCESS(heart.external_pump, 1) > world.time - (20 SECONDS)
	var/pulse_mod = 1
	if(status_flags & FAKEDEATH)
		pulse_mod = 1
	else
		switch(heart.pulse)
			if(PULSE_NONE)
				if(recent_pump)
					pulse_mod = LAZYACCESS(heart.external_pump, 2)
				else
					pulse_mod *= 0.25
			if(PULSE_SLOW)
				pulse_mod *= 0.9
			if(PULSE_FAST)
				pulse_mod *= 1.1
			if(PULSE_2FAST, PULSE_THREADY)
				pulse_mod *= 1.25
	blood_volume *= pulse_mod

	var/min_efficiency = recent_pump ? 0.5 : 0.3
	blood_volume *= max(min_efficiency, (1-(heart.damage / heart.max_damage)))

	if(!heart.open && chem_effects["blockage"])
		blood_volume *= max(0, 1-chem_effects["blockage"])

	return min(blood_volume, 100)





/// Returns the effective blood volume percentage, reduced by a stopped or damaged heart.
/mob/living/human/proc/get_effective_blood_volume()
	var/obj/item/organ/heart/heart = internal_organs_by_name["heart"]
	var/blood_volume = round((vessel.get_reagent_amount("blood")/species.blood_volume)*100)
	if(!heart || (heart.pulse == PULSE_NONE && !(status_flags & FAKEDEATH)))
		blood_volume *= 0.25
	else
		blood_volume *= max(0.3, (1-(heart.damage / heart.max_damage)))
	return blood_volume
