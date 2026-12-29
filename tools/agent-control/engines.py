"""The working machines that the chapters of steam power and electricity are finished with, shown as a player shows them.

Such a chapter wants more than study: somebody has to watch the machine work for a minute and write down what they see,
with the chapter's book in one hand and a pencil in the other (code/modules/research_tree/demonstrations.dm). Whoever
carries the half written book may build a crude steam engine or electric lamp for it. A crude one breaks now and then,
and then another is built.

  ready()  gets what the machine takes while the book still lies on the bench
  show()   builds it, sets it going and writes the demonstration down, with the book in her hands

The machines stand in her workshop: an iron furnace, the steam engine beside it, and what runs on its current in the
engine's row, to the east or west, so that one straight line of cable joins them. The bakelizer that makes rubber
(workshop.py) runs on the same engine. Mechanized Warfare is shown with a lorry on the move (lorry.py).
Plain steps for maker.py's Works.
"""
import math

import lorry
import maker
import scripts
import ways
from lorry import VERB
from maker import DONE, LATER, Hands, click, flag
from ways import fits

WATCH = 100  # seconds one demonstration may take, with the walk to it
LOW, HOT = 120, 300  # seconds of fuel below which she feeds the furnace, and what she fills it up to
LOG_BURNS = 60  # seconds one log keeps the furnace hot
CLEAR = 2  # tiles she keeps from an engine that may burst
WIRES = 4  # lengths of cable: under the engine, under the lamp, between them, and one to spare
LAID = "/obj/structure/cable"


def seen(work, key):
    """What her machine of this kind looks like from here: its row, or {} when it is out of view."""
    found = work.standing(key)
    return (work.row_at(found[1], key) if found else None) or {}


def _logs(work, burn=HOT):
    """Logs the furnace still wants to burn for so many seconds, as far as she can see it."""
    fuel = seen(work, ways.FURNACE).get("fuel") or 0
    return 0 if fuel >= burn - HOT + LOW else math.ceil((burn - fuel) / LOG_BURNS)


def _steam_needs(work):
    engine = [] if work.standing(ways.STEAM_ENGINE) else list(work.ways.by_key[ways.STEAM_ENGINE][0].takes)
    return [(ways.FURNACE, 1), (ways.PENCIL, 1)] + engine + [(ways.LOG, _logs(work))]


def _lamp_needs(work):
    lamp = [] if work.standing(ways.LAMP) else [(ways.GLASS, 2)]
    return [(ways.FURNACE, 1), (ways.STEAM_ENGINE, 1), (ways.PENCIL, 1), (ways.TOOLS["wrench"], 1), (ways.CABLE, WIRES)] + lamp + [(ways.LOG, _logs(work))]


def _built(work, key):
    """(the machine's row, None) once she stands where she can work it, or (None, the step that builds it or leads there)."""
    if not work.standing(key):
        return None, work.get(key, 1, 1)
    return work.at_station(key)


def _heat(work, burn=HOT):
    """The furnace burns, with fuel for the whole demonstration or for so many seconds: DONE then."""
    if not work.standing(ways.FURNACE):
        return work.get(ways.FURNACE, 1, 1)
    logs = _logs(work, burn)
    if flag(seen(work, ways.FURNACE), "lit") and not logs:
        return DONE
    if logs and (step := work.get(ways.LOG, logs, 1)) != DONE:
        return step
    row, step = work.at_station(ways.FURNACE, [(ways.LOG, logs)] if logs else [])
    if not row:
        return step
    hands = work.open_draft(Hands(work))
    if logs:
        if not work.grip(hands, ways.LOG, logs, exactly=True):
            return work.work(hands, "take logs")
        hands.use_up(click(row["ref"]))
    if not flag(row, "lit"):
        hands.empty().do(click(row["ref"]))
    return work.work(hands, "fire the furnace")


def _start(work):
    """The steam engine runs: DONE then."""
    if flag(seen(work, ways.STEAM_ENGINE), "lit"):
        return DONE
    row, step = _built(work, ways.STEAM_ENGINE)
    if not row:
        return step
    return work.work(work.open_draft(Hands(work)).empty().do(click(row["ref"])), "start the steam engine")


def _side(work, place):
    """The way to a tile from which a cable laid under a machine runs east and west: DONE when she stands on one."""
    x, y = place[:2]
    sides = [(x + dx, y + dy) for dx in (1, -1) for dy in (0, 1, -1)]
    if work.here[:2] in sides and work.reaches(work.here, place):
        return DONE
    lane = set(work.lanes())
    free = [tile for tile in sides if work.is_open(*tile) and work.reaches(tile, place)]
    return work.travel(*min(free, key=lambda tile: (tile not in lane, work._steps_to(tile)))) if free else None


def wire(work, key):
    """The steam engine and a machine are bolted down, and cable lies under both and between them: DONE then."""
    for one in (ways.STEAM_ENGINE, key):
        if (step := _wire(work, one)) != DONE:
            return step
    (x, y, z), (end, *_) = work.standing(ways.STEAM_ENGINE)[1], work.standing(key)[1]
    for tile in range(min(x, end) + 1, max(x, end)):
        if work.row_at((tile, y, z), LAID):
            continue
        if not work.on_her(ways.CABLE) and (step := work.load([(ways.CABLE, 1)])) != DONE:
            return step
        if (step := work.walk((tile, y, z))) != DONE:
            return step
        hands = work.open_draft(Hands(work))
        if not work.grip(hands, ways.CABLE):
            return None
        # A length used in the hand is laid underfoot, the way one faces.
        return work.work(hands.do({"do": "face", "dir": "east"}).do({"do": "use"}), "lay a cable", patience=20)
    return DONE


def _wire(work, key):
    """A machine is bolted down and has its cable: DONE then."""
    now = seen(work, key)
    if flag(now, "wired"):
        return DONE
    if not now:
        now, step = _built(work, key)
        if not now:
            return step
    tool = ways.CABLE if flag(now, "fastened") else ways.TOOLS["wrench"]
    if not work.on_her(tool) and (step := work.load([(tool, 1)])) != DONE:
        return step
    row, step = _built(work, key)
    if not row:
        return step
    if (step := _side(work, work.place(row))) != DONE:
        return step
    hands = work.open_draft(Hands(work))
    if not work.grip(hands, tool):
        return None
    return work.work(hands.do(click(row["ref"])), f"lay a cable to the {row.get('name')}" if tool == ways.CABLE else f"bolt down the {row.get('name')}", patience=40)


def steam(work, burn=HOT):
    """A steam engine that runs beside its lit furnace, for so many seconds."""
    if not work.standing(ways.STEAM_ENGINE) and (step := work.get(ways.STEAM_ENGINE, 1, 1)) != DONE:
        return step
    if (step := _heat(work, burn)) != DONE:
        return step
    return _start(work)


def _lamp(work):
    """A lamp that burns on the current of the steam engine."""
    if (step := wire(work, ways.LAMP)) != DONE:
        return step
    if (step := steam(work)) != DONE:
        return step
    if row := seen(work, ways.LAMP):
        return DONE if flag(row, "lit") else LATER
    return work.walk(work.standing(ways.LAMP)[1], CLEAR)


# Chapter -> (what it takes, the steps that set the machine going, the machine she watches, its title in the game's menu).
SHOWS = {
    "steam_power": (_steam_needs, steam, ways.STEAM_ENGINE, "Steam Power"),
    "electricity": (_lamp_needs, _lamp, ways.LAMP, "Electricity"),
}
# What a demonstration takes that other chapters make, to know whether she could give it at all.
TAKES = {
    "steam_power": (ways.STEEL, ways.FRAME, ways.FURNACE, ways.PENCIL),
    "electricity": (ways.STEAM_ENGINE, ways.FURNACE, ways.PENCIL, ways.TOOLS["wrench"], ways.CABLE, ways.GLASS),
    lorry.SUBJECT: (*dict.fromkeys(part for _, part in lorry.PARTS if part != ways.HOT_BULB), *(key for key, _ in lorry.ENGINE_TAKES), ways.PETROLEUM, ways.PENCIL),
}


def ready(work, subject):
    """The next step towards all a demonstration takes: DONE when it is there and the book can be taken up."""
    if subject == lorry.SUBJECT:
        return lorry.ready(work)
    return work.get_all(SHOWS[subject][0](work)) if subject in SHOWS else None


def show(work, subject, memo):
    """The next step of a demonstration with the book in her hands: DONE once it was tried, None when it cannot be."""
    if subject == lorry.SUBJECT:
        return lorry.show(work, memo)
    if memo.get("written"):  # last turn; whether it worked is what the bench says
        return DONE
    work.learning = subject
    _, going, machine, title = SHOWS[subject]
    if (step := going(work)) != DONE:
        return step
    if not work.on_her(ways.PENCIL):
        return work.load([(ways.PENCIL, 1)])
    if (step := _stand_off(work, work.standing(machine)[1])) not in (DONE, None):
        return step
    hands = work.open_draft(Hands(work))
    if not _pencil(work, hands):
        return None
    memo["written"] = True
    return work.work(hands.do({"do": "verb", "name": VERB, "choose": title}), f"write down how the {maker.short(machine)} works", patience=WATCH)


def _stand_off(work, place):
    """A tile from which she sees the machine well and is not scalded when it bursts."""
    off = scripts.away(work.here, place)
    if CLEAR <= off <= CLEAR + 1:
        return DONE
    tiles = [(place[0] + dx, place[1] + dy) for dx in range(-CLEAR, CLEAR + 1) for dy in range(-CLEAR, CLEAR + 1) if max(abs(dx), abs(dy)) == CLEAR]
    lane = set(work.lanes())
    free = [tile for tile in tiles if work.is_open(*tile)]
    return work.travel(*min(free, key=lambda tile: (tile not in lane, work._steps_to(tile)))) if free else DONE


def _pencil(work, hands):
    """The pencil in the working hand and the book in the other. False when there is no pencil here."""
    is_book = lambda row: isinstance(row, dict) and str(row.get("type", "")).startswith(maker.BOOK)  # noqa: E731
    if isinstance(hands.active, dict) and fits(hands.active.get("type"), ways.PENCIL) and is_book(hands.other):
        return True
    return work.grip(hands, ways.PENCIL)
