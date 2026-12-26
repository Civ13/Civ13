// The flown landing (code/modules/landing_party/descent.dm).

/// The plane of what a crew sees while their lander is in the air: over the whole map and its lights, under speech and the HUD.
#define DESCENT_PLANE 13

// Where a descent has got to.
#define DESCENT_ORBIT 0
#define DESCENT_FLYING 1
#define DESCENT_DOWN 2

/// Metres up at which the lander starts.
#define DESCENT_START 600
/// Speeds are in metres a second, and a metre is a tile.
#define DESCENT_START_SINK 22
#define DESCENT_START_DRIFT 6
/// How much speed the engine can take off before the tanks are dry.
#define DESCENT_FUEL 400

// How good the ground is under a lander's five by five tiles.
#define DESCENT_GROUND_GOOD 0
#define DESCENT_GROUND_SLOPE 1
#define DESCENT_GROUND_STEEP 2
#define DESCENT_GROUND_ROCKS 3

// How a landing went.
#define DESCENT_SOFT 1
#define DESCENT_FIRM 2
#define DESCENT_HARD 3
#define DESCENT_WRECK 4
