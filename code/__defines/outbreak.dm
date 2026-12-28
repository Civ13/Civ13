// The Outbreak mode (docs/outbreak.md).
/// Tiles along one side of a county cell: one town, village or stretch of country. A whole number of streamed squares (24 x 32).
#define OUTBREAK_CELL 768
/// Cells along the west-east and south-north sides of the county (26 x 21 x 768 = 19,968 x 16,128 tiles).
#define OUTBREAK_CELLS_X 26
#define OUTBREAK_CELLS_Y 21
/// Legacy alias for the county's west-east cell count.
#define OUTBREAK_CELLS OUTBREAK_CELLS_X

// Cell codes the county adds to the building planner's (__defines/zombie_city.dm).
#define ZC_COUNTRY 26
#define ZC_WATER 27
#define ZC_SHORE 28
#define ZC_FIELD 29
#define ZC_GRAVEL 30
/// The centre line of a road that runs south to north. ZC_ROAD_CENTER is one that runs west to east.
#define ZC_ROAD_CENTER_UP 31
#define ZC_CODES 31

// What stands over a tile.
#define OUTBREAK_OPEN 0
#define OUTBREAK_WOOD_ROOF 1
#define OUTBREAK_CONCRETE_ROOF 2

// What happened to a building before anybody came (outbreak/buildings.dm).
#define OUTBREAK_LOCKED 1
#define OUTBREAK_ALARMED 2
/// Survivors held it, and it is full of what they gathered.
#define OUTBREAK_HELD 4

/// How one of the dead holds itself (outbreak/walker.dm).
#define WALKER_STANDING 0
#define WALKER_DOWN 1 // knocked over or climbing down: gets up at up_at
#define WALKER_LYING 2 // plays dead or feeds until something comes near
#define WALKER_CRAWLING 3 // has no use of its legs

/// Ignition of a car: anyone may start it, it needs its key, the key is in it, or its wires have been joined.
#define IGNITION_FREE 0
#define IGNITION_KEY 1
#define IGNITION_KEY_IN 2
#define IGNITION_WIRED 3

/// How far a noise of one's own must carry to count for the lesson on noise, in tiles (outbreak/lessons.dm).
#define LESSON_LOUD 10
