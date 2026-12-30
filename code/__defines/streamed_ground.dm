// Streamed ground (docs/streamed-ground.md).
/// Tiles along one side of a square of streamed ground.
#define GROUND_SQUARE 32
/// Ground this close to a visitor, in tiles, is loaded.
#define GROUND_LOAD_RANGE 40
/// Ground this close to a visitor stays; it must be more than the load range, so walking to and fro loads nothing twice.
#define GROUND_KEEP_RANGE 72
/// Ground this close may be in sight: it loads before anything else.
#define GROUND_URGENT_RANGE 14
/// Ground this close is about to be stepped on: it loads in one go, however long the tick gets.
#define GROUND_HURRY_RANGE 5
/// Once a visitor is this close to a square, what is on it is noted, to tell later whether it was changed.
#define GROUND_TOUCH_RANGE 24
/// How long ground stays after its last visitor left it.
#define GROUND_LINGER (30 SECONDS)
/// How often a loaded square writes down what changed on it.
#define GROUND_CHECKPOINT (10 MINUTES)
/// A player idle this long keeps no ground loaded.
#define GROUND_IDLE (5 MINUTES)
/// The share of a tick, in percent, that loading and unloading may fill.
#define GROUND_TICK_SHARE 60

// The third kind of root for a generic travel record (region_travel_generic.dm): whatever stands on streamed ground.
#define REGION_TRAVEL_ROOT_GROUND 2
/// The same, but whoever is inside it is left out of the record.
#define REGION_TRAVEL_ROOT_GROUND_LEFT 3
/// Lighting overlays kept for the next lamp.
#define GROUND_SPARE_OVERLAYS 4096
/// Clean zombie_city roofs kept per type for the next streamed square load.
#define GROUND_SPARE_ROOFS 2048
/// Clean live_tree structures kept for the next streamed square load.
#define GROUND_SPARE_TREES 4096
/// With more squares than this loaded (about a quarter of a megabyte each), ground nobody needs right now goes at once.
#define GROUND_PLENTY 3000
/// The longest a well-visited square stays after its last visitor left it.
#define GROUND_LINGER_WARM (5 MINUTES)
/// How long it takes a place to lose half its heat.
#define GROUND_HEAT_HALF (10 MINUTES)
/// How often visitors warm the square they are on, by one a second each.
#define GROUND_HEAT_EVERY (1 SECOND)
/// Heat at which a square counts as fully warm: one visitor for five minutes.
#define GROUND_HEAT_WARM 300
/// Most tiles along one side of a home.
#define GROUND_HOME_MAX 96
/// Most tiles along one side of a building a player may claim as a safehouse.
#define GROUND_HOME_CLAIM 40
/// Real minutes in a game day (world_calendar.dm).
#define GROUND_DAY_MINUTES 120
/// A looted container that still holds more things than this does not fill again.
#define GROUND_LOOT_LEFT 5
/// Free 32-bit VA threshold (MiB) below which streamed ground evicts squares immediately.
#define GROUND_VA_LOW_MB 350
/// Free 32-bit VA threshold (MiB) above which eviction pressure relaxes (hysteresis).
#define GROUND_VA_RECOVER_MB 450
/// Largest contiguous free VA block below 2 GiB (MiB) below which eviction tightens.
#define GROUND_VA_BELOW2G_MIN_MB 80
/// Largest contiguous free VA block below 2 GiB (MiB) above which eviction relaxes (hysteresis).
#define GROUND_VA_BELOW2G_RECOVER_MB 110
/// How often live 32-bit VA pressure is polled from outbreak_shim when loaded.
#define GROUND_VA_CHECK_EVERY (2 SECONDS)
/// How often the 64-bit Sapphire WAL is checked for compaction eligibility.
#define GROUND_SIDECAR_COMPACT_EVERY (30 MINUTES)
/// Minimum WAL size (bytes) before automatic compaction runs when dead bytes >= 50%.
#define GROUND_SIDECAR_COMPACT_MIN_BYTES (16 * 1024 * 1024)
/// Smallest physical z-level edge while no streamed squares are loaded (preserves compiled 32 x 32 map corner).
#define GROUND_GRID_MIN 32
/// Tile step for growing or partially shrinking world.maxx and world.maxy (16 squares).
#define GROUND_GRID_STEP 512
/// Filler rim kept east and north of active squares so nearby lookups stay in bounds.
#define GROUND_GRID_RIM 256
/// Quiet window with zero loaded squares and zero visitors before shrinking back to GROUND_GRID_MIN and draining pools.
#define GROUND_GRID_EMPTY_DELAY (10 SECONDS)
/// Quiet window before partially shrinking excess high-water grid tiles while squares remain loaded closer to the southwest corner.
#define GROUND_GRID_SHRINK_DELAY (60 SECONDS)
/// Minimum reclaimable filler tiles (~108 MiB) required before a partial shrink runs while squares remain loaded.
#define GROUND_GRID_SHRINK_TILES 16777216
