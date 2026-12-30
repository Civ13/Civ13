// What the walls and roofs of a tilted screen are built of (tilt.dm).
//
// A raised wall is one face in the wall's colour. The picture of its material lies over it and is multiplied with it, so the
// light on the face stays as it is. The pictures (icons/effects/tilt_walls.dmi, tests/sprites/create_wall_sides.py) are one storey
// high; of a lower face only the part that is left shows. There is one look a material and height, so a face that hasn't changed
// is not sent again (raised_keep()).

#define WALL_PICTURE 64 // pixels a picture is high
#define RUST_ROCK "#b4663f" // rock on Mars, before its picture and the light on it

/// Returns the picture of what this is built of, as a state of tilt_walls.dmi, or null for one plain colour.
/atom/proc/tilt_texture()
	return null

/turf/wall/tilt_texture()
	return "render"

/turf/wall/brick/tilt_texture()
	return "brick"

/turf/wall/concrete_blocks/tilt_texture()
	return "blocks"

/turf/wall/old_stone/tilt_texture()
	return "stone"

/turf/wall/stone/tilt_texture()
	return "stone"

/turf/wall/stone/marble/tilt_texture()
	return "tiles"

/turf/wall/stone/stonebrick/tilt_texture()
	return "stone"

/turf/wall/sandstone/tilt_texture()
	return "stone"

/turf/wall/fortress/tilt_texture()
	return "stone"

/turf/wall/wood/tilt_texture()
	return "planks"

/turf/wall/abashiri/tilt_texture()
	return "siding"

/turf/wall/tiles/tilt_texture()
	return "tiles"

/turf/wall/backrooms/tilt_texture()
	return null

/turf/wall/rockwall/tilt_texture()
	return null

/turf/wall/void/tilt_texture()
	return null

/turf/wall/indestructable/tilt_texture()
	return null

/turf/wall/habitat_shell/tilt_texture()
	return "plates"

/turf/wall/sub_bulkhead/tilt_texture()
	return "plates"

/turf/wall/sub_hull/tilt_texture()
	return "plates"

/obj/covers/brick_wall/tilt_texture()
	return "brick"

/obj/covers/stone_wall/tilt_texture()
	return "stone"

/obj/covers/sandstone_wall/tilt_texture()
	return "stone"

/obj/covers/sandstone_smooth_wall/tilt_texture()
	return "render"

/obj/covers/marble_wall/tilt_texture()
	return "tiles"

/obj/covers/tiled_wall/tilt_texture()
	return "tiles"

/obj/covers/dirt_wall/blocks/tilt_texture()
	return "blocks"

/obj/covers/snow_wall/blocks/tilt_texture()
	return "blocks"

/obj/covers/sovietwall/tilt_texture()
	return "blocks"

/obj/covers/cement_wall/tilt_texture()
	return "render"

/obj/covers/adobe_wall/tilt_texture()
	return "render"

/obj/covers/clay_wall/tilt_texture()
	return "render"

/obj/covers/cob_wall/tilt_texture()
	return "render"

/obj/covers/wood_wall/tilt_texture()
	return "planks"

/obj/covers/wood_wall/log/tilt_texture()
	return "logs"

/obj/covers/wood_wall/log_build/tilt_texture()
	return "logs"

/obj/covers/wood_wall/bamboo/tilt_texture()
	return "upright"

/obj/covers/wood_wall/shoji/tilt_texture()
	return null

/obj/covers/wood_wall/particle_board/tilt_texture()
	return "render"

/obj/roof/wood/tilt_texture()
	return "shingles"

/obj/roof/clay/tilt_texture()
	return "shingles"

// A wall on an upper storey looks like the wall it is built like (storey_walls.dm), or plain wood or stone.
/obj/structure/loft/wall/built/tilt_texture()
	return wall_type ? storey_wall_sample(wall_type)[2] : "planks"

/obj/structure/loft/wall/built/stone/tilt_texture()
	return "stone"

/// Returns list(material, colour, material inside, colour inside, colour of the roof) for the building on tile x, y, or null to go by its walls.
/datum/ground_source/proc/wall_style(x, y)
	return null

/// Returns what the walls and roof on T look like when the ground they came with says so (wall_style()), or null.
/proc/tilt_wall_style(turf/T, atom/wall)
	if (istype(wall, /turf/floor/dirt/underground/rust))
		return list("rock", RUST_ROCK, "rock", RUST_ROCK, RUST_ROCK)
	return streamed_ground?.source && (istype(wall, /turf/wall) || istype(wall, /obj/structure/loft/wall/built)) ? streamed_ground.source.wall_style(streamed_ground.world_x(T), streamed_ground.world_y(T)) : null

/// Returns list(material, colour) for the top of wall, or null for a building's plain dark one: rock out in the open has daylight on it.
/proc/tilt_wall_top(atom/wall)
	return istype(wall, /turf/floor/dirt/underground/rust) ? list("rock", RUST_ROCK) : null

#undef RUST_ROCK
#undef WALL_PICTURE
