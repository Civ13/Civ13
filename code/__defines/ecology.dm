// Off-world ecological simulation, proximity loading, and reachability unloading.

#define ECO_ZONE_SIZE 32
#define ECO_SIM_ZONE_BATCH 128
#define ECO_SIM_INTERVAL 600
#define ECO_SIM_MAX_DT (30 MINUTES)
#define ECO_FORAGE_REGROW_RATE 0.08
#define ECO_FORAGE_MIN 0.15
#define ECO_MIGRATION_SHARE 0.12

#define ECO_UNLOAD_INACTIVITY (5 MINUTES)
#define ECO_UNWATCHED_GRACE (30 SECONDS)
#define ECO_BARRIER_INACTIVITY (120 SECONDS)
#define ECO_COMBAT_GRACE (30 SECONDS)
#define ECO_REACH_CHECKS_PER_CYCLE 16
#define ECO_REACH_MAX_NODES 384

#define ECO_TROPHIC_HERBIVORE "herbivore"
#define ECO_TROPHIC_GRANIVORE "granivore"
#define ECO_TROPHIC_OMNIVORE "omnivore"
#define ECO_TROPHIC_PREDATOR "predator"

// Shared constants aligned with ecology_spawning.dm, pollution.dm, and land_wildlife.dm.
#define ECO_CELL_SIZE 8
#define ECO_POLLUTION_BLOCK 60
