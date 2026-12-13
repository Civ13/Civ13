// Radio bands (Val 2026-12-13): a radio's frequency decides how far it carries
// and what it gets through, as in real life.
//
// A set's frequency is in kHz, and the band follows from it:
// - VLF and LF (below 300 kHz, longwave, AM): ground wave over the whole land,
//   and through earth, rock and water, as mine and submarine sets use.
// - MF (300 kHz - 3 MHz, mediumwave, AM): ground wave over the whole land, but
//   not down into deep cellars, rock galleries or caves.
// - HF (3 - 30 MHz, shortwave, AM): ground wave out to RADIO_HF_GROUND tiles,
//   then a skip zone with nothing, and the sky wave back down from
//   RADIO_HF_SKIP tiles to the far side of the land.
// - VHF (30 - 300 MHz, FM): line of sight, RADIO_VHF_RANGE tiles plus
//   RADIO_VHF_MAST for each storey either set stands above the ground. Hills
//   and natural rock between the sets block it, and each built wall it passes
//   costs RADIO_VHF_WALL tiles of range.
// - UHF (300 MHz - 3 GHz, FM): line of sight over a shorter range, but built
//   walls cost it less, so it carries better through buildings.
// - Below storey RADIO_DEEP_STOREY, and in caves, every band above LF reaches
//   only sets within RADIO_TUNNEL_RANGE tiles along the same tunnels.
// A named channel (a text frequency) keeps only the underground rule.
//
// Each set tunes only its own era's bands (tune_min/tune_max). Hooks:
// hear_radio() (hear_say.dm) asks radio_band_blocked() beside the jammer
// check; radio_broadcast() (radio.dm) keeps a set that cannot reach the surface
// off the long-range relay and tells its speaker why. Nothing is stored or
// ticks: each check looks at the two sets where they stand.

#define RADIO_DEEP_STOREY -2
#define RADIO_TUNNEL_RANGE 15
#define RADIO_HF_GROUND 40
#define RADIO_HF_SKIP 80
#define RADIO_VHF_RANGE 60
#define RADIO_VHF_MAST 15
#define RADIO_VHF_WALL 12
#define RADIO_UHF_RANGE 30
#define RADIO_UHF_MAST 10
#define RADIO_UHF_WALL 3
#define RADIO_ROCK_HEIGHT 3

// ---- What each set can tune, by era ----

/obj/structure/radio
	var/tune_min = 150 // kHz
	var/tune_max = 3000 // early sets: longwave and mediumwave

/obj/structure/radio/transmitter_receiver
	tune_max = 30000 // two-way sets add shortwave

/obj/structure/radio/receiver/loudspeaker
	tune_max = 30000

/obj/item/weapon/radio
	var/tune_min = 150
	var/tune_max = 30000 // field packs: longwave to shortwave

/obj/item/weapon/radio/crystal_set
	tune_max = 3000 // a crystal set hears AM broadcast bands

/obj/item/weapon/radio/walkietalkie
	tune_min = 2000
	tune_max = 88000 // shortwave and low VHF FM, like a wartime walkie-talkie

/obj/item/weapon/radio/walkietalkie/headset
	tune_min = 30000
	tune_max = 3000000 // VHF and UHF

// ---- Bands ----

/// Returns the band of frequency freq in kHz ("VLF", "LF", "MF", "HF", "VHF" or "UHF"), or null for a named channel.
/proc/radio_band(freq)
	if (!isnum(freq))
		return null
	if (freq < 30)
		return "VLF"
	if (freq < 300)
		return "LF"
	if (freq < 3000)
		return "MF"
	if (freq < 30000)
		return "HF"
	if (freq < 300000)
		return "VHF"
	return "UHF"

/// Returns frequency freq as players read it: kHz below 3 MHz, MHz above.
/proc/radio_freq_text(freq)
	if (!isnum(freq))
		return "[freq]"
	return freq < 3000 ? "[freq] kHz" : "[freq / 1000] MHz"

/// Returns a short description of how freq's band carries.
/proc/radio_band_text(freq)
	switch (radio_band(freq))
		if ("VLF", "LF")
			return "longwave AM: reaches the whole land, even through earth and rock"
		if ("MF")
			return "mediumwave AM: reaches the whole land, but not deep underground"
		if ("HF")
			return "shortwave AM: near sets out to [RADIO_HF_GROUND] tiles, then a skip zone, then far sets from [RADIO_HF_SKIP] tiles"
		if ("VHF")
			return "VHF FM: line of sight, about [RADIO_VHF_RANGE] tiles, more from high up"
		if ("UHF")
			return "UHF FM: line of sight, about [RADIO_UHF_RANGE] tiles, but better through buildings"
	return "a named channel"

/// Returns the frequency set A is tuned to, or null when A is no radio set.
/proc/radio_set_freq(atom/A)
	if (istype(A, /obj/item/weapon/radio))
		var/obj/item/weapon/radio/R = A
		return R.freq
	if (istype(A, /obj/structure/radio))
		var/obj/structure/radio/S = A
		return S.freq
	return null

// ---- Underground ----

/// Returns TRUE when A is deep enough underground that earth and rock stop most radio: storey -2 or lower, or a cave.
/proc/radio_underground(atom/A)
	var/turf/T = get_turf(A)
	if (!T)
		return FALSE
	if (istype(T.loc, /area/caribbean/void/caves) || istype(T.loc, /area/caribbean/tribes/caves))
		return TRUE
	return storey_of(A) <= RADIO_DEEP_STOREY

/// Returns TRUE when a set tuned to freq at A can reach the surface: it is not deep underground, or it is on a band that passes through rock.
/proc/radio_reaches_surface(atom/A, freq)
	var/band = radio_band(freq)
	return band == "VLF" || band == "LF" || !radio_underground(A)

/// Tells the speaker on a set that cannot reach the surface that only nearby sets can hear it.
/proc/radio_underground_warn(obj/R, mob/speaker)
	if (speaker && !radio_reaches_surface(R, radio_set_freq(R)))
		to_chat(speaker, "<span class='notice'>\The [R] hisses with static: this deep, the earth and rock swallow the signal beyond about [RADIO_TUNNEL_RANGE] tiles. Longwave gets through.</span>")

// ---- Propagation ----

/// Returns the height of a set at A above the land: its ground, a person's height and the storeys it stands above the ground.
/proc/radio_height(atom/A)
	return terrain_height_at(get_turf(A)) + 1 + max(0, storey_of(A))

/// Returns TRUE when band (VHF or UHF) cannot carry from A to B within range: hills or natural rock in the way, or walls eating the range.
/proc/radio_line_blocked(atom/A, atom/B, range, wall_cost)
	var/turf/TA = get_turf(A)
	var/turf/TB = get_turf(B)
	var/span = get_dist(TA, TB)
	if (span <= 1)
		return FALSE
	var/height_a = radio_height(A)
	var/height_b = radio_height(B)
	var/used = span
	var/list/line = getline(TA, TB, TRUE)
	line -= TA
	line -= TB
	for (var/turf/T in line)
		var/beam = height_a + (height_b - height_a) * get_dist(TA, T) / span
		var/ground = terrain_height_at(T)
		if (istype(T, /turf/wall/rockwall))
			ground += RADIO_ROCK_HEIGHT
		else if (istype(T, /turf/wall))
			used += wall_cost
		else
			for (var/obj/covers/C in T)
				if (C.wall && C.density)
					used += wall_cost
					break
		if (ground >= beam || used > range)
			return TRUE
	return FALSE

/// Returns TRUE when the band of origin's frequency cannot carry from set origin to set destination.
/proc/radio_band_blocked(atom/origin, atom/destination)
	if (!origin || !destination || origin == destination)
		return FALSE
	var/turf/TA = get_turf(origin)
	var/turf/TB = get_turf(destination)
	if (!TA || !TB)
		return FALSE
	var/freq = radio_set_freq(origin)
	var/band = radio_band(freq)
	if (band == "VLF" || band == "LF")
		return FALSE
	var/same_level = TA.z == TB.z
	var/dist = max(abs(TA.x - TB.x), abs(TA.y - TB.y))
	// Deep underground only the tunnels carry it.
	if (radio_underground(origin) || radio_underground(destination))
		return !same_level || dist > RADIO_TUNNEL_RANGE
	switch (band)
		if ("HF")
			return dist > RADIO_HF_GROUND && dist < RADIO_HF_SKIP
		if ("VHF", "UHF")
			var/vhf = band == "VHF"
			var/storeys = max(0, storey_of(origin)) + max(0, storey_of(destination))
			var/range = vhf ? RADIO_VHF_RANGE + RADIO_VHF_MAST * storeys : RADIO_UHF_RANGE + RADIO_UHF_MAST * storeys
			if (dist > range)
				return TRUE
			return same_level && radio_line_blocked(origin, destination, range, vhf ? RADIO_VHF_WALL : RADIO_UHF_WALL)
	return FALSE

// ---- Tuning ----

/// Asks user for a frequency for set R, naming its tuning range, and returns the number typed, or null.
/proc/radio_tune_prompt(obj/R, mob/user)
	var/tmin = R:tune_min
	var/tmax = R:tune_max
	var/input = player_input(user, "Choose the frequency in kHz ([radio_freq_text(tmin)] - [radio_freq_text(tmax)]; 7100 is 7.1 MHz). Longwave reaches everywhere, shortwave skips, VHF and UHF need line of sight.", null, null, "num", null, FALSE)
	return input || null

#undef RADIO_DEEP_STOREY
#undef RADIO_TUNNEL_RANGE
#undef RADIO_HF_GROUND
#undef RADIO_HF_SKIP
#undef RADIO_VHF_RANGE
#undef RADIO_VHF_MAST
#undef RADIO_VHF_WALL
#undef RADIO_UHF_RANGE
#undef RADIO_UHF_MAST
#undef RADIO_UHF_WALL
#undef RADIO_ROCK_HEIGHT
