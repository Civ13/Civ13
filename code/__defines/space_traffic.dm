// Space traffic control (code/modules/space_traffic). A tile is a metre.

/// How far a radar station sees in the orbit region, in tiles from its mast.
#define SPACE_RADAR_RANGE 160
/// How far it sees on a round map whose open space surrounds a station (open_space_eva()).
#define SPACE_RADAR_RANGE_ROUND 100
/// How long a docking beacon's corridor is, in tiles out from the port.
#define DOCK_CORRIDOR_LENGTH 24
/// How far off the centre line still counts as in the corridor at the port, in tiles.
#define DOCK_CORRIDOR_HALF_WIDTH 1
/// The corridor is a tile wider each side for every DOCK_CORRIDOR_SPREAD tiles out.
#define DOCK_CORRIDOR_SPREAD 5
/// Farther out than this, in tiles, she may close at DOCK_SPEED_FAR.
#define DOCK_SLOW_RANGE 10
/// Nearer in than this, in tiles, she may close at DOCK_SPEED_CONTACT only.
#define DOCK_CONTACT_RANGE 3
/// The safe closing speeds in metres a second: far out, on the run in and at the port.
#define DOCK_SPEED_FAR 2
#define DOCK_SPEED_NEAR 1
#define DOCK_SPEED_CONTACT 0.5
