// Calories, the stomach, malnourishment and waste (code/modules/diet/calories.dm,
// docs/calories.md). Shared with the life tick, movement, the HUD and travel.

#define KCAL_PER_FOOD_POINT 4 // one point of food (nutriment_factor x units) in kcal; a unit of nutriment is 120 kcal
#define KCAL_PER_STAMINA_RECOVERED 0.5 // refilling missing stamina while awake burns food (human_life.dm)
#define CALORIE_MAX 20000 // the most energy a body can store
#define CALORIE_START 10000 // a new character's store
#define CALORIE_SET_POINT 15000 // above this the body absorbs less and passes the rest
#define CALORIE_MIN_ABSORB 0.25 // share of food absorbed with a full store
#define CALORIE_HEALTHY 8000 // above this, with a balanced diet, malnourishment recovers
#define CALORIE_LEAN 4000 // below this malnourishment builds and the body wastes less
#define CALORIE_LOW 2000 // below this the body is weak and walks slower

#define MALNOURISH_MAX 100
#define MALNOURISH_MILD 25 // stamina recovers more slowly
#define MALNOURISH_SEVERE 60 // less stamina and a slower walk

#define STOMACH_STUFFED_SHARE 1.5 // the stomach can be overfilled to this share of max_nutrition

#define WASTE_PER_FOOD_POINT (1/6) // bowels for each point of food absorbed
#define WASTE_EXCESS_MULT 3 // food the body does not want passes three times as fast
#define BOWEL_DIGEST_RATE (100 / 1200) // bowels points transferred from digesting food per second awake: a full meal's waste in about 20 minutes

#define KIDNEY_PROTEIN_LOAD 0.2 // water and bladder for each point of protein not needed (a roast steak on a full store: about 60)
#define KIDNEY_SALT_LOAD 2 // water and bladder for each unit of salt

#define STOMACH_DIGEST_RATE (600 / 1200) // stomach points emptied per second awake: a full stomach in about 20 minutes
#define STOMACH_ASLEEP_SHARE (1 / 24) // preserve the old sleep rate: 600 points per 8 hours
#define STOMACH_STUFFED_DIGEST_MULT 4 // only fullness above max_nutrition empties faster
