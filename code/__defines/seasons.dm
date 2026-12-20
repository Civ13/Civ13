// season defines used in this file and modules/WW2/other.dm
#define WINTER_COLOR "#FFFAFA"
#define DEAD_COLOR "#b9988a"
#define SUMMER_COLOR "#FDBD88"
#define FALL_COLOR "#C37D69"

#define DEFAULT_SEASON_DURATION_MINUTES 90

// Season names. Temperate maps cycle SPRING, SUMMER, FALL and WINTER; tropical
// and arid maps cycle the wet and dry seasons. The global `season` holds one of
// these, and saved worlds store the same strings. See code/_helpers/seasons.dm.
#define SEASON_SPRING "SPRING"
#define SEASON_SUMMER "SUMMER"
#define SEASON_FALL "FALL"
#define SEASON_WINTER "WINTER"
#define SEASON_WET "Wet Season"
#define SEASON_DRY "Dry Season"

// A sun shadow is never longer than this many times the height of what casts it (sun_shadows.dm, naval/sea_shadows.dm).
#define SUN_TREE_SHADOW_MAX 2.2
