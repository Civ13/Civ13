"""Read-only ship footprint projection for the local receiving agent."""

import json

# Mirror the limits in built_body.dm and sea_crossing_tiles_ok(). These are
# placement bounds, not a substitute for the game's full ship record validator.
_HULL_LIMIT = 200
_FOOTPRINT_LIMIT = 300
_OFFSET_LIMIT = 30
_SIDES = ('north', 'south', 'east', 'west')


def _offsets(record, key):
    tiles = record.get(key)
    if tiles is None and key != 'tiles':
        return []
    if type(tiles) is not list or not 1 <= len(tiles) <= _HULL_LIMIT:
        raise ValueError('ship preview has an invalid deck')
    offsets = []
    seen = set()
    for tile in tiles:
        if (type(tile) is not list or len(tile) != 3 or
                any(type(value) is not int or abs(value) > _OFFSET_LIMIT for value in tile[:2])):
            raise ValueError('ship preview has an invalid deck offset')
        xy = tuple(tile[:2])
        if xy in seen:
            raise ValueError('ship preview repeats a deck offset')
        seen.add(xy)
        offsets.append(list(xy))
    return offsets


def footprint(payloads, peer):
    """Project geometry only; never include character data, cargo or wires."""
    records = []
    for item in payloads:
        try:
            value = json.loads(item)
        except (TypeError, ValueError, RecursionError):
            value = None
        records.append(value)

    ships = [p for p in records if type(p) is dict and p.get('ship') is not None]
    if not ships:
        return None
    lead = ships[0]
    voyage = lead.get('voyage')
    if (len(ships) != 1 or lead is not records[0] or type(voyage) is not str or not 1 <= len(voyage) <= 64
            or any(type(p) is not dict or p.get('kind') != 'character' or
                   p.get('from') != peer or p.get('voyage') != voyage for p in records)):
        raise ValueError('ship preview needs one leading hull and its matching crew')

    ship = lead['ship']
    if type(ship) is not dict or type(ship.get('v')) is not int or ship['v'] not in (1, 2):
        raise ValueError('ship preview has an invalid hull')
    decks = {key: _offsets(ship, key) for key in ('tiles', 'hold', 'upper', 'top')}
    sets = {key: {tuple(xy) for xy in offsets} for key, offsets in decks.items()}
    if ((0, 0) not in sets['tiles'] or sum(map(len, decks.values())) > _FOOTPRINT_LIMIT or
            not sets['hold'] <= sets['tiles'] or not sets['upper'] <= sets['tiles'] or
            not sets['top'] <= sets['upper']):
        raise ValueError('ship preview has an incompatible deck footprint')
    edge = lead.get('sea_edge')
    if edge is not None and (type(edge) is not list or len(edge) != 2 or edge[0] not in _SIDES or
                             type(edge[1]) not in (int, float) or not 0 <= edge[1] <= 1):
        raise ValueError('ship preview has an invalid arrival edge')
    wired = ship.get('wiring') is not None
    return {'source': peer, 'edge': edge, 'decks': decks, 'wired': wired}
