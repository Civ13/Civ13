#define DEFAULT_HUNGER_FACTOR 0.05 /// Factor of how fast mob nutrition decreases

#define REM 0.2 /// Means 'Reagent Effect Multiplier'. This is how many units of reagent are consumed per tick

#define CHEM_TOUCH 1
#define CHEM_INGEST 2
#define CHEM_BLOOD 3

#define MINIMUM_CHEMICAL_VOLUME 0.01

#define SOLID 1
#define LIQUID 2
#define GAS 3

#define REAGENTS_OVERDOSE 30

#define CHEM_SYNTH_ENERGY 500 /// How much energy does it take to synthesize 1 unit of chemical, in Joules.

#define CE_STABLE "stable" // I.E 'inaprovaline', if we had it.
#define CE_ANTIBIOTIC "antibiotic" // I.E; increasing/decreasing immunity system[?].
#define CE_BLOODRESTORE "bloodrestore" // Gives off an iron/nutriment blood restoration effect.
#define CE_PAINKILLER "painkiller"
#define CE_ALCOHOL "alcohol" // Used for filtering by the liver; can be checked and incremented until value 'x' is toxic.
#define CE_ALCOHOL_TOXIC "alcotoxic" // Used for dealing damage to the liver; when 'x' is a checked value, E.G; if(filter_effect < 3) CE_ALCOHOL... else take_damage(user.chem_effects[CE_ALCOHOL_TOXIC])
#define CE_SPEEDBOOST "gofast" // I.E; Pervitin, Hyperzine.
#define CE_PULSE	  "xcardic" // Manages heart-rate (increase/decrease)
#define CE_NOPULSE	"heartstop" // Registers no pulse for the heartbeat.

// Container temperature (reaction_temperature.dm), in degrees Celsius.
#define REAGENT_ROOM_TEMP_C 20
#define REAGENT_MIN_TEMP_C -40
#define REAGENT_MAX_TEMP_C 400
#define REAGENT_TEMP_HALF_LIFE (1 MINUTE) /// a container loses half its difference from room temperature in this time
#define REAGENT_HEAT_STEP_C 25 /// one hold over a flame
#define REAGENT_COOL_STEP_C 15 /// one hold against snow, ice or water
#define REAGENT_FLAME_LIMIT_C 250 /// the hottest a held container gets over a flame
#define REAGENT_BENCH_BOIL_C 100 /// a secured beaker on a heated reaction bench
#define REAGENT_HEAT_ACTION_TIME (3 SECONDS)
#define REAGENT_STIR_TIME (10 SECONDS)
#define REAGENT_BOIL_OVER_TIME 12 /// the boil-over froth plays once: 8 frames of 1.5 ticks
#define REAGENT_POWDER_PUFF_TIME 9 /// the dust over a barrel plays once: 6 frames of 1.5 ticks
/// Plastic explosive units that fill one C4 wrapper.
#define C4_FILL_UNITS 30
/// Cap compound units that fill one blasting cap.
#define BLASTING_CAP_UNITS 2
/// Units of a shock-sensitive filler that go off when thrown.
#define SHOCK_BURST_UNITS 5
/// How long a soaked charge stays too damp to light.
#define CHARGE_DAMP_TIME (5 MINUTES)
/// Filler units a hand grenade holds; bigger charges need a verified account on persistent worlds.
#define CHARGE_GRENADE_UNITS 15
/// Charges one blasting machine or radio detonator can fire.
#define MAX_WIRED_CHARGES 8
// Puffs of smoke a charge leaves, and how long (ds) its spent casing stays in sight for the queued fireball.
#define CHARGE_SMOKE_PUFFS 2
#define CHARGE_CASING_LINGER 3
