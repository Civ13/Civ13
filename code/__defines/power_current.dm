// Electric current kinds (machinery/power_current.dm). A grid carries direct
// or alternating current, decided by the sources that feed it; consumers
// take either, or only one of them.
#define POWER_DC 1
#define POWER_AC 2
#define POWER_ANY 3 // a consumer that runs on either kind
#define POWER_FOLLOW 0 // a source that adopts whatever its grid carries

#define POWER_CURRENT_NAME(kind) ((kind) == POWER_AC ? "AC" : ((kind) == POWER_DC ? "DC" : "none"))

// Voltage tiers (machinery/power_voltage.dm). Cables of different tiers never
// join; transformers carry power between them.
#define POWER_TIER_LV 1 // low voltage: machines, outlets, buildings
#define POWER_TIER_MV 2 // medium voltage: distribution lines across a town
#define POWER_TIER_HV 3 // high voltage: transmission across a map

// Share of the supply one tile of copper cable loses at full load, by tier.
// Loss scales with the grid's load (power_voltage.dm).
#define POWER_LV_LOSS_PER_TILE 0.002
#define POWER_TIER_LOSS_STEP 100 // each tier up loses a hundredth as much
#define POWER_DC_LINE_LOSS_FACTOR 0.7 // direct current has no reactive or skin loss
#define POWER_ADAPTER_DRAW 1.1 // a plug-in adapter on the wrong current wastes a tenth

// Line ratings (machinery/power_protection.dm): what a copper cable of each
// tier carries before it overheats, in kW. Other metals carry less.
#define POWER_LV_RATING 500
#define POWER_MV_RATING 10000
#define POWER_HV_RATING 500000
#define POWER_OVERLOAD_BURN_TIME 50 // deciseconds of overload before a cable burns out
