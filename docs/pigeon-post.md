# Pigeon post

No wires or electricity are needed. Build a **pigeon loft** from softwood
under **Paper & Printing** where it can reach open, dry ground. Look for wild
pigeons on temperate, semiarid or savanna land.

1. Pull a live pigeon next to the loft. Right-click the loft and choose
   **Train Homing Pigeon**. Keep the pigeon with you until training finishes.
2. Lead the pigeon to any other open tile on the same level in the region,
   or take it to a neighboring land (see below).
   With **Help** intent, use a held sheet of paper on the bird.
   You can also use a closed envelope containing exactly one sheet.
3. Stay put with the bird and letter for the short release action. The
   bird and the same letter arrive together at the foot of the home loft.
   Anyone there can pick it up; use a sealed envelope for privacy.
4. The pigeon only flies home. Bring it back to the sender by hand for
   another delivery, or exchange birds trained at each settlement so
   both can write back. If a loft is destroyed or replaced, retrain its birds.

Pigeons cannot route between levels. Within one land, a roof, a blocked
landing tile, or open water makes the route unavailable. The loft does not store
letters or notify people elsewhere. A pigeon can be injured like other
animals, so leave it somewhere safe when not using it.

## Letters between lands

A bird remembers its loft when its keeper takes it to another land, led over
the land's edge or on a ship's deck. Let go there with a letter, it flies home
on its own. Code: `code/modules/persistence/pigeon_flights.dm`.

- **Range:** 8.5 tiles on the continent chart (`continent_layout`), which
  reaches the lands next to the bird's own and not the far side of the world.
- **Time:** one minute, plus 30 seconds for each chart tile. The bird also
  waits for the next completed save and, when its home land is asleep, until
  that land wakes. It is kept in the saved state of the land it left.
- **Landing:** at the loft, on clear ground within four tiles when the loft is
  gone or covered, else at the land's usual arrival point. A flight the home
  land refuses comes back to where the bird was let go, with the same
  fallbacks when that spot is blocked.
- **Transfer:** one payload of kind `freight`, route `pigeon`, in the same two
  steps as safe house freight (`/escrow`, then `/freight/safehouse/dispatch`
  once the bird is out of the saved list). A save that still holds a departed
  bird loses it again when the departure is replayed.
- A running land on an older build does not advertise `pigeon_post`: birds
  will not leave for it, and a bird led there forgets its loft. The sending
  land's transfer agent must report `pigeon_route` in `/status`.

## Other ways to communicate

Post public news or job listings on a noticeboard, leave physical mail in
a mailbox, and use a bell for a local signal. By 1903, electricity also
supports wired telegraphs; see the [clinic dispatch pilot](civic-1903-clinic-dispatch.md)
for a worked example of combining public notices with a named station.
