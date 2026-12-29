// Defines shared across files. They live here so civ13.dme compiles in any
// include order, including the alphabetical order the Dream Maker IDE saves.

// Compile-time integration marker for variable observability
// (persistence/variable_observability.dm). Runtime collection stays default-off.
#define CIV13_VARIABLE_OBSERVABILITY

/// Deciseconds between the automatic saves of a persistent world (occupied_checkpoint.dm, map_record.dm).
#define PERSISTENCE_AUTOSAVE_INTERVAL (20 MINUTES)
