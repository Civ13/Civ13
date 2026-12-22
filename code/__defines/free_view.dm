// The 2.5D view (code/modules/free_view/tilt.dm).

/// Pixels from one storey's floor to the next on a tilted screen.
#define TILT_STOREY 40
/// Of a tile's depth, how much is left on a tilted screen.
#define TILT_SQUASH 0.625
#define TILT_ROW 0.01 // layers from one row of tiles to the next
#define TILT_LEVEL 0.0015 // from one storey of a tile to the next
#define TILT_PART 0.0003 // from one part of a storey to the next
#define TILT_ROW_PARTS (TILT_ROW / TILT_PART)
#define TILT_DRIFT 20 // rows the player walks before the middle of the order is moved to them
// What is drawn on one storey of a tile, back to front.
#define TILT_FACE 0
#define TILT_TOP 1
#define TILT_THINGS 2
#define TILT_CREATURES 3
/// The plane of what stands on a tilted screen: over the light and the weather. The root tree compositor, which uses it otherwise, is off while a view is turned.
#define TILT_PLANE ROOT_SCENE_PLANE
/// Deciseconds the view takes to tip from flat to tilted.
#define TIP_TIME 7
