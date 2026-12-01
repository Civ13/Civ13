# War rockets

Code: `code/modules/1713/siege/war_rockets.dm`. Tests: `tests/war_rockets/`
(native probe and source checks, CI suite `war_rockets`).

Iron-cased black-powder rockets on a guide stick, fired from a light iron
frame: the Mysorean and Congreve rockets of the late 1700s and early 1800s.

- **War rocket frame**: 10 iron, Cannon research (1713). A
  `/obj/structure/cannon/rocket` subtype, so it aims and fires through the
  existing rocket artillery code in `siege/piece.dm`: range 10-45 tiles, one
  rocket at a time, scattered by up to a fifth of the range.
- **War rocket**: 4 iron, Cannon research. Bursts smaller than a modern
  rocket (`explosion(0, 1, 2, 3)` against `(1, 2, 3, 4)`), and a rocket
  caught in an explosion goes off weakly.
- Two hooks on `/obj/structure/cannon` in `piece.dm`: `rocket_launched()`
  after each rocket leaves (the frame shows empty) and `rocket_burst(target)`
  where it lands (the default keeps the old blast for other rocket
  artillery).
- A rocket frame does not go on a limber.
