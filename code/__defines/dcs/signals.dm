// All signals. Format:
// When the signal is called: (signal arguments)
// All signals send the source datum of the signal as the first argument

/// generic topic handler (usr, href_list)
#define COMSIG_TOPIC "handle_topic"

// ---- Civ13 Faith, Providence & Spellwork signals (global/world bus) ----
/// (mob/living/human/leader, obj/structure/altar/altar, list/attendees, weight, fervor)
#define COMSIG_FAITH_SERVICE_DONE "faith_service_done"
/// (mob/living/human/offerer, obj/structure/altar/altar, value)
#define COMSIG_ALTAR_OFFERED "altar_offered"
/// (obj/structure/feast_mat/mat, count)
#define COMSIG_FEAST_HELD "feast_held"
/// (mob/living/human/clergy, obj/structure/religious/grave/grave, count)
#define COMSIG_BURIAL_RITE_DONE "burial_rite_done"
/// (mob/living/human/clergy, mob/living/human/a, mob/living/human/b, obj/item/weapon/paper/charter)
#define COMSIG_OATH_SWORN "oath_sworn"
/// (mob/living/human/offerer, god)
#define COMSIG_OFFERING_OF_SELF "offering_of_self"
/// (obj/structure/altar/altar, mob/living/human/breaker)
#define COMSIG_ALTAR_BROKEN "altar_broken"
/// (obj/item/item, mob/living/human/actor, action)
#define COMSIG_RELIC_HANDLED "relic_handled"
/// (mob/living/human/actor, kind, severity)
#define COMSIG_TABOO_ACT "taboo_act"
/// (mob/living/human/seeker, faith_name)
#define COMSIG_FAITH_SEEKING_GOD "faith_seeking_god"
/// (mob/living/human/clergy, faith_name)
#define COMSIG_CLERGY_SANCTITY_ASKED "clergy_sanctity_asked"
/// (old_age, new_age)
#define COMSIG_ERA_CHANGED "era_changed"
/// (obj/door, mob/user)
#define COMSIG_DOOR_OPENED "door_opened"
/// (mob/speaker, message)
#define COMSIG_MOB_DIRECT_SAY "mob_direct_say"
/// (obj/container, mob/user)
#define COMSIG_CONTAINER_OPEN_ATTEMPT "container_open_attempt"
/// (mob/living/human/target)
#define COMSIG_HUMAN_CRIT_ENTER "human_crit_enter"
/// (atom/target, datum/reagents/from, amount)
#define COMSIG_REAGENT_POURED "reagent_poured"
/// (mob/mover, old_area, new_area)
#define COMSIG_BORDER_CROSSED "border_crossed"
/// (mob/actor, kind, target)
#define COMSIG_CRIME_ATTEMPT "crime_attempt"
