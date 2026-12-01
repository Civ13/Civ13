# Horse artillery limbers

Code: `code/modules/1713/limber.dm`. Tests: `tests/limber/` (native probe and
source checks, CI suite `limber`).

A **gun limber** (20 wood, Cannon research, 1713) is a two-wheeled cart a
field gun hooks onto by its trail. It is a hand cart subtype, so it hitches
behind a horse, an ox or a carriage exactly like any cart
(`cart_hitch.dm`): Hitch Cart, or drag it onto the animal.

- **Limber up:** drag a field gun onto the limber, or use Limber Up Gun next
  to both. Five seconds. The gun moves into the limber's contents and the
  limber shows it hooked on. A limbered gun adds 80 to the cart's load, so it
  slows a hand puller to nearly a crawl and a horse much less.
- **Unlimber:** an empty hand on the limber, or Unlimber Gun. Five seconds.
  The gun is set down on the tile behind the limber, its muzzle facing away
  from the team, and braced (anchored) ready to aim.

Field guns are the 1713 cannon (any barrel metal), the iron-hooped wooden
cannon, the artillery cannon and the WWII field-gun variants (88, 45 mm,
85 mm and the American field 76). Ship, naval, tank and railway guns,
mortars and rocket frames do not go on a limber.

The limber never opens, so the gun in its contents is never dumped by the
crate code; destroying the limber leaves the gun on the ground. The gun is
found by `locate()` in contents rather than held in a saved reference.
