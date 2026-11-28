# Modular furniture (draft)

Choose, preview, cut and assemble furniture much like tailored clothing. The
frames are a wooden chair with a **seat and back**, a wooden bed with a
**mattress and cover**, and a portable stool with one **seat**. Every part can
be left bare.

![Independent upholstery slots in three example designs](images/modular-upholstery-slots.png)

1. With **Basic Furniture**, craft a **furniture project** from four finished
   planks in the Furniture menu. Use it in hand to choose the frame and a
   natural, honey, or dark wood finish.
2. Hold a cloth, woolcloth, or leather sheet in your other hand and use it on
   the project. Pick the part to fit. Cloth and woolcloth can use the tailoring
   dyes you know; woolcloth takes dye at a softer tone. Leather keeps its own
   color. Each fitted part costs one sheet. Preview the parts together.
3. Use **Remove upholstery** to leave a part bare and recover its sheet before
   cutting. Confirm **Cut parts** to lock the design. Stand on clear, solid
   ground and **Assemble** to place the finished frame at your feet.
4. After assembly, use another sheet on unoccupied furniture to replace one
   part, or wirecutters to remove just that part. The frame, other part and
   wood finish stay in place. The removed part gives back one matching sheet,
   without retaining its dye. Dismantling recovers each fitted sheet once. Set the stool on the ground
   to refit its seat; switching a project to a stool returns the second sheet.

These are appearance and material choices, not comfort, health, temperature,
or armor bonuses. Existing recipes, ordinary furniture, wrench behavior and
sitting/sleeping remain intact. Placement on moving decks is excluded.

## Other furniture

- **Benches:** seat and back are natural next parts. A bench needs its own
  directional masks and a rendering hook; the current wooden bleacher rejects
  sheets and cutters. It should not inherit the armchair layers.
- **Sectional sofas:** existing left, center, and right sections can eventually
  reuse the part records and transactions. Keep their current construction
  costs and preserve restored legacy tint. A tint does not prove a sheet was
  paid, so only refund newly fitted and recorded parts.
- **Curtains and wall hangings:** keep the current single-fabric interaction.
  Add a trim slot only once it has its own visible layer and paid input.

Review this draft by independently choosing both slots, saving/reloading,
replacing one while keeping the other, and checking that cancellation or a
stale request never consumes a sheet. In Dream Seeker, try contrasting wool
and cloth on a bed: refitting must refuse while someone is using it, then
replace only the cover once they get up. Check the sheets and colors after
loading a copied save. The pictures here are composited from the game
sprites with the in-game tints by `tests/sprites/create_furniture_upholstery.py
--docs`; they are not connected-client screenshots.

![A chair, bed and stool in three example designs](images/modular-furniture-preview.png)
