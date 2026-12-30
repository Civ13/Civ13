//Sound environment defines. Reverb preset for sounds played in an area, see sound datum reference for more.
#define FOREST 15
#define UNDERWATER 22
#define DRUGGED 23
#define DIZZY 24
#define PSYCHOTIC 25

// The sound tables below are filled by build_sound_tables() so their contents stay out of
// the world's global initialiser (BYOND caps its size; see civ13-global-init-limit).
var/global/sound_tables_built = build_sound_tables()

var/list/shatter_sound
var/list/explosion_sound
var/list/spark_sound
var/list/rustle_sound
var/list/punch_sound
var/list/swing_hit_sound
var/list/stab_sound
var/list/slash_sound
var/list/page_sound
var/list/miss_sound
var/list/ric_sound
var/list/laser_ric_sound
var/list/bullet_hit_object_sound
var/list/casing_sound
var/list/trauma_sound
var/list/chop_sound
var/list/platingfootsteps
var/list/erikafootsteps
var/list/grassfootsteps
var/list/roadfootsteps
var/list/dirtfootsteps
var/list/waterfootsteps
var/list/sandfootsteps
var/list/woodfootsteps
var/list/carpetfootsteps
var/list/snowfootsteps
var/list/icefootsteps

var/list/eat
var/list/drink

var/list/artillery_out
var/list/artillery_in
var/list/artillery_out_distance
var/list/artillery_in_distance

var/list/loaded_voice
var/list/pen_voice
var/list/ric_voice
var/list/track_voice

var/list/radio_chatter

var/list/doorknock_sounds

/// emote sounds from InterBay
var/list/cough_sounds_male

var/list/cry_sounds_male

var/list/laugh_sounds_male

var/list/chuckle_sounds_male

var/list/yawn_sounds_male

var/list/sigh_sounds_male

var/list/sneeze_sounds_male

var/list/cough_sounds_female

var/list/cry_sounds_female

var/list/gasp_sounds_male

var/list/gasp_sounds_female

var/list/laugh_sounds_female

var/list/chuckle_sounds_female

var/list/yawn_sounds_female

var/list/sigh_sounds_female

var/list/sneeze_sounds_female

var/list/medic_sounds
var/list/medic_hurt_sounds

var/list/charge_sounds_eng
var/list/charge_sounds_pir
var/list/charge_sounds_ind
var/list/charge_sounds_pt
var/list/charge_sounds_fr
var/list/charge_sounds_sp
var/list/charge_sounds_nl
var/list/charge_sounds_it
var/list/charge_sounds_ro
var/list/charge_sounds_jp
var/list/charge_sounds_ru
var/list/charge_sounds_gr
var/list/charge_sounds_ar
var/list/charge_sounds_chechen
var/list/charge_sounds_ge
var/list/charge_sounds_crusader
var/list/charge_sounds_vi
var/list/charge_sounds_us
var/list/charge_sounds_fp
var/list/charge_sounds_isr
var/list/charge_sounds_fin
var/list/charge_sounds_orc
var/list/charge_sounds_wolfman
var/list/charge_sounds_ant
var/list/charge_sounds_crab
var/list/charge_sounds_lizard
var/list/charge_sounds_gorilla
var/list/charge_sounds_african
var/list/charge_sounds_iranian
var/list/charge_sounds_bluefaction
var/list/charge_sounds_redfaction
var/list/charge_sounds_police
var/list/charge_sounds_rurobbers
var/list/charge_sounds_grove
var/list/charge_sounds_ballas
/// generic charge sounds from cm
var/list/charge_sounds_generic_male
var/list/charge_sounds_generic_female
// pain, etc sounds from Interbay

/// Plays soundin from source to nearby listeners at volume vol, with optional frequency variation, extra range and falloff.
/proc/playsound(var/atom/source, soundin, vol as num, vary, extrarange as num, falloff, var/is_global, var/list/excluded = list(), footstep_storey = null)

	var/requested = soundin // the sound's name, before it becomes a file
	soundin = get_sfx(soundin) // same sound for everyone

	if (isarea(source))
		error("[source] is an area and is trying to make the sound: [soundin]")
		return

	var/frequency = get_rand_frequency() // Same frequency for everybody
	var/turf/turf_source = get_turf(source)

	echofiends_hear(turf_source, 15)
	outbreak_sound(source, vol, extrarange)

	var/list/players_who_heard = list()
 	// Looping through the player list has the added bonus of working for mobs inside containers
	for (var/P in sound_listeners())
		var/mob/M = P

		if (isnewplayer(M) && istype(source))
			continue

		if (!M || (!M.client && !discord_play_session(M)))
			continue

		if (excluded.Find(M))
			continue

		var/distance = get_dist(M, turf_source)
		if (distance <= ((7 * 3) + extrarange))
			var/turf/T = get_turf(M)
			if (T && T.z == turf_source.z)
				var/floors = 0
				if (!isnull(footstep_storey) && (length(loft_pieces) || aloft_any()))
					floors = storey_footstep_barriers(turf_source, footstep_storey, T, storey_of(M))
				if (floors < 0)
					continue
				if (floors)
					var/heard_volume = storey_footstep_volume(vol, distance, floors)
					if (!heard_volume)
						continue
					// Through boards, play a diffuse thud, not a positional clue for the exact tile.
					M.playsound_local(null, 'sound/effects/thud.ogg', heard_volume, vary, frequency, falloff, is_global)
				else
					M.playsound_local(turf_source, soundin, storey_sound_volume(M, source, vol), vary, frequency, falloff, is_global)
				players_who_heard += M

	// Agent characters have no client to play it to; they note it instead.
	if (agent_characters.len && turf_source)
		agent_hear_sound(turf_source, requested, soundin, vol, extrarange, excluded, footstep_storey)

	return players_who_heard

// A local performance is strongest at its source, a quarter as loud at
// the last audible tile, and silent past its configured reach. Clients use
// this percentage for audio played in their chat browser.
/// Returns the volume percent for a performance heard at distance within reach, or 0 if out of range.
/proc/local_performance_volume(distance, reach)
	if (distance < 0 || reach <= 0 || distance > reach)
		return 0
	return round(100 - (75 * distance / reach))

var/const/FALLOFF_SOUNDS = 0.5

/// Plays soundin only to this mob as if from turf_source. Does nothing without a player to hear it or if deafened.
/mob/proc/playsound_local(var/turf/turf_source, soundin, vol as num, vary, frequency, falloff, is_global)
	var/datum/agent_character/discord/play = client ? null : discord_play_session(src)
	if ((!client && !play) || ear_deaf > 0)
		return
	if (!vol || vol <= 0)
		return
	soundin = get_sfx(soundin)
	var/distance = -1

	var/sound/S = sound(soundin)
	S.wait = FALSE //No queue
	S.channel = FALSE //Any channel
	S.volume = vol
	S.environment = -1
	if (vary)
		if (frequency)
			S.frequency = frequency
		else
			S.frequency = get_rand_frequency()

	if (isturf(turf_source))
		// 3D sounds, the technology is here!
		var/turf/T = get_turf(src)

		//sound volume falloff with distance
		distance = get_dist(T, turf_source)

		// multiplicative falloff to add on top of natural audio falloff
		// this is louder now, because it should be louder than war ambience - Kachnov
		S.volume = max(0, S.volume - max(distance - 7, 0) * 1.5)

		// if you're in a different type of area (fake z levels) the sound will only be half as loud - Kachnov
		if (S.volume > 0)
			var/area/source_area = get_area(turf_source)
			var/area/my_area = get_area(T)
			if (source_area.is_void_area != my_area.is_void_area)
				S.volume = ceil(S.volume/2)

		if (S.volume <= 0)
			return	//no volume means no sound

		var/dx = turf_source.x - T.x // Hearing from the right/left
		S.x = dx
		var/dz = turf_source.y - T.y // Hearing from infront/behind
		S.z = dz
		// The y value is for above your head, but there is no ceiling in 2d spessmens.
		S.y = TRUE
		S.falloff = (falloff ? falloff : FALLOFF_SOUNDS)

	if (!is_global)

		if (istype(src,/mob/living/))
			var/mob/living/M = src
			if (M.hallucination)
				S.environment = PSYCHOTIC
			else if (M.druggy)
				S.environment = DRUGGED
			else if (M.drowsyness)
				S.environment = DIZZY
			else if (M.confused)
				S.environment = DIZZY
			else if (M.sleeping)
				S.environment = UNDERWATER
			else
				var/area/A = get_area(src)
				S.environment = A.sound_env
		else
			var/area/A = get_area(src)
			S.environment = A.sound_env

	if (distance > 30)
		S.environment = UNDERWATER

	if (play)
		play.hear_file(S)
	else
		src << S

/// Returns a random sound frequency in the range suited to the game's sound files.
/proc/get_rand_frequency()
	return rand(32000, 55000) //Frequency stuff only works with 45kbps oggs.

/// Resolves a runtime on-disk sound path (such as "sound/ambience/desert.ogg") to a cached file() handle
/// without compiling multi-MB ambient or rare effect OGGs into civ13.rsc. Falls back to path when absent.
/proc/civ13_sound_file(path)
	if (!istext(path) || !length(path))
		return path
	var/static/list/sound_cache
	if (!sound_cache)
		sound_cache = list()
	var/cached = sound_cache[path]
	if (!isnull(cached))
		return cached == FALSE ? path : cached
	if (fexists(path))
		var/resolved = file(path)
		sound_cache[path] = resolved
		return resolved
	sound_cache[path] = FALSE
	return path

/// Resolves a sound name or list of names to the actual sound file.
/proc/get_sfx(soundin)
	if (islist(soundin))
		soundin = pick(soundin)
	if (istext(soundin))
		switch(soundin)
			if ("shatter") soundin = pick(shatter_sound)
			if ("explosion") soundin = pick(explosion_sound)
			if ("sparks") soundin = pick(spark_sound)
			if ("rustle") soundin = pick(rustle_sound)
			if ("punch") soundin = pick(punch_sound)
			if ("swing_hit") soundin = pick(swing_hit_sound)
			if ("slash_sound") soundin = pick(slash_sound)
			if ("stab_sound") soundin = pick(stab_sound)
			if ("pageturn") soundin = pick(page_sound)
			if ("miss_sound") soundin = pick(miss_sound)
			if ("ric_sound") soundin = pick(ric_sound)
			if ("laser_ric_sound") soundin = pick(laser_ric_sound)
			if ("hitobject") soundin = pick(bullet_hit_object_sound)
			if ("trauma") soundin = pick(trauma_sound)
			if ("chop") soundin = pick(chop_sound)
			if ("platingfootsteps") soundin = pick(platingfootsteps)
			if ("erikafootsteps") soundin = pick(erikafootsteps)
			if ("grassfootsteps") soundin = pick(grassfootsteps)
			if ("dirtfootsteps") soundin = pick(dirtfootsteps)
			if ("waterfootsteps") soundin = pick(waterfootsteps)
			if ("sandfootsteps") soundin = pick(sandfootsteps)
			if ("woodfootsteps") soundin = pick(woodfootsteps)
			if ("carpetfootsteps") soundin = pick(carpetfootsteps)
			if ("snowfootsteps") soundin = pick(snowfootsteps)
			if ("roadfootsteps") soundin = pick(roadfootsteps)
			if ("icefootsteps") soundin = pick(icefootsteps)
			if ("doorknock") soundin = pick(doorknock_sounds)
			if ("artillery_out") soundin = pick(artillery_out)
			if ("artillery_in") soundin = pick(artillery_in)
			if ("artillery_out_distance") soundin = pick(artillery_out_distance)
			if ("artillery_in_distance") soundin = pick(artillery_in_distance)

			if ("loaded_voice") soundin = pick(loaded_voice)
			if ("pen_voice") soundin = pick(pen_voice)
			if ("ric_voice") soundin = pick(ric_voice)
			if ("track_voice") soundin = pick(track_voice)

			if ("drink") soundin = pick(drink)
			if ("eat") soundin = pick(eat)

			if ("radio_chatter") soundin = pick(radio_chatter)

			// emote sounds from InterBay
			if ("cough_male")
				soundin = pick(cough_sounds_male)
			if ("cry_male")
				soundin = pick(cry_sounds_male)
			if ("laugh_male")
				soundin = pick(laugh_sounds_male)
			if ("chuckle_male")
				soundin = pick(chuckle_sounds_male)
			if ("yawn_male")
				soundin = pick(yawn_sounds_male)
			if ("sigh_male")
				soundin = pick(sigh_sounds_male)
			if ("sneeze_male")
				soundin = pick(sneeze_sounds_male)
			if ("gasp_male")
				soundin = pick(gasp_sounds_male)
			if ("gasp_female")
				soundin = pick(gasp_sounds_female)
			if ("cough_female")
				soundin = pick(cough_sounds_female)
			if ("cry_female")
				soundin = pick(cry_sounds_female)
			if ("laugh_female")
				soundin = pick(laugh_sounds_female)
			if ("chuckle_female")
				soundin = pick(chuckle_sounds_female)
			if ("yawn_female")
				soundin = pick(yawn_sounds_female)
			if ("sigh_female")
				soundin = pick(sigh_sounds_female)
			if ("sneeze_female")
				soundin = pick(sneeze_sounds_female)

			if ("medic")
				soundin = pick(medic_sounds)
			if ("medic_hurt")
				soundin = pick(medic_hurt_sounds)

			if ("charge_BRITISH")
				soundin = pick(charge_sounds_eng)
			if ("charge_PIRATES")
				soundin = pick(charge_sounds_pir)
			if ("charge_CIVILIAN")
				soundin = pick(charge_sounds_eng)
			if ("charge_INDIANS")
				soundin = pick(charge_sounds_ind)
			if ("charge_PORTUGUESE")
				soundin = pick(charge_sounds_pt)
			if ("charge_FRENCH")
				soundin = pick(charge_sounds_fr)
			if ("charge_SPANISH")
				soundin = pick(charge_sounds_sp)
			if ("charge_DUTCH")
				soundin = pick(charge_sounds_nl)
			if ("charge_ITALIAN")
				soundin = pick(charge_sounds_it)
			if ("charge_JAPANESE")
				soundin = pick(charge_sounds_jp)
			if ("charge_RUSSIAN")
				soundin = pick(charge_sounds_ru)
			if ("charge_FINNISH")
				soundin = pick(charge_sounds_fin)
			if ("charge_CHECHEN")
				soundin = pick(charge_sounds_chechen)
			if ("charge_GREEK")
				soundin = pick(charge_sounds_gr)
			if ("charge_ROMAN")
				soundin = pick(charge_sounds_ro)
			if ("charge_GERMAN")
				soundin = pick(charge_sounds_ge)
			if ("charge_ARAB")
				soundin = pick(charge_sounds_ar)
			if ("charge_CRUSADER")
				soundin = pick(charge_sounds_crusader)
			if ("charge_VIETNAMESE")
				soundin = pick(charge_sounds_vi)
			if ("charge_AMERICAN")
				soundin = pick(charge_sounds_us)
			if ("charge_FILIPINO")
				soundin = pick(charge_sounds_fp)
			if ("charge_ENGLISH")
				soundin = pick(charge_sounds_us)
			if ("charge_ISRAELI")
				soundin = pick(charge_sounds_isr)
			if ("charge_ORC")
				soundin = pick(charge_sounds_orc)
			if ("charge_WOLFMAN")
				soundin = pick(charge_sounds_wolfman)
			if ("charge_ANT")
				soundin = pick(charge_sounds_ant)
			if ("charge_CRAB")
				soundin = pick(charge_sounds_crab)
			if ("charge_LIZARD")
				soundin = pick(charge_sounds_lizard)
			if ("charge_GORILLA")
				soundin = pick(charge_sounds_gorilla)
			if ("charge_AFRICAN")
				soundin = pick(charge_sounds_african)
			if ("charge_IRANIAN")
				soundin = pick(charge_sounds_iranian)
			if ("charge_BLUEFACTION")
				soundin = pick(charge_sounds_bluefaction)
			if ("charge_REDFACTION")
				soundin = pick(charge_sounds_redfaction)
			if ("charge_POLICE")
				soundin = pick(charge_sounds_police)
			if ("charge_RUROBBERS")
				soundin = pick(charge_sounds_rurobbers)
			if ("charge_GROVE")
				soundin = pick(charge_sounds_grove)
			if ("charge_BALLAS")
				soundin = pick(charge_sounds_ballas)
			// generic charges from cm
			if ("charge_GENERIC_male")
				soundin = pick(charge_sounds_generic_male)
			if ("charge_GENERIC_female")
				soundin = pick(charge_sounds_generic_female)
		if (istext(soundin) && findtext(soundin, "sound/") == 1)
			soundin = civ13_sound_file(soundin)
	return soundin


/proc/build_sound_tables()
	shatter_sound = list('sound/effects/Glassbr1.ogg','sound/effects/Glassbr2.ogg','sound/effects/Glassbr3.ogg')
	explosion_sound = list('sound/effects/explosion1.ogg','sound/effects/Explosion2.ogg','sound/effects/explosion3.ogg','sound/effects/explosion4.ogg','sound/effects/explosion5.ogg','sound/effects/explosion6.ogg')
	spark_sound = list('sound/effects/sparks1.ogg','sound/effects/sparks2.ogg','sound/effects/sparks3.ogg','sound/effects/sparks4.ogg')
	rustle_sound = list('sound/effects/rustle1.ogg','sound/effects/rustle2.ogg','sound/effects/rustle3.ogg','sound/effects/rustle4.ogg','sound/effects/rustle5.ogg')
	punch_sound = list('sound/weapons/punch1.ogg','sound/weapons/punch2.ogg','sound/weapons/punch3.ogg', 'sound/weapons/punch4.ogg')
	swing_hit_sound = list('sound/weapons/genhit1.ogg', 'sound/weapons/genhit2.ogg', 'sound/weapons/genhit3.ogg')
	stab_sound = list('sound/weapons/stab1.ogg', 'sound/weapons/stab2.ogg', 'sound/weapons/stab3.ogg')
	slash_sound = list('sound/weapons/slash1.ogg','sound/weapons/slash2.ogg','sound/weapons/slash3.ogg')
	page_sound = list('sound/effects/pageturn1.ogg', 'sound/effects/pageturn2.ogg','sound/effects/pageturn3.ogg')
	miss_sound = list ('sound/weapons/guns/misc/miss.ogg','sound/weapons/guns/misc/miss2.ogg','sound/weapons/guns/misc/miss3.ogg','sound/weapons/guns/misc/miss4.ogg')
	ric_sound = list ('sound/weapons/guns/misc/ric1.ogg','sound/weapons/guns/misc/ric2.ogg','sound/weapons/guns/misc/ric3.ogg','sound/weapons/guns/misc/ric4.ogg','sound/weapons/guns/misc/ric5.ogg')
	laser_ric_sound = list ('sound/weapons/magic/LS_Hit_1.ogg','sound/weapons/magic/LS_Hit_3.ogg','sound/weapons/magic/LS_Hit_4.ogg')
	bullet_hit_object_sound = list('sound/weapons/guns/misc/bullethit.ogg')
	casing_sound = list ('sound/weapons/guns/misc/casing_drop1.ogg', 'sound/weapons/guns/misc/casing_drop2.ogg','sound/weapons/guns/misc/casing_drop3.ogg')
	trauma_sound = list('sound/effects/gore/trauma1.ogg', 'sound/effects/gore/trauma2.ogg', 'sound/effects/gore/trauma3.ogg')
	chop_sound = list('sound/effects/gore/chop.ogg', 'sound/effects/gore/chop2.ogg', 'sound/effects/gore/chop3.ogg', 'sound/effects/gore/chop4.ogg', 'sound/effects/gore/chop5.ogg', 'sound/effects/gore/chop6.ogg')
	platingfootsteps = list('sound/effects/footsteps/plating/metalgrate1.ogg', 'sound/effects/footsteps/plating/metalgrate2.ogg', 'sound/effects/footsteps/plating/metalgrate3.ogg', 'sound/effects/footsteps/plating/metalgrate4.ogg')
	erikafootsteps = list('sound/effects/footsteps/tile1-2.ogg','sound/effects/footsteps/tile2-2.ogg','sound/effects/footsteps/tile3-2.ogg','sound/effects/footsteps/tile4-2.ogg')
	grassfootsteps = list('sound/effects/footsteps/grass/grass1.ogg','sound/effects/footsteps/grass/grass2.ogg','sound/effects/footsteps/grass/grass3.ogg','sound/effects/footsteps/grass/grass4.ogg')
	roadfootsteps = list('sound/effects/footsteps/road/concrete1.ogg', 'sound/effects/footsteps/road/concrete2.ogg', 'sound/effects/footsteps/road/concrete3.ogg', 'sound/effects/footsteps/road/concrete4.ogg', 'sound/effects/footsteps/road/concrete5.ogg', 'sound/effects/footsteps/road/concrete6.ogg', 'sound/effects/footsteps/road/concrete7.ogg', 'sound/effects/footsteps/road/concrete8.ogg')
	dirtfootsteps = list('sound/effects/footsteps/dirt/dirt1-2.ogg', 'sound/effects/footsteps/dirt/dirt2-2.ogg', 'sound/effects/footsteps/dirt/dirt3-2.ogg', 'sound/effects/footsteps/dirt/dirt4-2.ogg', 'sound/effects/footsteps/dirt/dirt5.ogg', 'sound/effects/footsteps/dirt/dirt6.ogg', 'sound/effects/footsteps/dirt/dirt7.ogg', 'sound/effects/footsteps/dirt/dirt8.ogg')
	waterfootsteps = list('sound/effects/footsteps/water/wade1.ogg', 'sound/effects/footsteps/water/wade2.ogg', 'sound/effects/footsteps/water/wade3.ogg', 'sound/effects/footsteps/water/wade4.ogg', 'sound/effects/footsteps/water/wade5.ogg', 'sound/effects/footsteps/water/wade6.ogg', 'sound/effects/footsteps/water/wade7.ogg', 'sound/effects/footsteps/water/wade8.ogg')
	sandfootsteps = list('sound/effects/footsteps/sand/sand_step1.ogg','sound/effects/footsteps/sand/sand_step2.ogg','sound/effects/footsteps/sand/sand_step3.ogg','sound/effects/footsteps/sand/sand_step4.ogg','sound/effects/footsteps/sand/sand_step5.ogg','sound/effects/footsteps/sand/sand_step6.ogg','sound/effects/footsteps/sand/sand_step7.ogg','sound/effects/footsteps/sand/sand_step8.ogg')
	woodfootsteps = list('sound/effects/footsteps/wood/wood1.ogg', 'sound/effects/footsteps/wood/wood2.ogg', 'sound/effects/footsteps/wood/wood3.ogg', 'sound/effects/footsteps/wood/wood4.ogg', 'sound/effects/footsteps/wood/wood5.ogg', 'sound/effects/footsteps/wood/wood6.ogg', 'sound/effects/footsteps/wood/wood7.ogg', 'sound/effects/footsteps/wood/wood8.ogg')
	carpetfootsteps = list('sound/effects/footsteps/carpet/carpet1.ogg','sound/effects/footsteps/carpet/carpet2.ogg','sound/effects/footsteps/carpet/carpet3.ogg','sound/effects/footsteps/carpet/carpet4.ogg','sound/effects/footsteps/carpet/carpet5.ogg','sound/effects/footsteps/carpet/carpet6.ogg','sound/effects/footsteps/carpet/carpet7.ogg','sound/effects/footsteps/carpet/carpet8.ogg')
	snowfootsteps = list('sound/effects/footsteps/snow/snow1-2.ogg', 'sound/effects/footsteps/snow/snow2-2.ogg', 'sound/effects/footsteps/snow/snow3-2.ogg', 'sound/effects/footsteps/snow/snow4-2.ogg', 'sound/effects/footsteps/snow/snow5-2.ogg', 'sound/effects/footsteps/snow/snow6.ogg', 'sound/effects/footsteps/snow/snow7.ogg', 'sound/effects/footsteps/snow/snow8.ogg')
	icefootsteps = list('sound/effects/footsteps/ice/ice1.ogg','sound/effects/footsteps/ice/ice2.ogg','sound/effects/footsteps/ice/ice3.ogg','sound/effects/footsteps/ice/ice4.ogg','sound/effects/footsteps/ice/ice5.ogg')
	eat = list('sound/vo/eat.1.ogg', 'sound/vo/eat.2.ogg', 'sound/vo/eat.3.ogg', 'sound/vo/eat.4.ogg', 'sound/vo/eat.4.ogg', 'sound/vo/eat.5.ogg')
	drink = list('sound/vo/drink.1.ogg', 'sound/vo/drink.2.ogg', 'sound/vo/drink.3.ogg', 'sound/vo/drink.4.ogg', 'sound/vo/drink.4.ogg', 'sound/vo/drink.5.ogg')
	artillery_out = list( 'sound/weapons/WW2/new_exp_high_1.ogg', 'sound/weapons/WW2/new_exp_high_2.ogg', 'sound/weapons/WW2/new_exp_high_3.ogg')
	artillery_in = list( 'sound/weapons/WW2/new_artillery_incoming01.ogg', 'sound/weapons/WW2/new_artillery_incoming02.ogg', 'sound/weapons/WW2/new_artillery_incoming03.ogg', 'sound/weapons/WW2/new_artillery_incoming04.ogg', 'sound/weapons/WW2/new_artillery_incoming05.ogg', 'sound/weapons/WW2/new_artillery_incoming06.ogg')
	artillery_out_distance = list( 'sound/weapons/WW2/explo_distant01.ogg', 'sound/weapons/WW2/explo_distant02.ogg', 'sound/weapons/WW2/explo_distant03.ogg', 'sound/weapons/WW2/explo_distant04.ogg', 'sound/weapons/WW2/explo_distant05.ogg', 'sound/weapons/WW2/explo_distant06.ogg', 'sound/weapons/WW2/explo_distant07.ogg', 'sound/weapons/WW2/explo_distant08.ogg')
	artillery_in_distance = list( 'sound/weapons/WW2/explo_distant01.ogg', 'sound/weapons/WW2/explo_distant02.ogg', 'sound/weapons/WW2/explo_distant03.ogg', 'sound/weapons/WW2/explo_distant04.ogg', 'sound/weapons/WW2/explo_distant05.ogg', 'sound/weapons/WW2/explo_distant06.ogg', 'sound/weapons/WW2/explo_distant07.ogg', 'sound/weapons/WW2/explo_distant08.ogg')
	loaded_voice = list ('sound/voice/vehicle/loaded_voice1.ogg', 'sound/voice/vehicle/loaded_voice2.ogg')
	pen_voice = list ('sound/voice/vehicle/pen_voice1.ogg', 'sound/voice/vehicle/pen_voice2.ogg')
	ric_voice = list ('sound/voice/vehicle/ric_voice1.ogg', 'sound/voice/vehicle/ric_voice2.ogg')
	track_voice = list ('sound/voice/vehicle/track_voice1.ogg', 'sound/voice/vehicle/track_voice2.ogg')
	radio_chatter = list (
		'sound/voice/radio/chatter1.ogg',
		'sound/voice/radio/chatter2.ogg',
		'sound/voice/radio/chatter3.ogg',
		'sound/voice/radio/chatter4.ogg',
		'sound/voice/radio/chatter5.ogg',
		'sound/voice/radio/chatter6.ogg')
	doorknock_sounds = list(
		'sound/effects/doorknock1.ogg',
		'sound/effects/doorknock2.ogg',
		'sound/effects/doorknock3.ogg',
		'sound/effects/doorknock4.ogg',
		'sound/effects/doorknock5.ogg',
		'sound/effects/doorknock6.ogg')
	cough_sounds_male = list(
		'sound/effects/emotes/male_cough1.ogg',
		'sound/effects/emotes/male_cough2.ogg',
		'sound/effects/emotes/male_cough3.ogg',
		'sound/effects/emotes/male_cough4.ogg')
	cry_sounds_male = list(
		'sound/effects/emotes/male_cry1.ogg',
		'sound/effects/emotes/male_cry2.ogg')
	laugh_sounds_male = list(
		'sound/effects/emotes/male_laugh1.ogg')
	chuckle_sounds_male = list(
		'sound/effects/emotes/male_laugh2.ogg',
		'sound/effects/emotes/male_laugh3.ogg')
	yawn_sounds_male = list(
		'sound/effects/emotes/male_yawn1.ogg',
		'sound/effects/emotes/male_yawn2.ogg')
	sigh_sounds_male = list(
		'sound/effects/emotes/male_sigh.ogg')
	sneeze_sounds_male = list(
		'sound/effects/emotes/male_sneeze1.ogg',
		'sound/effects/emotes/male_sneeze2.ogg')
	cough_sounds_female = list(
		'sound/effects/emotes/female_cough1.ogg',
		'sound/effects/emotes/female_cough2.ogg',
		'sound/effects/emotes/female_cough3.ogg',
		'sound/effects/emotes/female_cough4.ogg',
		'sound/effects/emotes/female_cough5.ogg',
		'sound/effects/emotes/female_cough6.ogg')
	cry_sounds_female = list(
		'sound/effects/emotes/female_cry1.ogg',
		'sound/effects/emotes/female_cry2.ogg')
	gasp_sounds_male = list(
		'sound/effects/emotes/man_gasp0.ogg',
		'sound/effects/emotes/man_gasp1.ogg',
		'sound/effects/emotes/man_gasp2.ogg',
		'sound/effects/emotes/man_gasp3.ogg',
		'sound/effects/emotes/man_gasp4.ogg',
		'sound/effects/emotes/man_gasp5.ogg',
		'sound/effects/emotes/man_gasp6.ogg',
		'sound/effects/emotes/man_gasp7.ogg',
		'sound/effects/emotes/man_gasp8.ogg',
		'sound/effects/emotes/man_gasp9.ogg',
		'sound/effects/emotes/man_gasp10.ogg')
	gasp_sounds_female = list(
		'sound/effects/emotes/woman_gasp0.ogg',
		'sound/effects/emotes/woman_gasp1.ogg',
		'sound/effects/emotes/woman_gasp2.ogg',
		'sound/effects/emotes/woman_gasp3.ogg',
		'sound/effects/emotes/woman_gasp4.ogg',
		'sound/effects/emotes/woman_gasp5.ogg',
		'sound/effects/emotes/woman_gasp6.ogg',
		'sound/effects/emotes/woman_gasp7.ogg',
		'sound/effects/emotes/woman_gasp8.ogg',
		'sound/effects/emotes/woman_gasp9.ogg',
		'sound/effects/emotes/woman_gasp10.ogg')
	laugh_sounds_female = list(
		'sound/effects/emotes/female_laugh1.ogg',
		'sound/effects/emotes/female_laugh3.ogg')
	chuckle_sounds_female = list('sound/effects/emotes/female_laugh2.ogg')
	yawn_sounds_female = list(
		'sound/effects/emotes/female_yawn1.ogg',
		'sound/effects/emotes/female_yawn2.ogg',
		'sound/effects/emotes/female_yawn3.ogg')
	sigh_sounds_female = list(
		'sound/effects/emotes/female_sigh.ogg')
	sneeze_sounds_female = list(
		'sound/effects/emotes/female_sneeze1.ogg',
		'sound/effects/emotes/female_sneeze2.ogg')
	medic_sounds = list(
		'sound/effects/emotes/medic1.ogg',
		'sound/effects/emotes/medic2.ogg',
		'sound/effects/emotes/medic3.ogg',
		'sound/effects/emotes/medic4.ogg',
		'sound/effects/emotes/medic5.ogg',
		'sound/effects/emotes/medic6.ogg',)
	medic_hurt_sounds = list(
		'sound/effects/emotes/medic_hurt1.ogg',
		'sound/effects/emotes/medic_hurt2.ogg',
		'sound/effects/emotes/medic_hurt3.ogg',)
	charge_sounds_eng = list(
		'sound/effects/emotes/charge_eng.ogg',
		'sound/effects/emotes/god_save_the_king.ogg',)
	charge_sounds_pir = list(
		'sound/effects/emotes/charge_pir.ogg',
		'sound/effects/emotes/charge_pir2.ogg',
		'sound/effects/emotes/charge_pir3.ogg',
		'sound/effects/emotes/charge_pir4.ogg',)
	charge_sounds_ind = list(
		'sound/effects/emotes/charge_ind.ogg',
		'sound/effects/emotes/charge_ind2.ogg',
		'sound/effects/emotes/charge_ind3.ogg',
		'sound/effects/emotes/charge_ind4.ogg',
		'sound/effects/emotes/charge_ind5.ogg',)
	charge_sounds_pt = list(
		'sound/effects/emotes/charge_pt.ogg',)
	charge_sounds_fr = list(
		'sound/effects/emotes/charge_fr.ogg',
		'sound/effects/emotes/charge_fr2.ogg',)
	charge_sounds_sp = list(
		'sound/effects/emotes/charge_sp.ogg',)
	charge_sounds_nl = list(
		'sound/effects/emotes/charge_nl.ogg',
		'sound/effects/emotes/charge_nl2.ogg',
		'sound/effects/emotes/charge_nl3.ogg',
		'sound/effects/emotes/charge_nl4.ogg',)
	charge_sounds_it = list(
		'sound/effects/emotes/charge_it1.ogg',
		'sound/effects/emotes/charge_it2.ogg',
		'sound/effects/emotes/charge_it3.ogg',
		'sound/effects/emotes/charge_it4.ogg',
		'sound/effects/emotes/charge_it5.ogg',
		'sound/effects/emotes/charge_it6.ogg',)
	charge_sounds_ro = list(
		'sound/effects/emotes/charge_ro.ogg',)
	charge_sounds_jp = list(
		'sound/effects/emotes/charge_jp.ogg',
		'sound/effects/emotes/charge_jp2.ogg',
		'sound/effects/emotes/charge_jp3.ogg',)
	charge_sounds_ru = list(
		'sound/effects/emotes/charge_ru.ogg',
		'sound/effects/emotes/charge_ru2.ogg',
		'sound/effects/emotes/charge_ru3.ogg',)
	charge_sounds_gr = list(
		'sound/effects/emotes/charge_gr.ogg',)
	charge_sounds_ar = list(
		'sound/effects/emotes/charge_ar.ogg',
		'sound/effects/emotes/charge_ar2.ogg',
		'sound/effects/emotes/charge_ar3.ogg',
		'sound/effects/emotes/charge_ar4.ogg',
		'sound/effects/emotes/charge_ar5.ogg',
		'sound/effects/emotes/charge_ar6.ogg',
		'sound/effects/emotes/charge_ar7.ogg',
		'sound/effects/emotes/charge_ar8.ogg',)
	charge_sounds_chechen = list(
		'sound/effects/emotes/chechen1.ogg',
		'sound/effects/emotes/chechen2.ogg',
		'sound/effects/emotes/chechen3.ogg',
		'sound/effects/emotes/chechen4.ogg',
		'sound/effects/emotes/chechen5.ogg',)
	charge_sounds_ge = list(
		'sound/effects/emotes/charge_ger.ogg',
		'sound/effects/emotes/charge_ger2.ogg',
		'sound/effects/emotes/charge_ger3.ogg',
		'sound/effects/emotes/charge_ger4.ogg',
		'sound/effects/emotes/charge_ger5.ogg',)
	charge_sounds_crusader = list(
		'sound/effects/emotes/charge_crusader.ogg',)
	charge_sounds_vi = list(
		'sound/effects/emotes/charge_vi.ogg',
		'sound/effects/emotes/charge_vi2.ogg',)
	charge_sounds_us = list(
		'sound/effects/emotes/charge_eng.ogg',)
	charge_sounds_fp = list(
		'sound/effects/emotes/charge_fp1.ogg',)
	charge_sounds_isr = list(
		'sound/effects/emotes/charge_isr.ogg',)
	charge_sounds_fin = list(
		'sound/effects/emotes/charge_fin1.ogg',
		'sound/effects/emotes/charge_fin2.ogg',
		'sound/effects/emotes/charge_fin3.ogg',
		'sound/effects/emotes/charge_fin4.ogg',)
	charge_sounds_orc = list(
		'sound/effects/emotes/charge_orc1.ogg',
		'sound/effects/emotes/charge_orc2.ogg',)
	charge_sounds_wolfman = list(
		'sound/effects/emotes/charge_wolfman1.ogg',
		'sound/effects/emotes/charge_wolfman2.ogg',
		'sound/effects/emotes/charge_wolfman3.ogg',
		'sound/effects/emotes/charge_wolfman4.ogg',)
	charge_sounds_ant = list(
		'sound/effects/emotes/charge_ant1.ogg',
		'sound/effects/emotes/charge_ant2.ogg',
		'sound/effects/emotes/charge_ant3.ogg',)
	charge_sounds_crab = list(
		'sound/effects/emotes/charge_crab1.ogg',
		'sound/effects/emotes/charge_crab2.ogg',
		'sound/effects/emotes/charge_crab3.ogg',)
	charge_sounds_lizard = list(
		'sound/effects/emotes/charge_lizard1.ogg',
		'sound/effects/emotes/charge_lizard2.ogg',
		'sound/effects/emotes/charge_lizard3.ogg',)
	charge_sounds_gorilla = list(
		'sound/effects/emotes/charge_ape1.ogg',
		'sound/effects/emotes/charge_ape2.ogg',
		'sound/effects/emotes/charge_ape3.ogg',)
	charge_sounds_african = list(
		'sound/effects/emotes/charge_afr1.ogg',
		'sound/effects/emotes/charge_afr2.ogg',
		'sound/effects/emotes/charge_afr3.ogg',
		'sound/effects/emotes/charge_afr4.ogg',
		'sound/effects/emotes/charge_afr5.ogg',
		'sound/effects/emotes/charge_afr6.ogg',
		'sound/effects/emotes/charge_afr7.ogg',
		'sound/effects/emotes/charge_afr8.ogg',
		'sound/effects/emotes/charge_afr9.ogg',)
	charge_sounds_iranian = list(
		'sound/effects/emotes/charge_iran1.ogg',
		'sound/effects/emotes/charge_iran2.ogg',
		'sound/effects/emotes/charge_iran3.ogg',)
	charge_sounds_bluefaction = list(
		'sound/effects/emotes/charge_blugoslavia1.ogg',
		'sound/effects/emotes/charge_blugoslavia2.ogg',
		'sound/effects/emotes/charge_blugoslavia3.ogg',
		'sound/effects/emotes/charge_blugoslavia4.ogg',
		'sound/effects/emotes/charge_blugoslavia5.ogg',
		'sound/effects/emotes/charge_blugoslavia6.ogg',
		'sound/effects/emotes/charge_blugoslavia7.ogg',
		'sound/effects/emotes/charge_blugoslavia8.ogg',
		'sound/effects/emotes/charge_blugoslavia9.ogg',)
	charge_sounds_redfaction = list(
		'sound/effects/emotes/charge_redmenia1.ogg',
		'sound/effects/emotes/charge_redmenia2.ogg',
		'sound/effects/emotes/charge_redmenia3.ogg',
		'sound/effects/emotes/charge_redmenia4.ogg',
		'sound/effects/emotes/charge_redmenia5.ogg',)
	charge_sounds_police = list(
		'sound/effects/emotes/charge_police1.ogg',
		'sound/effects/emotes/charge_police2.ogg',
		'sound/effects/emotes/charge_police3.ogg',
		'sound/effects/emotes/charge_police4.ogg',)
	charge_sounds_rurobbers = list(
		'sound/effects/emotes/robber1.ogg',
		'sound/effects/emotes/robber2.ogg',
		'sound/effects/emotes/robber3.ogg',
		'sound/effects/emotes/robber4.ogg',)
	charge_sounds_grove = list(
		'sound/effects/emotes/grove1.ogg',
		'sound/effects/emotes/grove2.ogg',
		'sound/effects/emotes/grove3.ogg',
		'sound/effects/emotes/grove4.ogg',
		'sound/effects/emotes/grove5.ogg',
		'sound/effects/emotes/grove6.ogg',
		'sound/effects/emotes/grove7.ogg',
		'sound/effects/emotes/grove8.ogg',
		'sound/effects/emotes/grove_vsbal1.ogg',
		'sound/effects/emotes/grove_vsbal2.ogg',
		'sound/effects/emotes/grove_vsbal3.ogg',
		'sound/effects/emotes/grove_vsbal4.ogg',
		'sound/effects/emotes/grove_vsbal5.ogg',
		'sound/effects/emotes/grove_vsbal6.ogg',)
	charge_sounds_ballas = list(
		'sound/effects/emotes/ballas1.ogg',
		'sound/effects/emotes/ballas2.ogg',
		'sound/effects/emotes/ballas3.ogg',
		'sound/effects/emotes/ballas4.ogg',
		'sound/effects/emotes/ballas5.ogg',
		'sound/effects/emotes/ballas6.ogg',
		'sound/effects/emotes/ballas7.ogg',
		'sound/effects/emotes/ballas8.ogg',
		'sound/effects/emotes/ballas9.ogg',
		'sound/effects/emotes/ballas_vsgrov1.ogg',
		'sound/effects/emotes/ballas_vsgrov2.ogg',
		'sound/effects/emotes/ballas_vsgrov3.ogg',
		'sound/effects/emotes/ballas_vsgrov4.ogg',)
	charge_sounds_generic_male = list(
		'sound/effects/emotes/male_generic_warcry1.ogg',
		'sound/effects/emotes/male_generic_warcry2.ogg',
		'sound/effects/emotes/male_generic_warcry3.ogg',
		'sound/effects/emotes/male_generic_warcry4.ogg',
		'sound/effects/emotes/male_generic_warcry5.ogg',
		'sound/effects/emotes/male_generic_warcry6.ogg',
		'sound/effects/emotes/male_generic_warcry7.ogg',
		'sound/effects/emotes/male_generic_warcry8.ogg',
		'sound/effects/emotes/male_generic_warcry9.ogg',
		'sound/effects/emotes/male_generic_warcry10.ogg',
		'sound/effects/emotes/male_generic_warcry11.ogg',
		'sound/effects/emotes/male_generic_warcry12.ogg',
		'sound/effects/emotes/male_generic_warcry13.ogg',)
	charge_sounds_generic_female = list(
		'sound/effects/emotes/female_generic_warcry1.ogg',
		'sound/effects/emotes/female_generic_warcry2.ogg',
		'sound/effects/emotes/female_generic_warcry3.ogg',
		'sound/effects/emotes/female_generic_warcry4.ogg',
		'sound/effects/emotes/female_generic_warcry5.ogg',
		'sound/effects/emotes/female_generic_warcry6.ogg',)
	return TRUE
