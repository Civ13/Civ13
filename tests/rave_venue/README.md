# Rave venue

`build_map.py` generates a concert hall for filming: `maps/WIP/rave_venue_levels.dmm`
(street, two galleries and roof as z-levels) and `maps/WIP/rave_venue.dmm` (the same
folded onto storeys by byond-devtools). Each gallery stands three tiles further back than
the one below, so every storey's front row shows at once. It is a candidate: no vote list
or round mode uses it.

```text
python3 tests/rave_venue/build_map.py --fold ../byond-devtools --byond <BYOND bin>
python3 -I -B tests/rave_venue/test_rave_venue.py
python3 tests/sprites/create_concert.py --check
```

Keep every floor plain and every light slow: checks, bold stripes and flashes can bring on
migraines. The suite checks both. It does not check movement, storeys or how the lights
look in play.
