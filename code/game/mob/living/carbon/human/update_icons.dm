/*
	Global associative list for caching humanoid icons.
	Index format m or f, followed by a string of FALSE and TRUE to represent bodyparts followed by husk fat hulk skeleton TRUE or 0.
	TODO: Proper documentation
	icon_key is [species.race_key][g][husk][fat][hulk][skeleton][s_tone]
*/
var/global/list/human_icon_cache = list()
var/global/list/light_overlay_cache = list()

	///////////////////////
	//UPDATE_ICONS SYSTEM//
	///////////////////////
/*
Calling this  a system is perhaps a bit trumped up. It is essentially update_clothing dismantled into its
core parts. The key difference is that when we generate overlays we do not generate either lying or standing
versions. Instead, we generate both and store them in two fixed-length lists, both using the same list-index
(The indexes are in update_icons.dm): Each list for humans is (at the time of writing) of length 19.
This will hopefully be reduced as the system is refined.

	var/overlays_lying[19]			//For the lying down stance
	var/overlays_standing[19]		//For the standing stance

When we call update_icons, the 'lying' variable is checked and then the appropriate list is assigned to our overlays!
That in itself uses a tiny bit more memory (no more than all the ridiculous lists the game has already mind you).

On the other-hand, it should be very CPU cheap in comparison to the old system.
In the old system, we updated all our overlays every life() call, even if we were standing still inside a crate!
or dead!. 25ish overlays, all generated from scratch every second for every xeno/human/monkey and then applied.
More often than not update_clothing was being called a few times in addition to that! CPU was not the only issue,
all those icons had to be sent to every client. So really the cost was extremely cumulative. To the point where
update_clothing would frequently appear in the top 10 most CPU intensive procs during profiling.

Another feature of this new system is that our lists are indexed. This means we can update specific overlays!
So we only regenerate icons when we need them to be updated! This is the main saving for this system.

In practice this means that:
	every time you fall over, we just switch between precompiled lists. Which is fast and cheap.
	Every time you do something minor like take a pen out of your pocket, we only update the in-hand overlay
	etc...


There are several things that need to be remembered:

>	Whenever we do something that should cause an overlay to update (which doesn't use standard procs
	( i.e. you do something like l_hand = /obj/item/something new(src) )
	You will need to call the relevant update_inv_* proc:
		update_inv_head()
		update_inv_wear_suit()
		update_inv_gloves()
		update_inv_shoes()
		update_inv_w_uniform()
		update_inv_eyes()
		update_inv_l_hand()
		update_inv_r_hand()
		update_inv_belt()
		update_inv_wear_id()
		update_inv_ears()
		update_inv_pockets()
		update_inv_back()
		update_inv_shoulder()
		update_inv_handcuffed()
		update_inv_wear_mask()

	All of these are named after the variable they update from. They are defined at the mob/ level like
	update_clothing was, so you won't cause undefined proc runtimes with usr.update_inv_wear_id() if the usr is a
	slime etc. Instead, it'll just return without doing any work. So no harm in calling it for slimes and such.


>	There are also these special cases:
		update_mutations()	//handles updating your appearance for certain mutations.  e.g TK head-glows
		UpdateDamageIcon()	//handles damage overlays for brute/burn damage //(will rename this when I geta round to it)
		update_body()	//Handles updating your mob's icon to reflect their gender/race/complexion etc
		update_hair()	//Handles updating your hair overlay (used to be update_face, but mouth and
																			...eyes were merged into update_body)
		update_targeted() // Updates the target overlay when someone points a gun at you

>	All of these procs update our overlays_lying and overlays_standing, and then call update_icons() by default.
	If you wish to update several overlays at once, you can set the argument to FALSE to disable the update and call
	it manually:
		e.g.
		update_inv_head(0)
		update_inv_l_hand(0)
		update_inv_r_hand()		//<---calls update_icons()

	or equivillantly:
		update_inv_head(0)
		update_inv_l_hand(0)
		update_inv_r_hand(0)
		update_icons()

>	If you need to update all overlays you can use regenerate_icons(). it works exactly like update_clothing used to.

>	I reimplemented an old unused variable which was in the code called (coincidentally) var/update_icon
	It can be used as another method of triggering regenerate_icons(). It's basically a flag that when set to non-zero
	will call regenerate_icons() at the next life() call and then reset itself to 0.
	The idea behind it is icons are regenerated only once, even if multiple events requested it.

This system is confusing and is still a WIP. It's primary goal is speeding up the controls of the game whilst
reducing processing costs. So please bear with me while I iron out the kinks. It will be worth it, I promise.
If I can eventually free var/lying stuff from the life() process altogether, stuns/death/status stuff
will become less affected by lag-spikes and will be instantaneous! :3

If you have any questions/constructive-comments/bugs-to-report/or have a massivly devastated butt...
Please contact me on #coderbus IRC. ~Carn x
*/

//Human Overlays Indexes/////////
#define MUTATIONS_LAYER			1
#define DAMAGE_LAYER			2
#define SURGERY_LEVEL			3		//bs12 specific.
#define UNIFORM_LAYER			4
#define ID_LAYER				5
#define SHOES_LAYER				6
#define GLOVES_LAYER			7
#define BELT_LAYER				8
#define SUIT_LAYER				9
#define EYES_LAYER				10
#define GLASSES_LAYER			11
#define BELT_LAYER_ALT			12
#define SUIT_STORE_LAYER		13
#define BACK_LAYER				14
#define HAIR_LAYER				15		//TODO: make part of head layer?
#define EARS_LAYER				16
#define FACEMASK_LAYER			17
#define BANDAGES_LAYER			18
#define HEAD_LAYER				19
#define SHOULDER_LAYER			20
#define HANDCUFF_LAYER			21
#define LEGCUFF_LAYER			22
#define L_HAND_LAYER			23
#define R_HAND_LAYER			24
#define FIRE_LAYER				25		//If you're on fire
#define TARGETED_LAYER			26		//BS12: Layer for the target overlay from weapon targeting system
#define OVEREFFECTS_LAYER		27
#define WATER_LAYER				28		//Water overlay above mob when flooding
#define TOTAL_LAYERS			28
//////////////////////////////////

/mob/living/human
	var/list/overlays_standing[TOTAL_LAYERS]
	var/previous_damage_appearance // store what the body last looked like, so we only have to update it if something changed

// The update_*() procs take update_icons = 0 to change a layer without redrawing,
// for a caller that redraws once at the end. Many callers never did, and the
// change only appeared when Life() redrew every human once a second. A skipped
// redraw is now recorded and drawn on the next tick, so the Life redraw
// only has to run when something changed.
/mob/living/human
	var/tmp/overlays_dirty = FALSE
	var/tmp/overlays_flush_queued = FALSE
	// Fire and water state last drawn by life_water_refresh().
	var/tmp/life_water_state = null
	// Which way a body lying down shows (posture_display_sync()): null while
	// upright, SOUTH (face up) resting or knocked down, NORTH (belly down) prone.
	var/tmp/posture_drawn_dir = null
	// The side a prone head leads to (EAST or WEST), or for a body lying face
	// up the way it faced before lying down; it faces this way again on standing.
	var/tmp/posture_side = EAST

/mob/living/human/proc/queue_overlay_redraw()
	// A body deleted before a deferred redraw ran has nothing left to draw.
	if (QDELETED(src))
		return
	overlays_dirty = TRUE
	if (overlays_flush_queued)
		return
	overlays_flush_queued = TRUE
	addtimer(CALLBACK(src, PROC_REF(flush_overlay_redraw)), 0)

/mob/living/human/proc/flush_overlay_redraw()
	overlays_flush_queued = FALSE
	if (overlays_dirty && !QDELETED(src))
		update_icons()

/mob/living/human/Login()
	if (client)
		client.agent_human_input()
	..()
	if(client)
		human_clients_mob_list |= src
	eject_orphaned_snacks()
	update_hud()
	update_directional_cover()
	show_location_blurb()
	holiday_login()
	return

/// Moves any snack items trapped unequipped directly inside this human's contents out onto their turf.
/mob/living/human/proc/eject_orphaned_snacks()
	if (!isturf(loc))
		return 0
	var/list/equipped = get_equipped_items(TRUE)
	var/moved = 0
	for (var/obj/item/weapon/reagent_containers/food/snacks/S in contents)
		if (S == shoulder || (S in equipped))
			continue
		S.forceMove(loc)
		moved++
	return moved

//UPDATES OVERLAYS FROM OVERLAYS_LYING/OVERLAYS_STANDING
//this proc is messy as I was forced to include some old laggy cloaking code to it so that I don't break cloakers
//I'll work on removing that stuff by rewriting some of the cloaking stuff at a later date.
/mob/living/human/update_icons()
	fall_sync() // death_falls.dm
	if (lying != lying_prev)
		free_views_lying_changed(src)
	lying_prev = lying	//so we don't update overlays for lying/standing unless our stance changes again
	overlays_dirty = FALSE
	overlays.Cut()

	if (icon_update && !overlays_standing[FIRE_LAYER] && fall_drawn())
		// Lying as they fell, drawn in pieces (death_falls.dm).
		if (species && species.has_floating_eyes)
			overlays |= species.get_eyes(src)
	else if (icon_update)
		icon = stand_icon
		// Images replaced while standing in water are new and unmasked.
		if (drowning || water_overlay)
			apply_water_mask()
		else if (water_slide_state)
			// The line is still sliding off a body that has left the water (water_line_slide.dm).
			apply_water_mask()
		else if (water_click_padded)
			set_water_click_area(FALSE)
		for (var/image/I in overlays_standing)
			overlays += I
		if (species && species.has_floating_eyes)
			overlays |= species.get_eyes(src)
	else if (overlays_standing[FIRE_LAYER])
		// Werewolf bodies skip clothing redraws but still show flames.
		overlays += overlays_standing[FIRE_LAYER]

	update_posture_transform()
	limbs_dress()
	if (riding && riding_mob)
		riding_mob.update_icons()
	..()
	// A full overlay redraw mid-step dropped the step's slide on the client: a
	// fighter hit while stepping jumped the last 8-12 px (Sekigahara trace).
	human_tile_slide_redraw()

// Prone bodies only face east or west: the head leads the crawl.
/proc/prone_facing_dir(direction)
	if (direction == NORTH || direction == NORTHWEST || direction == NORTHEAST || direction == WEST)
		return WEST
	return EAST

// The one stance transform: trait size scale, plus the lying/prone turn. Every
// path that changes stance or prone facing calls this, so a click, a key press
// and the next update_icons() all draw the body at the same size and angle.
/mob/living/human/proc/posture_transform()
	var/matrix/M = matrix()
	if (fall_pose)
		M = fall_transform() // the way they fell (death_falls.dm)
	else if ((lying || prone) && !species.prone_icon) //Only rotate them if we're not drawing a specific icon for being prone.
		M.Turn((prone && posture_side == WEST) ? -90 : 90)
		M.Scale(size_multiplier)
		M.Translate(1,-6)
	else if (size_multiplier != 1)
		M.Scale(size_multiplier)
		M.Translate(0, 16*(size_multiplier-1))
	// Standing on a deck drawn turned, they lean with it (craft/vehicle_free_steer_frame.dm).
	var/lean = vehicle_deck_lean(src)
	if (lean)
		M.Turn(lean)
	return M

// Whole-body motion (body_motion.dm) owns transform while a motion runs: a
// direct write here would cut it off, so a running motion is left to end on
// the same posture, or re-aimed at a changed one. A turn into or out of lying
// plays the eased fall or stand-up where a player can see it.
/mob/living/human/proc/update_posture_transform()
	if (fall_sync()) // death_falls.dm
		update_icons() // which comes back here
		return
	posture_display_sync()
	if (client && client.directional_cover_tile && client.directional_cover_low != !!(prone || lying))
		update_directional_cover()
	var/matrix/rest = posture_transform()
	var/turned = body_motion_turned()
	var/was_turned = body_motion_drawn_turned
	body_motion_drawn_turned = turned
	if (!isnull(was_turned) && turned != was_turned && body_motion_can_play(BODY_MOTION_PRIORITY_POSTURE))
		body_motion_posture_change(rest, turned)
		return
	if (world.time < body_motion_until)
		if (body_motion_matrix_same(body_motion_rest, rest))
			return
		body_motion_claim(body_motion_priority, 1, rest)
		animate(src, transform = rest, time = 1, flags = ANIMATION_PARALLEL, tag = BODY_MOTION_TAG)
		return
	transform = rest

// A body lying down shows its front, face up, when resting or knocked down,
// and its back, belly down, when prone; the turn in posture_transform() lays
// either one on its side with the head toward posture_side. Clothing and held
// items are overlays, so they follow the same facing. A facing set while lying
// (a key, a click, a step) only picks the head side, and standing up faces the
// body that way again.
/mob/living/human/proc/posture_display_sync()
	if (!body_motion_turned())
		if (posture_drawn_dir)
			if (dir == posture_drawn_dir)
				dir = posture_side
			posture_drawn_dir = null
		return
	var/shown = fall_pose ? fall_shown : (prone ? NORTH : SOUTH)
	var/turned_to = (!posture_drawn_dir || (dir != posture_drawn_dir && dir != shown)) ? dir : 0
	if (turned_to)
		if (!prone)
			posture_side = turned_to
		else if (turned_to & WEST)
			posture_side = WEST
		else if (turned_to & EAST)
			posture_side = EAST
	// A prone head leads east or west; straight north or south keeps its side.
	if (prone && posture_side != EAST && posture_side != WEST)
		posture_side = prone_facing_dir(posture_side)
	posture_drawn_dir = shown
	if (dir != shown)
		dir = shown

// Facing changes (examine, point, tables) keep a prone body east/west and
// redraw its turn at once instead of waiting for the next icon update.
/mob/living/human/facedir(var/ndir)
	if (prone && !lying)
		ndir = prone_facing_dir(ndir)
	. = ..(ndir)
	if (. && (prone || lying))
		update_posture_transform()

var/global/list/damage_icon_parts = list()

//DAMAGE OVERLAYS
//constructs damage icon for each organ from mask * damage field and saves it in our overlays_ lists
/mob/living/human/UpdateDamageIcon(var/update_icons=1)
	if (!update_icons)
		queue_overlay_redraw()
	// first check whether something actually changed about damage appearance
	var/damage_appearance = ""

	for (var/obj/item/organ/external/O in organs)
		if (O.is_stump())
			continue
		damage_appearance += O.damage_state

	if (damage_appearance == previous_damage_appearance)
		// nothing to do here
		return

	previous_damage_appearance = damage_appearance

	var/image/standing_image = image(species.damage_overlays, icon_state = "00")

	// blend the individual damage states with our icons
	for (var/obj/item/organ/external/O in organs)
		if (O.is_stump())
			continue

		O.update_damstate()
		if (O.damage_state == "00") continue
		var/cache_index = "[O.damage_state]/[O.icon_name]/[species.blood_color]/[species.get_bodytype()]"
		var/icon/DI = damage_icon_parts[cache_index]
		if (DI == null)
			DI = new /icon(species.damage_overlays, O.damage_state)			// the damage icon for whole human
			DI.Blend(new /icon(species.damage_mask, O.icon_name), ICON_MULTIPLY)	// mask with this organ's pixels
			DI.Blend(species.blood_color, ICON_MULTIPLY)
			damage_icon_parts[cache_index] = DI
		standing_image.overlays += DI

	overlays_standing[DAMAGE_LAYER]	= standing_image

	if (update_icons)   update_icons()

//BASE MOB SPRITE
/mob/living/human/proc/update_body(var/update_icons=1, var/forced=FALSE)
	if (!update_icons)
		queue_overlay_redraw()

	//CACHING: Generate an index key from visible bodyparts.
	//0 = destroyed, TRUE = normal, 2 = necrotic.

	//Create a new, blank icon for our mob to use.
	if (stand_icon)
		qdel(stand_icon)
	stand_icon = new('icons/mob/human.dmi',"blank")

	var/g = "male"
	if (gender == FEMALE)
		g = "female"

	var/icon_key = "[species.race_key][g][s_tone][r_skin][g_skin][b_skin]"
	if (lip_style)
		icon_key += "[lip_style]"
	else
		icon_key += "nolips"
	var/obj/item/organ/eyes/eyes = internal_organs_by_name["eyes"]
	if (eyes)
		icon_key += "[rgb(eyes.eye_colour[1], eyes.eye_colour[2], eyes.eye_colour[3])]"
	else
		icon_key += "#000000"

	for (var/organ_tag in species.has_limbs)
		var/obj/item/organ/external/part = organs_by_name[organ_tag]
		if (isnull(part) || part.is_stump())
			icon_key += "0"
		else if (part.status & ORGAN_DEAD)
			icon_key += "2"
		else
			icon_key += "1"
		if (part)
			icon_key += "[part.species.race_key][part.dna.GetUIState(DNA_UI_GENDER)][part.dna.GetUIValue(DNA_UI_SKIN_TONE)]"
			if (part.s_col && part.s_col.len >= 3)
				icon_key += "[rgb(part.s_col[1],part.s_col[2],part.s_col[3])]"
			else
				icon_key += "#000000"
	
	reload_cached_icons(icon_key, forced)
	if (justice_brand) // a court brand (faction_binding.dm), above the skin and below the hair
		stand_icon.Blend(icon('icons/mob/brand_mark.dmi', "brand"), ICON_OVERLAY)

	if (update_icons)	update_icons()

/mob/living/human/proc/reload_cached_icons(var/icon_key, var/forced)
	var/icon/base_icon = human_icon_cache[icon_key]
	if (!base_icon || forced)
		//BEGIN CACHED ICON GENERATION.
		base_icon = new('icons/mob/human.dmi',"blank")

		for (var/obj/item/organ/external/part in organs)
			var/icon/temp = part.get_icon()
			//That part makes left and right legs drawn topmost and lowermost when human looks WEST or EAST
			//And no change in rendering for other parts (they icon_position is FALSE, so goes to 'else' part)
			if (part.icon_position&(LEFT|RIGHT))
				var/icon/temp2 = new('icons/mob/human.dmi',"blank")
				temp2.Insert(new/icon(temp,dir=NORTH),dir=NORTH)
				temp2.Insert(new/icon(temp,dir=SOUTH),dir=SOUTH)
				if (!(part.icon_position & LEFT))
					temp2.Insert(new/icon(temp,dir=EAST),dir=EAST)
				if (!(part.icon_position & RIGHT))
					temp2.Insert(new/icon(temp,dir=WEST),dir=WEST)
				base_icon.Blend(temp2, ICON_OVERLAY)
				if (part.icon_position & LEFT)
					temp2.Insert(new/icon(temp,dir=EAST),dir=EAST)
				if (part.icon_position & RIGHT)
					temp2.Insert(new/icon(temp,dir=WEST),dir=WEST)
				base_icon.Blend(temp2, ICON_UNDERLAY)
			else
				base_icon.Blend(temp, ICON_OVERLAY)

		human_icon_cache[icon_key] = base_icon

	//END CACHED ICON GENERATION.
	stand_icon.Blend(base_icon,ICON_OVERLAY)

//HAIR OVERLAY
// Hair and facial hair used to be re-blended from scratch on every update_hair().
// Each entry of parts is list(icon, icon_state, ICON_ADD colour or null), blended
// in order over the bald base, exactly as before; the result is cached per combination.
var/global/list/human_face_icon_cache = list()
#define HUMAN_FACE_ICON_CACHE_LIMIT 512

/proc/cached_face_icon(list/parts, list/design = null, colour = null)
	var/key = ""
	for (var/list/part in parts)
		key += "[part[1]]|[part[2]]|[part[3]];"
	if (design)
		key += json_encode(design) + colour
	var/icon/face = human_face_icon_cache[key]
	if (face)
		return face
	face = new /icon('icons/mob/human_face.dmi',"bald_s")
	for (var/list/part in parts)
		var/icon/layer = new/icon("icon" = part[1], "icon_state" = part[2])
		if (part[3])
			layer.Blend(part[3], ICON_ADD)
		face.Blend(layer, ICON_OVERLAY)
	if (design)
		face.Blend(grooming_design_icon(design, colour), ICON_OVERLAY)
	if (human_face_icon_cache.len >= HUMAN_FACE_ICON_CACHE_LIMIT)
		human_face_icon_cache.Cut()
	human_face_icon_cache[key] = face
	return face

#undef HUMAN_FACE_ICON_CACHE_LIMIT

/mob/living/human/proc/update_hair(var/update_icons=1)
	if (!update_icons)
		queue_overlay_redraw()
	//Reset our hair
	overlays_standing[HAIR_LAYER]	= null
	if (body_build.nohair || body_build.nofacialhair) return
	var/obj/item/organ/external/head/head_organ = get_organ("head")
	if (!head_organ || head_organ.is_stump() )
		if (update_icons)   update_icons()
		return

	//masks and helmets can obscure our hair.
	if ( (head && (head.flags_inv & BLOCKHAIR)) || (wear_mask && (wear_mask.flags_inv & BLOCKHAIR)))

		if (update_icons)   update_icons()
		return
	if (wear_suit)
		// Suits with a built-in hood, such as the polar suit (extreme_weather_gear.dm).
		if (wear_suit.flags_inv & BLOCKHAIR)
			if (update_icons)   update_icons()
			return
		if (istype(wear_suit, /obj/item/clothing/suit/storage/coat/fur))
			var/obj/item/clothing/suit/storage/coat/fur/F = wear_suit
			if (F.hood == TRUE)
				overlays_standing[HAIR_LAYER]	= null
				if (update_icons)   update_icons()
				return
		else if(istype(wear_suit, /obj/item/clothing/suit/storage/coat/monk_robes))
			var/obj/item/clothing/suit/storage/coat/monk_robes/M = wear_suit
			if(M.hood == TRUE)
				overlays_standing[HAIR_LAYER] = null
				if (update_icons)   update_icons()
				return
		else if(istype(wear_suit, /obj/item/clothing/suit/storage/coat/wise_tutor_robes))
			var/obj/item/clothing/suit/storage/coat/wise_tutor_robes/M = wear_suit
			if(M.hood == TRUE)
				overlays_standing[HAIR_LAYER] = null
				if (update_icons)   update_icons()
				return
		else if(istype(wear_suit, /obj/item/clothing/suit/storage/coat/arrogant_student_robes))
			var/obj/item/clothing/suit/storage/coat/arrogant_student_robes/M = wear_suit
			if(M.hood == TRUE)
				overlays_standing[HAIR_LAYER] = null
				if (update_icons)   update_icons()
				return
	//base icons
	// Parts are blended once per combination; see cached_face_icon().
	var/list/face_parts = list()

	if (f_style)
		var/datum/sprite_accessory/facial_hair_style = facial_hair_styles_list[f_style]
		if (facial_hair_style && facial_hair_style.species_allowed && (species.get_bodytype() in facial_hair_style.species_allowed))
			face_parts[++face_parts.len] = list(facial_hair_style.icon, "[facial_hair_style.icon_state]_s", facial_hair_style.do_colouration ? rgb(r_facial, g_facial, b_facial) : null)

	var/list/design
	var/colour
	if (h_style)
		var/datum/sprite_accessory/hair_style = hair_styles_list[h_style]
		if (hair_style && (species.get_bodytype() in hair_style.species_allowed))
			colour = rgb(r_hair, g_hair, b_hair)
			if (hair_design && grooming_can_style(hair_design))
				design = hair_design
			else
				face_parts[++face_parts.len] = list(hair_style.icon, "[hair_style.icon_state]_s", hair_style.do_colouration ? colour : null)

	overlays_standing[HAIR_LAYER] = image(cached_face_icon(face_parts, design, colour))

	if (update_icons)   update_icons()

/mob/living/human/update_mutations(var/update_icons=1)
	if (!update_icons)
		queue_overlay_redraw()
	var/image/standing = null
	var/list/states = prosthesis_overlay_states()
	if (states.len)
		standing = image(icon = 'icons/mob/human_races/masks/prosthesis.dmi', icon_state = states[1])
		for (var/i in 2 to states.len)
			standing.overlays += image(icon = 'icons/mob/human_races/masks/prosthesis.dmi', icon_state = states[i])

	overlays_standing[MUTATIONS_LAYER] = standing

	if (update_icons)   update_icons()

/mob/living/human/regenerate_appearance()
	if (transforming)
		return
	// Cosmetic work normally keeps the HUD. Missing restored/initial state
	// uses the default ordering: repair the HUD before locating inventory icons.
	if (client && (!hud_used || !HUDinventory.len || !HUDneed.len))
		regenerate_icons()
	else
		..()

/// Moves this creature to another layer.
/mob/living/proc/draw_at_layer(new_layer)
	creature_depth_set_layer(new_layer)

/// Moves this person to another layer, clothes and all: each worn picture keeps the layer it was made at.
/mob/living/human/draw_at_layer(new_layer)
	if (creature_depth_true_layer(src) == new_layer)
		return
	..()
	regenerate_appearance()

//For legacy support and explicit HUD repair.
/mob/living/human/regenerate_icons(refresh_hud = TRUE)
	..()
	if (transforming)
		return
	update_mutations(0)
	update_body(0)
	update_hair(0)
	if (refresh_hud)
		update_hud()//Hud Stuff
	update_inv_w_uniform(0)
	update_inv_wear_id(0)
	update_inv_gloves(0)
	update_inv_ears(0)
	update_inv_shoes(0)
	update_inv_wear_mask(0)
	update_inv_eyes(0)
	update_inv_head(0)
	update_inv_belt(0)
	update_inv_back(0)
	update_inv_shoulder(0)
	update_inv_wear_suit(0)
	update_inv_r_hand(0)
	update_inv_l_hand(0)
	update_inv_handcuffed(0)
	update_inv_legcuffed(0)
	update_inv_pockets(0)
	update_fire(0)
	update_surgery(0)
	update_bandaging(0)
	UpdateDamageIcon()
	update_icons()


/* --------------------------------------- */
//vvvvvv UPDATE_INV PROCS vvvvvv
/mob/living/human/proc/find_inv_position(var/slot_id) //Find HUD position on screen.
	for (var/obj/screen/inventory/HUDinv in HUDinventory)
		if (HUDinv.slot_id == slot_id)
			// The caller places this slot's item; give it the slot's HUD scale.
			hud_scale_item(get_equipped_item(slot_id), HUDinv)
			return (HUDinv.invisibility == 101) ? null : HUDinv.screen_loc
//	world.log << "DEBUG: [src] tried to find_inv_position for [slot_id], but does not have that slot!"
//	to_chat(src, "Some problem has occurred, change UI style or notify the devs.")
	// No HUD yet (restored or not logged in): stay off screen. A placeholder
	// such as "7,7" drew the item in the middle of the map view. update_hud()
	// realigns equipped items once the HUD exists.
	return null


/mob/living/human/update_inv_w_uniform(var/update_icons=1)
	if (!update_icons)
		queue_overlay_redraw()
	if (w_uniform && istype(w_uniform, /obj/item/clothing/under))
		w_uniform.screen_loc = find_inv_position(slot_w_uniform)

		//determine state to use
		var/under_state //switched determining state first so we can make a check in icon.
		if (w_uniform.item_state_slots && w_uniform.item_state_slots[slot_w_uniform_str])
			under_state = w_uniform.item_state_slots[slot_w_uniform_str]
		else if (w_uniform.icon_state)
			under_state = w_uniform.icon_state
		else
			under_state = w_uniform.item_state


		//determine the icon to use
		var/icon/under_icon
		if (w_uniform.icon_override)
			under_icon = w_uniform.icon_override
		else
			under_icon = body_build.uniform_icon

		//need to append _s to the icon state for legacy compatibility
		var/image/standing = image(icon = under_icon, icon_state = under_state, layer = layer + 0.01)
		standing.color = w_uniform.color
		// Tailored clothing (dressmaking.dm) draws its coloured design layers.
		var/obj/item/clothing/tailored_under = w_uniform
		if (tailored_under.design_body)
			standing.overlays += tailored_under.worn_design_layers()
		else if (istype(w_uniform, /obj/item/clothing/under/customuniform))
			var/obj/item/clothing/under/customuniform/CU = w_uniform
			if (!CU.uncolored)
				var/image/pants = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "[CU.base_icon]_pants")
				pants.color = CU.pantscolor
				var/image/shirt = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "[CU.base_icon]_shirt")
				shirt.color = CU.shirtcolor
				var/image/belt = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "custom_belt")
				standing.overlays += pants
				standing.overlays += shirt
				standing.overlays += belt
		else if (istype(w_uniform, /obj/item/clothing/under/football/custom))
			var/obj/item/clothing/under/football/custom/CU = w_uniform
			if (!CU.uncolored)
				var/image/pants = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "football_custom_shorts")
				pants.color = CU.shorts_color
				var/image/shirt = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "football_custom_shirt")
				shirt.color = CU.shirt_color
				standing.overlays += pants
				standing.overlays += shirt

				if (CU.shorts_sides_color)
					var/image/shorts_sides = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "football_custom_short_sides")
					shorts_sides.color = CU.shorts_sides_color
					standing.overlays += shorts_sides
				if (CU.shirt_sides_color)
					var/image/shirt_sides = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "football_custom_shirt_sides")
					shirt_sides.color = CU.shirt_sides_color
					standing.overlays += shirt_sides
				if (CU.shirt_sleeves_color)
					var/image/shirt_sleeves = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "football_custom_shirt_sleeves")
					shirt_sleeves.color = CU.shirt_sleeves_color
					standing.overlays += shirt_sleeves
				if (CU.shirt_vstripes_color)
					var/image/shirt_vstripes = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "football_custom_shirt_stripes_vertical")
					shirt_vstripes.color = CU.shirt_vstripes_color
					standing.overlays += shirt_vstripes
				if (CU.shirt_hstripes_color)
					var/image/shirt_hstripes = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "football_custom_shirt_stripes_horizontal")
					shirt_hstripes.color = CU.shirt_hstripes_color
					standing.overlays += shirt_hstripes
				var/image/symbols = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "football_custom_symbols")
				standing.overlays += symbols
			if (CU.player_number != 0 &&  CU.player_number != "0")
				standing.overlays += image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "u_[CU.player_number]")

		else if (istype(w_uniform, /obj/item/clothing/under/customtribalrobe))
			var/obj/item/clothing/under/customtribalrobe/CU = w_uniform
			if (!CU.uncolored)
				var/image/pants = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "tribalrobe_decoration")
				pants.color = CU.pantscolor
				var/image/shirt = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "tribalrobe_robe")
				shirt.color = CU.shirtcolor
				var/image/belt = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "tribalrobe_robebelt")
				standing.overlays += pants
				standing.overlays += shirt
				standing.overlays += belt
		else if (istype(w_uniform, /obj/item/clothing/under/crinoline_dress))
			var/obj/item/clothing/under/crinoline_dress/CU = w_uniform
			if (!CU.uncolored)
				var/image/pants = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "crinoline_dress_dress")
				pants.color = CU.topcolor
				var/image/shirt = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "crinoline_dress_under")
				shirt.color = CU.undercolor
				var/image/belt = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "crinoline_dress_lining")
				standing.overlays += pants
				standing.overlays += shirt
				standing.overlays += belt

		else if (istype(w_uniform, /obj/item/clothing/under/customtrackpants))
			var/obj/item/clothing/under/customtrackpants/CU = w_uniform
			if (!CU.uncolored)
				var/image/pants = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "trackpants_custom_pants")
				pants.color = CU.pantscolor
				var/image/belt = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "trackpants_custom_sides")
				belt.color = CU.sidescolor
				var/image/shirt = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "trackpants_custom_shirt")
				shirt.color = CU.shirtcolor
				standing.overlays += pants
				standing.overlays += belt
				standing.overlays += shirt

		else if (istype(w_uniform, /obj/item/clothing/under/customvicuniform))
			var/obj/item/clothing/under/customvicuniform/CU = w_uniform
			if (!CU.uncolored)
				var/image/shirt = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "customuni_shirt")
				shirt.color = CU.shirtcolor
				var/image/buttons = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "customuni_buttons")
				buttons.color = CU.buttonscolor
				var/image/belt = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "customuni_belt")
				belt.color = CU.beltcolor
				var/image/buckle = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "customuni_buckle")
				buckle.color = CU.bucklecolor
				var/image/pants = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "customuni_pants")
				pants.color = CU.pantscolor
				standing.overlays += shirt
				standing.overlays += buttons
				standing.overlays += belt
				standing.overlays += buckle
				standing.overlays += pants
		else if (istype(w_uniform, /obj/item/clothing/under/customdress))
			var/obj/item/clothing/under/customdress/CD = w_uniform
			if (!CD.uncolored)
				var/image/top = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "customdress_top")
				var/image/underc = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "customdress_under")
				var/image/over = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "customdress_over")
				top.color = CD.topcolor
				underc.color = CD.undercolor
				over.color = CD.overcolor
				standing.overlays += top
				standing.overlays += underc
				standing.overlays += over

		else if (istype(w_uniform, /obj/item/clothing/under/customdress2))
			var/obj/item/clothing/under/customdress/CD = w_uniform
			if (!CD.uncolored)
				var/image/top = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "custombuttonup_bottom")
				var/image/underc = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "custombuttonup_lines")
				top.color = CD.topcolor
				underc.color = CD.undercolor
				standing.overlays += top
				standing.overlays += underc

		else if (istype(w_uniform, /obj/item/clothing/under/customren))
			var/obj/item/clothing/under/customren/CD = w_uniform
			if (!CD.uncolored)
				var/image/top = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "customren_top")
				var/image/underc = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "customren_lining")
				top.color = CD.topcolor
				underc.color = CD.undercolor
				standing.overlays += top
				standing.overlays += underc
		else if (istype(w_uniform, /obj/item/clothing/under/customuniform_modern))
			var/obj/item/clothing/under/customuniform_modern/CU = w_uniform
			if (!CU.uncolored)
				var/image/brown = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "modern_camo_custom_l1")
				brown.color = CU.browncolor
				var/image/green = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "modern_camo_custom_l2")
				green.color = CU.greencolor
				var/image/black = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "modern_camo_custom_l3")
				black.color = CU.blackcolor
				var/image/beltm = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "modern_camo_custom_objs")
				standing.overlays += brown
				standing.overlays += green
				standing.overlays += black
				standing.overlays += beltm
		else if (istype(w_uniform, /obj/item/clothing/under/custompyjamas))
			var/obj/item/clothing/under/custompyjamas/CU = w_uniform
			if (!CU.uncolored)
				var/image/pants = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "custompyjamas_base")
				var/image/shirt = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "custompyjamas_stripes")
				shirt.color = CU.stripescolor
				standing.overlays += pants
				standing.overlays += shirt
		else if (istype(w_uniform, /obj/item/clothing/under/custompontifical))
			var/obj/item/clothing/under/custompontifical/CU = w_uniform
			if (!CU.uncolored)
				var/image/pants = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "custompont_leggings")
				pants.color = CU.undercolor
				var/image/shirt = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "custompont_decore")
				shirt.color = CU.topcolor
				var/image/belt = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "custompont_handdecore")
				belt.color = CU.handcolor
				var/image/epaulettes = image("icon" = 'icons/mob/uniform.dmi', "icon_state" = "custompont_mclines")
				epaulettes.color = CU.linescolor
				standing.overlays += pants
				standing.overlays += shirt
				standing.overlays += belt
				standing.overlays += epaulettes

		//apply blood overlay
		if (w_uniform.blood_DNA)
			var/image/bloodsies	= image(icon = species.blood_mask, icon_state = "uniformblood")
			bloodsies.color		= w_uniform.blood_color
			standing.overlays	+= bloodsies

		//accessories
		var/obj/item/clothing/under/under = w_uniform
		if (under.accessories.len)
			for (var/obj/item/clothing/accessory/A in under.accessories)
				var/image/NI = A.get_mob_overlay()
				if (istype(A, /obj/item/clothing/accessory/custom))
					NI.color = A.color
				if (!istype(A,/obj/item/clothing/accessory/armor/nomads/civiliankevlar/under))
					standing.overlays |= NI
		if (under.shit_overlay)
			var/shit = image("icon" = 'icons/mob/human_races/masks/sickness.dmi', "icon_state"="shit")
			standing.overlays += shit
		if (under.piss_overlay)
			var/piss = image("icon" = 'icons/mob/human_races/masks/sickness.dmi', "icon_state"="piss")
			standing.overlays += piss
		overlays_standing[UNIFORM_LAYER]	= standing


	else
		overlays_standing[UNIFORM_LAYER]	= null

	if (update_icons)
		update_icons()

/mob/living/human/update_inv_wear_id(var/update_icons=1)
	if (!update_icons)
		queue_overlay_redraw()
	badge_changed() // recognition_badges.dm
	if (wear_id)
		wear_id.screen_loc = find_inv_position(slot_wear_id)
		if (w_uniform && w_uniform:displays_id)
			var/image/standing
			if (wear_id.icon_override)
				// Hip items without a held state (pouches) use their own icon state.
				standing = image("icon" = wear_id.icon_override, "icon_state" = "[wear_id.item_state ? wear_id.item_state : wear_id.icon_state]")

			else
				standing = image("icon" = 'icons/mob/mob.dmi', "icon_state" = "id")
			overlays_standing[ID_LAYER] = standing
		else
			overlays_standing[ID_LAYER]	= null
	else
		overlays_standing[ID_LAYER]	= null

	if (update_icons)   update_icons()

/mob/living/human/update_inv_gloves(var/update_icons=1)
	if (!update_icons)
		queue_overlay_redraw()
	if (gloves)

		var/t_state = gloves.icon_state
		if (!t_state)	t_state = gloves.item_state

		var/image/standing
		if (gloves.icon_override)
			standing = image(icon = gloves.icon_override, icon_state = t_state, layer = layer + 0.01)

		else
			standing = image(icon = body_build.gloves_icon, icon_state = t_state, layer = layer + 0.01)

		// Tailored gloves (dressmaking.dm) draw their coloured design layers.
		var/obj/item/clothing/tailored_gloves = gloves
		if (istype(tailored_gloves) && tailored_gloves.design_body)
			standing.overlays += tailored_gloves.worn_design_layers()
		if (gloves.blood_DNA)
			var/image/bloodsies	= image("icon" = species.blood_mask, "icon_state" = "bloodyhands")
			bloodsies.color = gloves.blood_color
			standing.overlays	+= bloodsies
		if (gloves)
			gloves.screen_loc = find_inv_position(slot_gloves)
			standing.color = gloves.color
			overlays_standing[GLOVES_LAYER]	= standing
	else
		if (blood_DNA)
			var/image/bloodsies	= image("icon" = species.blood_mask, "icon_state" = "bloodyhands")
			bloodsies.color = hand_blood_color
			overlays_standing[GLOVES_LAYER]	= bloodsies
		else
			overlays_standing[GLOVES_LAYER]	= null
	if (update_icons)   update_icons()

/mob/living/human/update_inv_eyes(var/update_icons=1)
	if (!update_icons)
		queue_overlay_redraw()
	if (eyes)

		eyes.screen_loc = find_inv_position(slot_eyes)
		if (eyes.icon_override)
			overlays_standing[EYES_LAYER] = image(icon = eyes.icon_override,   icon_state = eyes.icon_state, layer = layer + 0.01)

		else
			var/worn_state = eyes.icon_state
			if (worn_state == "thermal_off" && body_build.eyes_icon == 'icons/mob/eyes.dmi' && istype(eyes, /obj/item/clothing/glasses/thermal))
				worn_state = "thermal_offX"
			overlays_standing[EYES_LAYER] = image(icon = body_build.eyes_icon, icon_state = worn_state, layer = layer + 0.01)

	else
		overlays_standing[EYES_LAYER]	= null
	if (update_icons)   update_icons()


/mob/living/human/update_inv_ears(var/update_icons=1)
	if (!update_icons)
		queue_overlay_redraw()
	overlays_standing[EARS_LAYER] = null
//this was causing the image to not move, so removed
//	if ( (head && (head.flags_inv & (BLOCKHAIR | BLOCKHEADHAIR))) || (wear_mask && (wear_mask.flags_inv & (BLOCKHAIR | BLOCKHEADHAIR))))
//		if (update_icons)   update_icons()
//		return

	if (l_ear)
		l_ear.screen_loc = find_inv_position(slot_l_ear)
	if (r_ear)
		r_ear.screen_loc = find_inv_position(slot_r_ear)
		var/t_type = r_ear.icon_state
		if (r_ear.icon_override)
			t_type = "[t_type]_r"
			overlays_standing[EARS_LAYER] = image(icon = r_ear.icon_override, icon_state = t_type, layer = layer + 0.01)
		else
			overlays_standing[EARS_LAYER] = image(icon = body_build.ears_icon, icon_state = t_type, layer = layer + 0.01)
	else if (l_ear)
		var/t_type = l_ear.icon_state
		if (l_ear.icon_override)
			t_type = "[t_type]_l"
			overlays_standing[EARS_LAYER] = image(icon = l_ear.icon_override, icon_state = t_type, layer = layer + 0.01)
		else
			overlays_standing[EARS_LAYER] = image(icon = body_build.ears_icon, icon_state = t_type, layer = layer + 0.01)
	if (update_icons)   update_icons()

/mob/living/human/update_inv_shoes(var/update_icons=1)
	if (!update_icons)
		queue_overlay_redraw()
	if (shoes && !(wear_suit && wear_suit.flags_inv & HIDESHOES))

		shoes.screen_loc = find_inv_position(slot_shoes)
		var/image/standing
		if (shoes.icon_override)
			standing = image(icon = shoes.icon_override,   icon_state = shoes.icon_state, layer = layer + 0.01)

		else
			standing = image(icon = body_build.shoes_icon, icon_state = shoes.icon_state, layer = layer + 0.01)

		// Tailored footwear (dressmaking.dm) draws its coloured design layers.
		var/obj/item/clothing/tailored_shoes = shoes
		if (istype(tailored_shoes) && tailored_shoes.design_body)
			standing.overlays += tailored_shoes.worn_design_layers()
		if (shoes.blood_DNA)
			var/image/bloodsies = image("icon" = species.blood_mask, "icon_state" = "shoeblood")
			bloodsies.color = shoes.blood_color
			standing.overlays += bloodsies
		standing.color = shoes.color
		overlays_standing[SHOES_LAYER] = standing
	else
		if (feet_blood_DNA)
			var/image/bloodsies = image("icon" = species.blood_mask, "icon_state" = "shoeblood")
			bloodsies.color = feet_blood_color
			overlays_standing[SHOES_LAYER] = bloodsies
		else
			overlays_standing[SHOES_LAYER] = null
	// Equipment/stain refreshes can replace this image between water updates.
	apply_footwear_water_mask(get_water_mask_icon())
	if (update_icons)   update_icons()

/mob/living/human/update_inv_head(var/update_icons=1)
	if (!update_icons)
		queue_overlay_redraw()

	if (head)

		head.screen_loc = find_inv_position(slot_head)

		//Determine the state to use
		var/t_state
		if (istype(head, /obj/item/weapon/paper))
			/* I don't like this, but bandaid to fix half the hats in the game
			   being completely broken without re-breaking paper hats */
			t_state = "paper"
		else
			if (head.item_state_slots && head.item_state_slots[slot_head_str])
				t_state = head.item_state_slots[slot_head_str]
			else if (head.item_state)
				t_state = head.item_state
			else
				t_state = head.icon_state
		//Determine the icon to use
		var/t_icon
		if (head.icon_override)
			t_icon = head.icon_override

		else if (head.item_icons && (slot_head_str in head.item_icons))
			t_icon = head.item_icons[slot_head_str]
		else
			t_icon = body_build.hat_icon

		//Create the image
		var/image/standing
		if (body_build.name == "Gorilla")
			standing = image(icon = 'icons/mob/human_races/r_human.dmi', icon_state = "head_m_gorilla") //its the same for male and female
			var/image/addin = image(icon = t_icon, icon_state = t_state, layer = layer+0.01)
			standing.overlays += addin
		else
			standing = image(icon = t_icon, icon_state = t_state, layer = layer+0.01)
		var/obj/item/clothing/tailored_head = head
		if (istype(tailored_head) && tailored_head.design_body)
			// Tailored headwear (dressmaking.dm) draws its coloured design layers.
			standing.overlays += tailored_head.worn_design_layers()
		else if (istype(head, /obj/item/clothing/head/circlet))
			// A circlet (jewellery.dm) shows its metal and its stone.
			var/obj/item/clothing/head/circlet/CI = head
			CI.worn_layers(standing)
		else if (istype(head, /obj/item/clothing/head/custom_off_cap))
			var/obj/item/clothing/head/custom_off_cap/CU = head
			var/image/band = image("icon" = 'icons/mob/head.dmi', "icon_state" = "customcap_l2", layer = layer+0.01)
			band.color = CU.bandcolor
			var/image/cap = image("icon" = 'icons/mob/head.dmi', "icon_state" = "customcap_l1", layer = layer+0.01)
			cap.color = CU.capcolor
			var/image/symbol = image("icon" = 'icons/mob/head.dmi', "icon_state" = "customcap_l3", layer = layer+0.01)
			symbol.color = CU.symbolcolor
			standing.overlays += band
			standing.overlays += cap
			standing.overlays += symbol
		else if (istype(head, /obj/item/clothing/head/custom_feathered_hat))
			var/obj/item/clothing/head/custom_feathered_hat/CU = head
			var/image/band = image("icon" = 'icons/mob/head.dmi', "icon_state" = "custfeathercap_f_hat", layer = layer+0.01)
			band.color = CU.bandcolor
			var/image/cap = image("icon" = 'icons/mob/head.dmi', "icon_state" = "custfeathercap_b_hat", layer = layer+0.01)
			cap.color = CU.capcolor
			standing.overlays += band
			standing.overlays += cap
		else if (istype(head, /obj/item/clothing/head/custom_keffiyeh))
			var/obj/item/clothing/head/custom_keffiyeh/CU = head
			var/image/pattern = image("icon" = 'icons/mob/head.dmi', "icon_state" = "keffiyeh_custom_color")
			pattern.color = CU.patterncolor
			standing.overlays += pattern
//roman helmets
		else if (istype(head, /obj/item/clothing/head/helmet/montefortino))
			var/obj/item/clothing/head/helmet/montefortino/CU = head
			var/image/pattern = image("icon" = 'icons/obj/clothing/head.dmi', "icon_state" = "montefortino_color")
			pattern.color = CU.patterncolor
			var/image/helmet = image("icon" = 'icons/obj/clothing/head.dmi', "icon_state" = "montefortino")
			standing.overlays += helmet
			standing.overlays += pattern
		else if (istype(head, /obj/item/clothing/head/helmet/roman_decurion/nomads))
			var/obj/item/clothing/head/helmet/roman_decurion/nomads/CU = head
			var/image/pattern = image("icon" = 'icons/obj/clothing/head.dmi', "icon_state" = "roman_d_color")
			pattern.color = CU.patterncolor
			var/image/helmet = image("icon" = 'icons/obj/clothing/head.dmi', "icon_state" = "roman_d")
			standing.overlays += helmet
			standing.overlays += pattern
		else if (istype(head, /obj/item/clothing/head/helmet/roman_centurion/nomads))
			var/obj/item/clothing/head/helmet/roman_centurion/nomads/CU = head
			var/image/pattern = image("icon" = 'icons/obj/clothing/head.dmi', "icon_state" = "roman_c_color")
			pattern.color = CU.patterncolor
			var/image/helmet = image("icon" = 'icons/obj/clothing/head.dmi', "icon_state" = "roman_c")
			standing.overlays += helmet
			standing.overlays += pattern
//
		else if (istype(head, /obj/item/clothing/head/custom/fieldcap))
			var/obj/item/clothing/head/custom/fieldcap/CU = head
			var/image/cap = image("icon" = 'icons/mob/head.dmi', "icon_state" = "fieldcap_custom", layer = layer+0.01)
			cap.color = CU.capcolor
			standing.overlays += cap

		if (head.blood_DNA)
			var/image/bloodsies = image("icon" = species.blood_mask, "icon_state" = "helmetblood", layer = layer+0.01)
			bloodsies.color = head.blood_color
			standing.overlays += bloodsies


		if (istype(head,/obj/item/clothing/head))
			var/obj/item/clothing/head/hat = head
			if (hat.attachments.len)
				for (var/attach in hat.attachments)
					var/image/NI = image("icon_state" = "[attach]", layer = layer+0.01)
					standing.overlays |= NI
			if (hat.on)
				var/cache_key = "[hat.light_overlay]_[species.get_bodytype()]"
				if (light_overlay_cache[cache_key])
					standing.overlays |= light_overlay_cache[cache_key]

		standing.color = head.color

		overlays_standing[HEAD_LAYER] = standing

	else
		overlays_standing[HEAD_LAYER]	= null
		if (body_build.name == "Gorilla")
			var/image/gorillahead = image(icon = 'icons/mob/human_races/r_human.dmi', icon_state = "head_m_gorilla") //its the same for male and female
			overlays_standing[HEAD_LAYER] = gorillahead
	if (update_icons)   update_icons()

/mob/living/human/update_inv_belt(var/update_icons=1)
	if (!update_icons)
		queue_overlay_redraw()
	if (belt)

		belt.screen_loc = find_inv_position(slot_belt)

		var/t_state = belt.icon_state
		if (!t_state)	t_state = belt.item_state
		var/image/standing	= image(icon_state = t_state, layer = layer + 0.01)

		if (belt.icon_override)
			standing.icon = belt.icon_override

		else
			standing.icon = body_build.belt_icon
			//standing.icon = 'icons/mob/belt.dmi'

		var/belt_layer = BELT_LAYER
		if (istype(belt, /obj/item/weapon/storage/belt))
			var/obj/item/weapon/storage/belt/ubelt = belt
			if (ubelt.show_above_suit)
				overlays_standing[BELT_LAYER] = null
				belt_layer = BELT_LAYER_ALT
			else
				overlays_standing[BELT_LAYER_ALT] = null
			if (belt.contents.len)
				for (var/obj/item/i in belt.contents)
					var/i_state = i.item_state
					if (!i_state) i_state = i.icon_state
					standing.overlays	+= image(icon = body_build.belt_icon, icon_state = i_state)
		else if (istype(belt, /obj/item/clothing))
			// Pouches hung from a clothing belt (belt_pouches.dm) draw on it.
			var/obj/item/clothing/cbelt = belt
			// A tailored belt (dressmaking.dm) draws its coloured design layers first.
			if (cbelt.design_body)
				standing.overlays += cbelt.worn_design_layers()
			for (var/obj/item/clothing/accessory/A in cbelt.accessories)
				standing.overlays	+= A.get_mob_overlay()

		standing.color = belt.color

		overlays_standing[belt_layer] = standing
	else
		overlays_standing[BELT_LAYER] = null
		overlays_standing[BELT_LAYER_ALT] = null
	if (update_icons)   update_icons()


/mob/living/human/update_inv_wear_suit(var/update_icons=1)
	if (!update_icons)
		queue_overlay_redraw()
	update_surgery(0)
	if ( wear_suit && istype(wear_suit, /obj/item/) )

		wear_suit.screen_loc = find_inv_position(slot_wear_suit)

		var/image/standing

		var/t_icon = body_build.suit_icon
		if (wear_suit.icon_override)
			t_icon = wear_suit.icon_override
		else if (wear_suit.item_icons && wear_suit.item_icons[slot_wear_suit_str])
			t_icon = wear_suit.item_icons[slot_wear_suit_str]

		standing = image(icon = t_icon, icon_state = wear_suit.icon_state, layer = layer + 0.01)
		standing.color = wear_suit.color

		var/obj/item/clothing/tailored_suit = wear_suit
		if (istype(tailored_suit) && tailored_suit.design_body)
			standing.overlays += tailored_suit.worn_design_layers()
		else if (istype(wear_suit, /obj/item/clothing/suit/storage/jacket/customcolonialcoat))
			var/obj/item/clothing/suit/storage/jacket/customcolonialcoat/CU = wear_suit
			var/image/base = image("icon" = 'icons/mob/suit.dmi', "icon_state" = "customcolonialcoat_top")
			base.color = CU.topcolor
			var/image/secondary = image("icon" = 'icons/mob/suit.dmi', "icon_state" = "customcolonialcoat_dec")
			secondary.color = CU.deccolor
			var/image/tertiary = image("icon" = 'icons/mob/suit.dmi', "icon_state" = "customcolonialcoat_lines")
			tertiary.color = CU.linescolor
			standing.overlays += base
			standing.overlays += secondary
			standing.overlays += tertiary

		else if (istype(wear_suit, /obj/item/clothing/suit/storage/jacket/customcolonial))
			var/obj/item/clothing/suit/storage/jacket/customcolonial/CU = wear_suit
			var/image/base = image("icon" = 'icons/mob/suit.dmi', "icon_state" = "customcolonial_jacket")
			base.color = CU.jacketcolor
			var/image/secondary = image("icon" = 'icons/mob/suit.dmi', "icon_state" = "customcolonial_cross")
			secondary.color = CU.crosscolor
			var/image/tertiary = image("icon" = 'icons/mob/suit.dmi', "icon_state" = "customcolonial_plain")
			standing.overlays += base
			standing.overlays += secondary
			standing.overlays += tertiary

		else if (istype(wear_suit, /obj/item/clothing/suit/storage/jacket/customtracksuit))
			var/obj/item/clothing/suit/storage/jacket/customtracksuit/CS = wear_suit
			if (!CS.uncolored)
				var/image/base = image("icon" = 'icons/mob/suit.dmi', "icon_state" = "customtracksuit_base")
				base.color = CS.basecolor
				var/image/secondary = image("icon" = 'icons/mob/suit.dmi', "icon_state" = "customtracksuit_lines")
				secondary.color = CS.linescolor
				standing.overlays += base
				standing.overlays += secondary
		else if (istype(wear_suit, /obj/item/clothing/suit/storage/jacket/wizard))
			var/obj/item/clothing/suit/storage/jacket/wizard/WZ = wear_suit
			var/image/base = image("icon" = 'icons/mob/suit.dmi', "icon_state" = "magic_boy_robe_decoration")
			base.color = WZ.house_colors
			standing.overlays += base
		if (wear_suit.blood_DNA)
			var/obj/item/clothing/suit/S = wear_suit
			var/image/bloodsies = image("icon" = species.blood_mask, "icon_state" = "[S.blood_overlay_type]blood")
			bloodsies.color = wear_suit.blood_color
			standing.overlays	+= bloodsies

		// Accessories - copied from uniform, BOILERPLATE because fuck this system.
		var/obj/item/clothing/suit/suit = wear_suit
		if (istype(suit) && suit.accessories.len)
			for (var/obj/item/clothing/accessory/A in suit.accessories)
				var/image/NI = A.get_mob_overlay()
				if (istype(A, /obj/item/clothing/accessory/custom))
					NI.color = A.color
				standing.overlays |= NI
		if (!istype(wear_suit, /obj/item/clothing/suit/armor/medieval/chainmail))
			overlays_standing[SUIT_LAYER]	= standing

///chainmail stuff, so it goes under the uniform

		if (wear_suit && istype(wear_suit, /obj/item/clothing/suit/armor/medieval/chainmail))
			overlays_standing[SURGERY_LEVEL] = standing


//fur coat hood

		if (wear_suit && istype(wear_suit, /obj/item/clothing/suit/storage/coat/fur))
			var/obj/item/clothing/suit/storage/coat/fur/WS = wear_suit
			if (WS.hood == TRUE)
				update_hair(1)
			else
				update_hair(1)
		else if (wear_suit && istype(wear_suit, /obj/item/clothing/suit/storage/coat/wise_tutor_robes))
			var/obj/item/clothing/suit/storage/coat/wise_tutor_robes/WS = wear_suit
			if(WS.hood == TRUE)
				update_hair(1)
			else
				update_hair(1)
		else if (wear_suit && istype(wear_suit, /obj/item/clothing/suit/storage/coat/arrogant_student_robes))
			var/obj/item/clothing/suit/storage/coat/arrogant_student_robes/WS = wear_suit
			if(WS.hood == TRUE)
				update_hair(1)
			else
				update_hair(1)
		else if (wear_suit && istype(wear_suit, /obj/item/clothing/suit/storage/coat/monk_robes))
			var/obj/item/clothing/suit/storage/coat/monk_robes/WS = wear_suit
			if(WS.hood == TRUE)
				update_hair(1)
			else
				update_hair(1)
	else
		overlays_standing[SUIT_LAYER]	= null
		update_inv_shoes(0)

	if (update_icons)   update_icons()

/mob/living/human/update_inv_pockets(var/update_icons=1)
	if (!update_icons)
		queue_overlay_redraw()
	if (l_store)

		l_store.screen_loc = find_inv_position(slot_l_store)
	if (r_store)

		r_store.screen_loc = find_inv_position(slot_r_store)
	if (update_icons)	update_icons()

/mob/living/human/update_inv_wear_mask(var/update_icons=1)
	if (!update_icons)
		queue_overlay_redraw()
	if ( wear_mask && ( istype(wear_mask, /obj/item/clothing/mask) || istype(wear_mask, /obj/item/clothing/accessory) || istype(wear_mask, /obj/item/weapon/grenade)) && !(head && head.flags_inv & HIDEMASK))


		wear_mask.screen_loc = find_inv_position(slot_wear_mask)

		var/image/standing
		if (wear_mask.icon_override)
			standing = image(icon = wear_mask.icon_override, icon_state = wear_mask.icon_state, layer = layer + 0.01)

		else
			standing = image(icon = body_build.mask_icon, icon_state = wear_mask.icon_state, layer = layer + 0.01)
		standing.color = wear_mask.color

		if ( !istype(wear_mask, /obj/item/clothing/mask/smokable/cigarette) && wear_mask.blood_DNA )
			var/image/bloodsies = image("icon" = species.blood_mask, "icon_state" = "maskblood")
			bloodsies.color = wear_mask.blood_color
			standing.overlays	+= bloodsies
		overlays_standing[FACEMASK_LAYER]	= standing
	else
		overlays_standing[FACEMASK_LAYER]	= null
	if (update_icons)   update_icons()


/mob/living/human/update_inv_back(var/update_icons=1)
	if (!update_icons)
		queue_overlay_redraw()
	if (back)
		back.screen_loc = find_inv_position(slot_back)
		//determine the icon to use
		var/icon/overlay_icon
		if (back.icon_override)
			overlay_icon = back.icon_override
		else if (back.item_icons && (slot_back_str in back.item_icons))
			overlay_icon = back.item_icons[slot_back_str]
		else
			overlay_icon = body_build.backpack_icon

		//determine state to use
		var/overlay_state = back.icon_state
		if (back.item_state_slots && back.item_state_slots[slot_back_str])
			overlay_state = back.item_state_slots[slot_back_str]
		overlay_state = back.sprite_state_for(overlay_icon, overlay_state)
		//apply color
		var/image/standing = image(icon = overlay_icon, icon_state = overlay_state, layer = layer+0.02)
		standing.color = back.color
		// A restyled bag (bag_styling.dm) draws its dyed fabric, straps and trim.
		if (back.bag_style)
			standing.overlays += bag_style_layers(back, TRUE)

		overlays_standing[BACK_LAYER]	= standing
	else
		overlays_standing[BACK_LAYER] = null

	if (update_icons)
		update_icons()

////////////SHOULDER
/mob/living/human/update_inv_shoulder(var/update_icons=1)
	if (!update_icons)
		queue_overlay_redraw()
	if (shoulder)
		shoulder.screen_loc = find_inv_position(slot_shoulder)
		//determine the icon to use
		var/icon/overlay_icon_shoulder
		if (shoulder.icon_override)
			overlay_icon_shoulder = shoulder.icon_override
		else if (shoulder.item_icons && (slot_shoulder_str in shoulder.item_icons))
			overlay_icon_shoulder = shoulder.item_icons[slot_shoulder_str]
		else
			overlay_icon_shoulder = body_build.shoulder_icon

		//determine state to use
		var/overlay_state_shoulder = shoulder.icon_state
		if (shoulder.item_state_slots && shoulder.item_state_slots[slot_shoulder_str])
			overlay_state_shoulder = shoulder.item_state_slots[slot_shoulder_str]
		overlay_state_shoulder = shoulder.sprite_state_for(overlay_icon_shoulder, overlay_state_shoulder)


		//apply color
		var/image/standing2 = image(icon = overlay_icon_shoulder, icon_state = overlay_state_shoulder, layer = layer+0.03)
		standing2.color = shoulder.color
		//create the image
		overlays_standing[SHOULDER_LAYER] = standing2
	else
		overlays_standing[SHOULDER_LAYER] = null

	if (update_icons)
		update_icons()


/mob/living/human/update_inv_handcuffed(var/update_icons=1)
	if (!update_icons)
		queue_overlay_redraw()
	if (handcuffed)
		drop_r_hand()
		drop_l_hand()
		stop_pulling()	//TODO: should be handled elsewhere

		var/image/standing
		if (handcuffed.icon_override)
			standing = image(icon = handcuffed.icon_override, icon_state = "handcuff1")

		else
			standing = image(icon = body_build.misk_icon, icon_state = "handcuff1")
		overlays_standing[HANDCUFF_LAYER] = standing

	else
		overlays_standing[HANDCUFF_LAYER]	= null
	if (update_icons)   update_icons()

/mob/living/human/update_inv_legcuffed(var/update_icons=1)
	if (!update_icons)
		queue_overlay_redraw()
	if (legcuffed)

		var/image/standing
		if (legcuffed.icon_override)
			standing = image(icon = legcuffed.icon_override, icon_state = "legcuff1")

		else
			standing = image(icon = body_build.misk_icon, icon_state = "legcuff1")
		overlays_standing[LEGCUFF_LAYER] = standing

		if (m_intent != "walk")
			m_intent = "walk"
			//if (hud_used && hud_used.move_intent)
			//	hud_used.move_intent.icon_state = "walking"

	else
		overlays_standing[LEGCUFF_LAYER]	= null
	if (update_icons)   update_icons()


/mob/living/human/update_inv_r_hand(var/update_icons=1)
	if (!update_icons)
		queue_overlay_redraw()
	if (r_hand)
		r_hand.screen_loc = find_inv_position(slot_r_hand)
		//determine icon state to use
		var/t_state
		if (r_hand.item_state_slots && r_hand.item_state_slots[slot_r_hand_str])
			t_state = r_hand.item_state_slots[slot_r_hand_str]
		else if (r_hand.item_state)
			t_state = r_hand.item_state
		else
			t_state = r_hand.icon_state

		//determine icon to use
		var/icon/t_icon
		if (r_hand.item_icons && (slot_r_hand_str in r_hand.item_icons))
			t_icon = r_hand.item_icons[slot_r_hand_str]
		else if (r_hand.icon_override)
			t_state += "_r"
			t_icon = r_hand.icon_override
		else
			t_icon = INV_R_HAND_DEF_ICON
		if (t_icon != r_hand.icon_override)
			t_state = r_hand.sprite_state_for(t_icon, t_state)

		if (held_shown_small(r_hand) && !icon_has_state(t_icon, t_state))
			t_icon = held_drink_icon(r_hand, TRUE)
			t_state = ""

		//apply color
		var/image/standing = image(icon = t_icon, icon_state = t_state, layer = layer+0.02)
		standing.color = r_hand.color
		r_hand.add_held_underlay(standing, t_icon, t_state, layer)

		overlays_standing[R_HAND_LAYER] = standing

		if (istype(r_hand, /obj/item/weapon/soviet_flag))
			var/image/top = image('icons/mob/items/righthand.dmi',"sov_flag_top", pixel_y = 32)
			standing.overlays += top

		if (handcuffed) drop_r_hand() //this should be moved out of icon code
	else
		overlays_standing[R_HAND_LAYER] = null

	if (update_icons) update_icons()


/mob/living/human/update_inv_l_hand(var/update_icons=1)
	if (!update_icons)
		queue_overlay_redraw()
	if (l_hand)
		var/new_screen_loc = find_inv_position(slot_l_hand)
		if (new_screen_loc)
			l_hand.screen_loc = new_screen_loc
		l_hand.screen_loc = find_inv_position(slot_l_hand)


		//determine icon state to use
		var/t_state
		if (l_hand.item_state_slots && l_hand.item_state_slots[slot_l_hand_str])
			t_state = l_hand.item_state_slots[slot_l_hand_str]
		else if (l_hand.item_state)
			t_state = l_hand.item_state
		else
			t_state = l_hand.icon_state

		//determine icon to use
		var/icon/t_icon
		if (l_hand.item_icons && (slot_l_hand_str in l_hand.item_icons))
			t_icon = l_hand.item_icons[slot_l_hand_str]
		else if (l_hand.icon_override)
			t_state += "_l"
			t_icon = l_hand.icon_override
		else
			t_icon = INV_L_HAND_DEF_ICON
		if (t_icon != l_hand.icon_override)
			t_state = l_hand.sprite_state_for(t_icon, t_state)

		if (held_shown_small(l_hand) && !icon_has_state(t_icon, t_state))
			t_icon = held_drink_icon(l_hand, FALSE)
			t_state = ""

		//apply color
		var/image/standing = image(icon = t_icon, icon_state = t_state, layer = layer+0.02)
		standing.color = l_hand.color
		l_hand.add_held_underlay(standing, t_icon, t_state, layer)

		overlays_standing[L_HAND_LAYER] = standing

		if (istype(l_hand, /obj/item/weapon/soviet_flag))
			var/image/top = image('icons/mob/items/lefthand.dmi',"sov_flag_top", pixel_y = 32)
			standing.overlays += top

		if (handcuffed) drop_l_hand() //This probably should not be here
	else
		overlays_standing[L_HAND_LAYER] = null

	if (update_icons) update_icons()

//this actually also handles other over-mob overlays like the water wading overlays
/mob/living/human/update_fire(var/update_icons=1)
	if (!update_icons)
		queue_overlay_redraw()
	overlays_standing[FIRE_LAYER] = null
	overlays_standing[WATER_LAYER] = null
	if (on_fire)
		overlays_standing[FIRE_LAYER] = image("icon"='icons/mob/OnFire.dmi', "icon_state"="Standing", "layer"=FIRE_LAYER)

	apply_water_mask()
	if (update_icons)
		update_icons()

/mob/living/human/proc/apply_water_mask()
	// A step into, out of or between depths slides the line instead (water_line_slide.dm).
	if (water_line_slide_apply())
		return
	var/icon/mask_icon = get_water_mask_icon()
	// A body drawn to a hidden picture (creature_depth.dm) is one group there, which one filter cuts. The client
	// makes three small pictures for each filter, over twenty for somebody dressed when every image has its own.
	var/as_one = creature_depth_hidden
	if (mask_icon)
		filters = null
		// Each owner receives its own copy of the unattached filter.
		var/mask_filter = filter(type="alpha", icon=mask_icon, flags=MASK_INVERSE)
		filters += mask_filter
		for(var/over in overlays_standing)
			var/image/img = over
			if(img)
				img.filters = null
				if(!as_one)
					img.filters += mask_filter
		turn_out_raise_mask(mask_icon) // crew in a turret hatch show from the chest up (vehicle_turn_out.dm)
	else
		filters = null
		clear_overlay_filters()
		if (plane==FLOOR_PLANE)
			plane=GAME_PLANE
	apply_footwear_water_mask(as_one ? null : mask_icon)
	set_water_click_area(mask_icon ? TRUE : FALSE)

/// Cuts a wading body at the water as one picture while depth images show it, and image by image again after that.
/mob/living/human/creature_depth_hid()
	..()
	if (!water_line_last)
		return
	apply_water_mask()
	if (icon_update)
		update_icons()

// The water mask filter also hides the submerged body from the mouse, so a
// swimmer was missing from the right-click menu and hard to click. While masked,
// the whole tile counts as the mob (mouse_opacity 2). Only an opacity of 1 is
// changed, so a deliberately unclickable mob stays unclickable.
/mob/living/human/var/tmp/water_click_padded = FALSE
/mob/living/human/proc/set_water_click_area(var/padded)
	if (padded)
		if (!water_click_padded && mouse_opacity == 1)
			mouse_opacity = 2
			water_click_padded = TRUE
	else if (water_click_padded)
		water_click_padded = FALSE
		if (mouse_opacity == 2)
			mouse_opacity = 1

// Highest icon-y (1 = bottom row) under the water line for each mask state.
/mob/living/human/proc/water_click_line()
	return water_line_height(water_mask_state())

// A swimmer's own left-click on the water below their waterline acts on the
// water, as it did before the padding, so filling or drinking from the tile
// they stand in still works. Everyone else clicks the swimmer.
/mob/living/human/Click(var/location, var/control, var/params)
	if (water_click_padded && usr == src && !lying && isturf(loc))
		var/list/P = params2list(params)
		var/click_y = text2num(P["icon-y"])
		if (click_y && click_y <= water_click_line())
			var/turf/T = loc
			return T.Click(T, control, params)
	return ..()

// The beach.dmi state that hides the submerged part of the body, or null on dry ground.
/mob/living/human/proc/water_mask_state()
	// A gunner standing up through a vehicle's roof hatch shows only above it (vehicle_conversions.dm).
	var/hatch = gun_hatch_mask_state()
	if (hatch)
		return hatch
	if (drowning || water_overlay)
		var/turf/D = get_turf(src)
		// Determine mask state based on water type and depth
		var/mask_state = "seashallow_over2"  // Default: chest height
		if (istype(D, /turf/floor/sub_deck))
			var/turf/floor/sub_deck/sub_turf = D
			if (sub_turf.water_depth > 0)
				mask_state = "seashallow_over1"
				if(sub_turf.water_depth >= 100)
					mask_state = "seashallow_over3"
				else if(sub_turf.water_depth >= 30)
					mask_state = "seashallow_over2"
			else
				return null
		else if (drowning)
			mask_state = "seashallow_over3"  // Deep water - fully submerged
		else if (!istype(D, /turf/floor/beach/water) && !istype(D, /turf/floor/trench/flooded))
			// River floodwater over land (flood_effects.dm).
			switch (flood_band_at(D))
				if (FLOOD_BAND_KNEE)
					mask_state = "seashallow_over1"
				if (FLOOD_BAND_WAIST)
					mask_state = "seashallow_over2"
				if (FLOOD_BAND_DEEP)
					mask_state = "seashallow_over3"
		return mask_state
	return null

/mob/living/human/proc/get_water_mask_icon()
	var/hatch = gun_hatch_mask_state()
	if (hatch)
		return icon('icons/obj/vehicles/vehicle_maintenance.dmi', hatch)
	var/mask_state = water_mask_state()
	return mask_state ? icon('icons/turf/beach.dmi', mask_state) : null

// Life() calls this once a second. It used to redraw every overlay each time; now
// it redraws when the fire or water state changed or a redraw is still owed, and
// otherwise only once in LIFE_OVERLAY_BACKSTOP ticks as a safety net.
#define LIFE_OVERLAY_BACKSTOP 30
/mob/living/human/proc/life_water_refresh()
	var/state = "[on_fire ? 1 : 0]|[water_mask_state()]"
	if (state != life_water_state || overlays_dirty || !(life_tick % LIFE_OVERLAY_BACKSTOP))
		life_water_state = state
		update_fire(1)
		human_tile_slide_redraw() // a walker stays on its step slide through the redraw (subtile_movement.dm)
	else
		update_posture_transform()
		// A mount's icon has always followed its rider's redraw; keep that.
		if (riding && riding_mob)
			riding_mob.update_icons()
#undef LIFE_OVERLAY_BACKSTOP

/mob/living/human/proc/apply_footwear_water_mask(var/icon/mask_icon)
	var/image/footwear = overlays_standing[SHOES_LAYER]
	if (!footwear)
		return
	footwear.filters = null
	if (mask_icon)
		// Filter the boot and its nested shoeblood (also used for brown mud)
		// as one composite. Filtering the parent alone leaves the stain visible.
		footwear.appearance_flags |= KEEP_TOGETHER
		footwear.filters += filter(type="alpha", icon=mask_icon, flags=MASK_INVERSE)
	else
		footwear.appearance_flags &= ~KEEP_TOGETHER

/mob/living/human/proc/clear_overlay_filters()
	for(var/over in overlays_standing)
		var/image/img = over
		if(img)
			img.filters = null

/mob/living/human/proc/update_surgery(var/update_icons=1)
	if (!update_icons)
		queue_overlay_redraw()
	overlays_standing[SURGERY_LEVEL] = null
	var/obj/item/organ/external/last_open_organ
	for (var/obj/item/organ/external/E in organs)
		if (E.open)
			last_open_organ = E

	var/image/total
	if (last_open_organ)
		total = image("icon"='icons/mob/surgery.dmi', "icon_state"="[last_open_organ.name][round(last_open_organ.open)]", "layer"=-SURGERY_LEVEL)
	else
		total = new

	if (disease == TRUE)
		if (disease_type == "plague")
			if (disease_progression >= 1 && disease_progression < 90)
				total.overlays += image(icon = 'icons/mob/human_races/masks/sickness.dmi', icon_state="human_pestilence1")
			else if (disease_progression >= 90 && disease_progression < 180)
				total.overlays += image(icon = 'icons/mob/human_races/masks/sickness.dmi', icon_state="human_pestilence2")
			else if (disease_progression >= 180)
				total.overlays += image(icon = 'icons/mob/human_races/masks/sickness.dmi', icon_state="human_pestilence3")
		else if (disease_type == "typhus")
			if (disease_progression >= 1 && disease_progression < 120)
				total.overlays += image(icon = 'icons/mob/human_races/masks/sickness.dmi', icon_state="rash1")
			else if (disease_progression >= 120)
				total.overlays += image(icon = 'icons/mob/human_races/masks/sickness.dmi', icon_state="rash2")
	if (start_to_rot == TRUE)
		if (rotting_stage == 1)
			total.overlays += image(icon = 'icons/mob/human_races/masks/sickness.dmi', icon_state="rotting1")
		else if (rotting_stage == 2)
			total.overlays += image(icon = 'icons/mob/human_races/masks/sickness.dmi', icon_state="rotting2")

	overlays_standing[SURGERY_LEVEL] = total
	if (update_icons)   update_icons()

/mob/living/human/proc/update_bandaging(var/update_icons=1)
	if (!update_icons)
		queue_overlay_redraw()
	var/image/DD = image(icon='icons/mob/human_races/masks/bandages_human.dmi', icon_state="")
	for (var/obj/item/organ/external/O in organs)
		if (O.is_stump())
			continue
		if (O.wounds.len == 0)
			continue
		for (var/datum/wound/W in O.wounds)
			if (!W.bandaged)
				continue
			var/applied_at = W.bandaged_at
			if (isnull(applied_at))
				applied_at = W.created
			if (applied_at + 4800 >= world.time)
				DD.overlays += image(icon='icons/mob/human_races/masks/bandages_human.dmi', icon_state="[O.limb_name]b")
	overlays_standing[BANDAGES_LAYER] = DD
	if (update_icons)   update_icons()
//Human Overlays Indexes/////////
// The figure the Haircut window draws styles on, as one picture: the top row is
// everything under the hair, the bottom row what sits over it, each facing
// south, east, north and west. Hair, headwear, masks and held things are left
// out. Reads the drawn overlays; changes nothing on the body.
/mob/living/human/proc/grooming_body_sheet()
	var/list/dirs = grooming_sheet_dirs()
	var/icon/sheet = grooming_blank_sheet(32 * dirs.len, 64)
	// A worn pack is drawn over the hair in game (update_inv_back raises it).
	var/list/over_layers = list(BACK_LAYER, EARS_LAYER, BANDAGES_LAYER, SHOULDER_LAYER)
	for (var/d = 1 to dirs.len)
		var/x = (d - 1) * 32 + 1
		if (stand_icon)
			sheet.Blend(icon(stand_icon, dir = dirs[d]), ICON_OVERLAY, x, 33)
		for (var/layer = 1 to overlays_standing.len)
			var/image/I = overlays_standing[layer]
			if (!istype(I))
				continue
			if (layer in over_layers)
				sheet.Blend(getFlatIcon(I, dirs[d], always_use_defdir = TRUE), ICON_OVERLAY, x, 1)
			else if (layer < HAIR_LAYER)
				sheet.Blend(getFlatIcon(I, dirs[d], always_use_defdir = TRUE), ICON_OVERLAY, x, 33)
	return sheet


/// Returns which piece of a dancing body (dancing.dm) standing overlay number n is drawn with: "head", "l_fore", "r_fore", or "body" for what is cut up with the body.
/proc/dance_overlay_part(n)
	switch (n)
		if (EYES_LAYER, GLASSES_LAYER, HAIR_LAYER, EARS_LAYER, FACEMASK_LAYER, HEAD_LAYER)
			return "head"
		if (L_HAND_LAYER)
			return "l_fore"
		if (R_HAND_LAYER)
			return "r_fore"
	return "body"

/// Returns the uniform and suit overlays, the ones that can hang down as a skirt.
/mob/living/human/proc/dance_skirt_overlays()
	return list(overlays_standing[UNIFORM_LAYER], overlays_standing[SUIT_LAYER])

#undef MUTATIONS_LAYER
#undef DAMAGE_LAYER
#undef SURGERY_LEVEL
#undef UNIFORM_LAYER
#undef ID_LAYER
#undef SHOES_LAYER
#undef GLOVES_LAYER
#undef EARS_LAYER
#undef SUIT_LAYER
#undef GLASSES_LAYER
#undef FACEMASK_LAYER
#undef BELT_LAYER
#undef SUIT_STORE_LAYER
#undef BACK_LAYER
#undef SHOULDER_LAYER
#undef HAIR_LAYER
#undef HEAD_LAYER
#undef BANDAGES_LAYER
#undef HANDCUFF_LAYER
#undef LEGCUFF_LAYER
#undef L_HAND_LAYER
#undef R_HAND_LAYER
#undef TARGETED_LAYER
#undef FIRE_LAYER
#undef OVEREFFECTS_LAYER
#undef WATER_LAYER
#undef TOTAL_LAYERS
