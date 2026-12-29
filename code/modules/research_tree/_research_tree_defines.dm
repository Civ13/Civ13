// ============================================================
// Research Tree - shared defines
// ------------------------------------------------------------
// Phase 0: data model + bench skeleton. See the research-tree
// rework project notes for the full phased plan.
// ============================================================

// How a node is completed.
#define RESEARCH_MODE_ANALYSIS   1 // fills passively from bench ticks
#define RESEARCH_MODE_BOOK       2 // completed/boosted by a subject research book
#define RESEARCH_MODE_PROTOTYPE  3 // requires building/consuming a prototype item

// Per-faction status of a single node. Computed from stored progress.
#define RNODE_LOCKED       1 // prereqs not yet met
#define RNODE_AVAILABLE    2 // researchable, no ticks yet
#define RNODE_IN_PROGRESS  3 // has ticks but not finished
#define RNODE_DONE         4 // completed, unlocks granted faction-wide

// Index into a stored per-node progress entry: list(status_hint, ticks, prototype_submitted)
#define RNODE_ENTRY_STATUS    1
#define RNODE_ENTRY_TICKS     2
// PROTOTYPE nodes need BOTH full study AND a submitted prototype; this flags
// whether the matching prototype item has been fed to a bench yet. Older saved
// entries only have two elements, so reads must guard on entry.len.
#define RNODE_ENTRY_PROTOTYPE 3

// Phase 3: bench tiers, faction bench cap, resource forge.
#define MAX_BENCH_TIER 8 // matches the highest min_bench_tier used in the tree

// Base number of benches a faction may own, before any forge upgrades, at
// a given ordinal_age. +1 per era reached.
#define BASE_BENCH_CAP(era) (1 + era)

// Silver-equivalent coin value needed at the resource forge to grant a faction
// its Nth bonus bench slot (N = current bonus count, 0-indexed). Coins are
// valued at copper 0.1 / silver 1 / gold 4, and accumulate across feedings (a
// coin stack maxes at 500), so late slots costing more than one full stack are
// paid off cumulatively.
#define FORGE_CAP_UPGRADE_COST(N) (300 * (N + 1))

// Research trade goods (notes + books). Produced by a faction that has a node
// DONE, consumed by another faction's bench working that same node:
//   NOTES  - weaker; grant a chunk of analysis ticks toward the node.
//   BOOK   - stronger; complete the node outright.
// One set of notes grants this fraction of the node's total tick cost.
#define RESEARCH_NOTE_BOOST_FRACTION 0.3
// Studying one sample (an existing example of something the node will unlock)
// grants this fraction of the node's cost. Each distinct item TYPE can only be
// studied once per assignment, so the ceiling is (distinct unlockables) x this.
#define RESEARCH_SAMPLE_BOOST_FRACTION 0.12
// Transcription time (deciseconds) at the bench. Books are far more work than
// quick notes -- that effort gap is what keeps notes worth trading.
#define RESEARCH_NOTES_WRITE_TIME 60   // 6s
#define RESEARCH_BOOK_WRITE_TIME  350  // 35s

// Persistent worlds start in WW2 (apply_persistence_age_floor), skipping the
// eras in which a normal round's factions research the specialist trees.
// On those worlds a faction's specialist nodes up to this era count as done.
#define PERSISTENT_SPECIALIST_BASELINE_ERA 6

// Scholarship skills (scholarship.dm): level needed per era tier, the cap,
// and the skill gained per bench tick worked and per chapter studied.
#define SCHOLAR_LEVEL_PER_TIER 12
// Level a subject expects per era on book-research worlds. It moves the odds
// of an experiment, between the penalty and the bonus, and blocks nothing.
#define SCHOLAR_EXPECTED_PER_ERA 10
#define SCHOLAR_ODDS_PENALTY 15
#define SCHOLAR_ODDS_BONUS 20
#define SCHOLAR_MAX_LEVEL 100
#define SCHOLAR_RELATED_SHARE 0.5 // what a subject teaches its related discipline (scholar_node_related)
#define SCHOLAR_RESEARCH_GAIN 0.02 // per bench tick the researcher works
// Research process interval (the pace every research estimate assumes), and
// the most intervals one bench visit may catch up after a slow scheduler pass.
#define RESEARCH_TICK_INTERVAL 100
#define RESEARCH_TICK_MAX_CATCHUP 6
#define SCHOLAR_STUDY_GAIN 1       // per chapter studied

// Scholar research supplies and light (scholar_tools.dm).
// Research needs light: a bench in the dark makes no progress.
// Scholar reading light: code/__defines/research.dm
#define READING_LIGHT_CHECK 20 // ticks between light checks while reading or writing
// Without supplies for its discipline, research runs at this fraction.
#define SCHOLAR_UNSUPPLIED_RATE 0.5
// A bench stores at most this many supply points per discipline.
#define SCHOLAR_SUPPLY_CAP 200
// Nodes from this era tier on need their discipline's instrument at the bench.
#define SCHOLAR_INSTRUMENT_TIER 3
// A tutor beside a student speeds study by this factor.
#define SCHOLAR_TUTOR_RATE 1.5
// A tutored student gains this many times the usual study skill.
#define SCHOLAR_TUTOR_GAIN_MULT 3
// Apprentices (scholar_tools.dm): how many a master may take, how close they
// must be, and how much faster an apprentice learns beside their master.
#define SCHOLAR_MAX_APPRENTICES 3
#define SCHOLAR_APPRENTICE_REACH 2
#define SCHOLAR_APPRENTICE_GAIN_MULT 2
// Scholar titles shown on examine, by highest discipline level.
#define SCHOLAR_TITLE_APPRENTICE 12
#define SCHOLAR_TITLE_SCHOLAR 40
#define SCHOLAR_TITLE_MASTER 75
// Practice tools (scholar_practice.dm): skill per SCHOLAR_PRACTICE_TIME of
// continuous practice (deciseconds), how often practice pays (one tick), the
// level practice alone can reach, and the bonus for a discipline's instrument.
// Stamina drains at TRAINING_STAMINA_DRAIN (code/__defines/training.dm).
#define SCHOLAR_PRACTICE_GAIN 0.5
#define SCHOLAR_PRACTICE_TIME 450
#define SCHOLAR_PRACTICE_TICK 10
#define SCHOLAR_PRACTICE_CAP 24
#define SCHOLAR_PRACTICE_INSTRUMENT_RATE 1.5

// How widely a subject is known (knowledge_spread.dm).
#define KNOWLEDGE_GUARDED 0
#define KNOWLEDGE_SPREADING 1
#define KNOWLEDGE_COMMON 2
// Reading or hearing a spreading subject's chapter takes this share of the usual time.
#define KNOWLEDGE_SPREADING_STUDY 0.5
// Bench work on a spreading subject counts this many times: researching again
// what the world already knows costs a third.
#define KNOWLEDGE_REDISCOVERY_RATE 3
