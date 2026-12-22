// Character recognition (code/modules/recognition): on persistent worlds, and
// on round maps with ID badges, a character's name is shown only to people who
// learned it in character.

/// Most people one character remembers; the least useful entry goes first.
#define RECOGNITION_MEMORY_MAX 200
/// A name not refreshed by a sighting for this long is forgotten until seen again up close.
#define RECOGNITION_FADE_TIME (14 * 24 * 60) // minutes, like every recognition timestamp
/// Longest remembered name part.
#define RECOGNITION_NAME_MAX 64
/// Longest identity token.
#define RECOGNITION_TOKEN_MAX 40
