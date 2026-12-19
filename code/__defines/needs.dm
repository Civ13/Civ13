// Needs and focus, after Dwarf Fortress's personality needs and Pocket
// Stronghold 13's port of them (docs/needs-focus.md, human/needs_focus.dm).
// A second axis beside mood: mood is how you feel right now, focus is how
// much you are getting what you need from day to day.

/// A need's value when it is fully satisfied.
#define NEED_VALUE_MAX 400
/// Need weights (what a trait is worth towards a need).
#define NEED_WEIGHT_1 1
#define NEED_WEIGHT_2 2
#define NEED_WEIGHT_5 5
#define NEED_WEIGHT_10 10
/// Floor a neglected need falls to.
#define NEED_DISTRACTED_THRESHOLD -1000
/// How far a need has to fall before it reads as unmet and the player is told.
#define NEED_UNMET_FROM 100
/// Below this old value, satisfying a need gives a first good thought.
#define NEED_SATISFIED_RELIEF 200

/// Focus ratios, as DF's percentage of met over unmet need value.
#define FOCUS_NEUTRAL 100
#define FOCUS_VERY_FOCUSED 140
#define FOCUS_QUITE_FOCUSED 120
#define FOCUS_FOCUSED 101
#define FOCUS_DISTRACTED 61

/// Focus boosts or penalises effective skill by up to this fraction either way.
#define FOCUS_SKILL_SWING 0.5

/// Game minutes for a weight-1 need to fall from satisfied to the bottom.
/// DF: fulfil every ~2 years at weight 1, ~1 year at weight 2, ~6 months at 5,
/// ~3 months at 10. A world calendar season lasts 90 minutes (four seasons of
/// 90 minutes = a game year), so two game years is 12 real hours.
#define NEED_DRAIN_WEIGHT_1_MINUTES (12 * 60)
/// Minutes one life tick charges a need. The mob process (processes/mob.dm)
/// runs Life() once a second.
#define NEED_LIFE_TICK_MINUTES (1 / 60)

/// Need identifiers.
#define NEED_PRAY "pray"
#define NEED_SOCIAL "social"
#define NEED_DRINK "drink"
#define NEED_CRAFT "craft"
#define NEED_LEARN "learn"
#define NEED_MARTIAL "martial"
#define NEED_EAT_WELL "eat_well"
#define NEED_CREATE "create"
#define NEED_TAKE_IT_EASY "take_it_easy"
