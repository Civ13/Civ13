// Relationships: friendships, grudges and marriage, after Dwarf Fortress and
// Pocket Stronghold 13's port of them (docs/relationships.md,
// human/relationships.dm).

/// Bond strength where a relationship has a name.
#define BOND_ACQUAINTANCE 10
#define BOND_FRIEND 40
#define BOND_CLOSE_FRIEND 100
#define BOND_KINDRED 200
#define BOND_MAX 400

/// Tiles between two people who talk (beside each other).
#define RELATIONSHIP_CHAT_RANGE 1
/// Tiles between people drinking together at a table, the tavern's company.
#define RELATIONSHIP_TAVERN_RANGE 2
/// Tiles within which friends and a spouse lift each other's mood.
#define RELATIONSHIP_NEAR_RANGE 3
/// Deciseconds before the same two people's talk counts again (one minute).
#define RELATIONSHIP_CHAT_GAP 600
/// Percent chance a talk between clashing temperaments turns into a grudge.
#define RELATIONSHIP_GRUDGE_CHANCE 15
