// How many storeys each building material carries, counted from the ground
// (building_support_tier in code/game/objects/building_levels.dm). A chain of
// supports is as strong as its weakest piece, and soft ground carries
// BUILDING_UNFOUNDED_STOREYS whatever stands on it.
//
// The numbers follow what each material has really carried: timber-framed
// town houses of four storeys, mud-brick tower houses of six, stone and brick
// tenements of ten, early reinforced concrete of twenty, and steel frames as
// far as storeys can be drawn. On a map whose buildings still go up as real
// levels the level budget (map.building_levels) stops a building first.
#define BUILDING_TIER_BARS 1       /// jail bars: the roof over a cell and no storey above it
#define BUILDING_TIER_LIGHT 2      /// straw, cloth, paper, bamboo, earth and snow walls
#define BUILDING_TIER_WOOD 4       /// timber walls, wooden beams, doors
#define BUILDING_TIER_CLAY 6       /// mud brick and clay block
#define BUILDING_TIER_STONE 10     /// stone, brick and marble masonry, rock walls
#define BUILDING_TIER_CONCRETE 20  /// concrete walls, pillars and vaults
#define BUILDING_TIER_STEEL 36     /// steel and iron: every storey that can be drawn (storey_hide_level)
// How deep a search through the storeys of one house may go: every storey a
// house can have, over every real level a building can have, with room to spare.
#define STOREY_SUPPORT_DEPTH 80
