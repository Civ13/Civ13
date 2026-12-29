// Extraction round mode.

// How the equipment codec saves each kind of consumable (extraction/consumables.dm).
#define EXTRACTION_CARRY_STACK "stack"
#define EXTRACTION_CARRY_REAGENTS "reagents"
#define EXTRACTION_CARRY_GRENADE "grenade"
#define EXTRACTION_CARRY_PLAIN "plain"

// Jobs worth of fuel the safe house generator holds.
#define EXTRACTION_GENERATOR_TANK 30

// Completed rounds after arrival before unclaimed insurance mail expires.
#define EXTRACTION_INSURANCE_EXPIRE_ROUNDS 6

// TGUI window keys for the EFT Safehouse, Post-Raid, Dagger Shuttle, and Titan Bay terminals.
#define EFT_SAFEHOUSE_TGUI_KEY "eft_safehouse_terminal"
#define EFT_POST_RAID_TGUI_KEY "eft_post_raid"
#define DAGGER_SHUTTLE_TGUI_KEY "dagger_shuttle_terminal"
#define TITAN_BAY_TGUI_KEY "titan_bay_customizer"
#define FRONTIER_SQUAD_HUD_TGUI_KEY "frontier_squad_hud"

// XCOM / Republic Commando tactical cover levels and bleedout timing for Frontier raids.
#define FRONTIER_COVER_NONE 0
#define FRONTIER_COVER_HALF 1
#define FRONTIER_COVER_FULL 2
#define FRONTIER_BLEEDOUT_TIME 450
#define FRONTIER_REVIVE_TIME 30

// Unified tactical cover grades (Tarkov / Extraction, TDM, Titanfall Frontier).
#define TACTICAL_COVER_NONE 0
#define TACTICAL_COVER_HALF 1
#define TACTICAL_COVER_FULL 2

// Trader restock cadence in minutes and baseline Flea Market listing fee percentage.
#define EXTRACTION_TRADER_RESTOCK_MINUTES 180
#define EXTRACTION_FLEA_FEE_PERCENT 5
