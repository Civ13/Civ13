// Sapphire SPK tile-pack ground source (tools/outbreak_world/): streams a
// pre-built 19,968 x 16,128 map (such as a converted Project Zomboid 78 x 63
// Knox County pack of 256 x 256 cells) from the 64-bit sidecar behind the exact
// same /datum/ground_source interface as procedural Outbreak.

/area/caribbean/spk_pack
	name = "Knox County"

/area/caribbean/spk_pack/indoors
	name = "Knox County (indoors)"
	location = AREA_INSIDE

#define SPK_SQUARES_KEPT 8

/datum/ground_source/spk_pack
	var/area/outdoors
	var/area/indoors
	/// "cx,cy" -> 1024-char ASCII strip ('@' + code) for the current square.
	var/list/strips = list()
	var/here_strip = null
	var/left = 0
	var/bottom = 0

/datum/ground_source/spk_pack/New()
	..()
	outdoors = locate(/area/caribbean/spk_pack)
	if (!outdoors || outdoors.type != /area/caribbean/spk_pack)
		outdoors = new /area/caribbean/spk_pack
	indoors = new /area/caribbean/spk_pack/indoors

/datum/ground_source/spk_pack/prepare(datum/ground_square/S)
	left = S.left() - 1
	bottom = S.bottom() - 1
	var/key = "[S.cx],[S.cy]"
	here_strip = strips[key]
	if (here_strip)
		return
	here_strip = streamed_ground?.sidecar_spk_square(S.cx, S.cy)
	if (here_strip)
		strips[key] = here_strip
		while (strips.len > SPK_SQUARES_KEPT)
			strips.Cut(1, 2)

/// Returns the terrain code (0..63) at x, y from the cached SPK strip, defaulting to grass (1).
/datum/ground_source/spk_pack/proc/code_at(x, y)
	if (!here_strip)
		return 1
	var/idx = (y - bottom - 1) * GROUND_SQUARE + x - left
	if (idx < 1 || idx > length(here_strip))
		return 1
	return text2ascii(here_strip, idx) - 64

/datum/ground_source/spk_pack/turf_path(x, y)
	switch (code_at(x, y))
		if (2)
			return /turf/floor/plating/road
		if (3)
			return /turf/floor/plating/road/yellowline_center
		if (4)
			return /turf/floor/beach/water
		if (5)
			return /turf/floor/beach/sand
		if (6)
			return /turf/floor/gravel
		if (7)
			return /turf/floor/plating/concrete
		if (8)
			return /turf/floor/wood
		if (9)
			return /turf/wall/wood
		if (10)
			return /turf/floor/dirt
		if (11)
			return /turf/floor/dirt/ploughed
		if (12)
			return /turf/wall/cement
	return /turf/floor/grass

/datum/ground_source/spk_pack/area_at(x, y)
	var/code = code_at(x, y)
	return (code == 8 || code == 9 || code == 12) ? indoors : outdoors

#undef SPK_SQUARES_KEPT
