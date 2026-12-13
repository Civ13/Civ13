# Household fixtures on the mains

Code: `code/modules/1713/mains_fixtures.dm`. Tests: `tests/mains_fixtures/`.

On settlement maps (where sewers apply, `sewers_apply()`), the sink, kitchen
sink, plumbed toilet, urinal, shower and bathtub hold only the water the mains
bring them, and send what they use down the drain. Wells, puddles, fountains,
taps, pit latrines, outhouses, floor grates and piped showers are not mains
fixtures. Off settlement maps nothing changes.

## Supply

| Fixture | Holds | Uses |
| --- | --- | --- |
| Sink, kitchen sink | 200 | 5 a wash (hands or an item), 10 a drink, what a container draws |
| Toilet | 30 in its cistern | 10 a flush, 4 after urine |
| Urinal | 12 | 3 a flush |
| Shower | 100 | 5 every 2 seconds while it runs; it turns itself off when dry |
| Bathtub | 100 (big 200) | a tubful when filled (bathing.dm) |

- A wet aqueduct piece or water pipe beside the fixture, on its storey, tops it
  up by 200 once a minute (`aqueduct_feed` -> `mains_aqueduct_feed`). A header
  cistern up a storey pays for it like any fixture. Foul aqueduct water leaves
  a sink dirty: drinking or filling from it carries the same risk as a dirty
  well.
- A pumped pipe network fills it as a pipe sink. Germs an intake drew from a
  dirty river come down the pipe too and leave a sink dirty; an empty basin
  that fills with clean water starts clean.
- A bucket of water can be poured into a toilet, urinal, shower or tub.
- A river, well or other sink beside the fixture no longer feeds it, and a
  sink on the mains no longer feeds crafting stations as running water.
- A saved sink from before keeps at most 200 units.

## Drainage

Used water goes to the sewer pieces on or beside the fixture
(`sewer_entry_pieces`). Every 100 units is one load (`sewer_carry_waste(entry,
FALSE)`): it runs to an outfall without fouling it or the open ditches it
passes, or it fills a cesspit or septic tank like a flush. A full tank or a
backed-up outfall puddles the floor.

- A sink with no drain spills a puddle every 30 units.
- A urinal with no drain leaves urine on the floor.
- Showers and tubs keep their floor drain rules (`floor_drains.dm`); what a
  floor drain takes from them counts towards the loads.
- A toilet with a dry cistern does not flush: the waste is left on the floor.
