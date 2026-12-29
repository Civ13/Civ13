/**
 * The names guests go by in Hotel Delphine, by Discord id. The card game (mtg.mjs) shows them at its tables, as Discord
 * tells the page's service who somebody is but not what they are called.
 */
const KEPT = 2000;
const names = new Map();

/** Remembers a guest's name, as the hotel gave it. */
export function knowGuest(user, name) {
  names.delete(String(user));
  names.set(String(user), name);
  if (names.size > KEPT) names.delete(names.keys().next().value);
}

/** A guest's name, or an empty text. */
export const guestName = user => names.get(String(user)) ?? '';
