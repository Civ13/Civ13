// Unified 3-tier NPC LOD and 16x16 spatial index constants.
// Cross-file defines live under code/__defines/ so Dream Maker sorted order matches civ13.dme.

#define NPC_LOD_CELL_SIZE 16
#define NPC_LOD_OBSERVER_CELL_SIZE 32

#define NPC_LOD_T2_ENTER 32
#define NPC_LOD_T2_EXIT 40
#define NPC_LOD_T1_ENTER 84
#define NPC_LOD_T1_EXIT 104

#define NPC_LOD_SPAWN_MIN 22
#define NPC_LOD_SPAWN_MAX 32

#define NPC_LOD_TIER0 0
#define NPC_LOD_TIER1 1
#define NPC_LOD_TIER2 2

#define NPC_LOD_T0_TICK 50
#define NPC_LOD_T1_TICK 100
#define NPC_LOD_BIO_TICK 20
#define NPC_LOD_AWAY_T0_TICK 300
#define NPC_LOD_MAX_HAZARD_DT 5
#define NPC_LOD_MAX_QUEUE_BATCH 64
