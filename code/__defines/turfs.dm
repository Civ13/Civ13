#define TURF_REMOVE_CROWBAR	 1
#define TURF_REMOVE_SCREWDRIVER 2
#define TURF_REMOVE_SHOVEL	  4
#define TURF_REMOVE_WRENCH	  8
#define TURF_CAN_BREAK		  16
#define TURF_CAN_BURN		   32
#define TURF_HAS_EDGES		  64
#define TURF_HAS_CORNERS		128
#define TURF_IS_FRAGILE		 256
#define TURF_ACID_IMMUNE		512
#define TURF_USE0ICON		   1024
#define SMOOTH_ONLY_WITH_ITSELF 2048

/// Highest terrain height level (terrain_height.dm); levels come in halves.
#define TERRAIN_MAX_LEVEL 31.5

// River floodwater depth bands (flood_effects.dm), in levels over the ground.
#define FLOOD_BAND_NONE 0
#define FLOOD_BAND_ANKLE 1
#define FLOOD_BAND_KNEE 2
#define FLOOD_BAND_WAIST 3
#define FLOOD_BAND_DEEP 4
