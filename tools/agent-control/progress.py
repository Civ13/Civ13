"""Getting on in the world by herself: the job that would help most, done as ordinary player steps.

prosperity.py scores her life and lists what would make it better; this module does the job at the top of that list, one step
a turn, and keeps at it until it is done or has failed for good:

  settling.py  the walk to a good place, before she builds anything
  goods.py     things to carry and set up in the yard
  gear.py      clothes, armor and bags: making, changing and mending them
  care.py      bandages to carry, for the wounds it treats
  greens.py    mushrooms, wild plants and pine bark tea against scurvy
  study.py     chapters written at the research bench
  here         the house, what goes into it, food put by, and small things made to learn crafting

Plain steps from an observation: no sockets, no model. Her place in a job is kept in box["work"], box["study"] and
box["prosperity"], which are in the character's memory file.
"""
import time
import traceback

import beasts
import blueprints
import care
import gear
import goods
import greens
import homestead
import maker
import prerequisites
import prosperity
import scripts
import settling
import study
import workshop  # noqa: F401 - its jobs enter themselves in maker.JOBS

DONE = scripts.DONE
STATE = ("study", "work", "prosperity")  # what the modules named above keep in her memory
COOKING_LOOKS = 18  # waits of 5 seconds beside a fire: food laid on a burning one can take 90
AT_LEAST, TIMES = 1200, 3  # seconds a thing to make may take her, and how many times as long as it was reckoned at, before she lets it be for a while
LOG_TIME, TURN = 30, 300  # seconds one log of effort stands for, and the most one turn adds to the time a job took
CLOSE = 25  # places she looks from at most for what can wait: two rounds about her shop, some 24 tiles out


def walls_beyond(sit):
    """True while she lacks the Crafting for a log wall."""
    return prerequisites.flag(prerequisites.fields(sit.me, "log_wall_skill").get("ok")) is False


# The house ------------------------------------------------------------------------------------------------------


def house(sit):
    """Plan the next building, or go back to one with pieces missing. The blueprint routine then builds it piece by piece."""
    name = prosperity.next_building(sit)
    if not name:
        return DONE
    if walls_beyond(sit):
        return practice(sit)
    memo, here = goods.memo(sit), scripts.position(sit.me)
    site = (prosperity.notes(sit).get("buildings") or {}).get(name)
    if site:
        times, share = memo.setdefault("back", {}).get(name, (0, None))
        times = times if share == site["share"] else 0  # it has grown since, or she has found another piece missing
        if times >= goods.GIVE_UP:
            return None
        door = prosperity.front(name, site)
        if scripts.away(here, door) > 1:
            return [{"do": "travel", "x": door[0], "y": door[1]}]
        memo["back"][name] = [times + 1, site["share"]]
        sit.box["project"] = {"name": name, "x": site["x"], "y": site["y"], "z": site["z"], "tries": {}, "skipped": [], "unavailable": [], "started": int(time.time())}
        return [{"do": "wait", "ticks": 1}]
    home = scripts.base(sit)
    if not memo.get("ground") and home and scripts.away(here, home) > prosperity.SITE:
        return scripts.go_home(sit)
    if blueprints.choose_site(name, sit.observation):
        memo.pop("ground", None)
        return [{"do": "blueprint", "name": name}]
    # The search goes in widening circles round where it began: in a jungle, or among rocks, there may be no room near by.
    walk = maker.works(sit).roam("ground", memo.setdefault("ground", list(home or here)))
    if not walk:
        memo.pop("ground")
    return walk


def practice(sit):
    """A small thing she has never made: each new kind teaches her crafting, which a log wall takes."""
    works = maker.works(sit)
    step = works.settle()
    return works.practise() if step == DONE else step


# What goes into it ----------------------------------------------------------------------------------------------


def _floor(site):
    """The open tiles of a building, the ones farthest from its door first and the bed's last: [(x, y, wall beside it)]."""
    grid = blueprints.BLUEPRINTS[site["name"]]["grid"]
    cells = {(col, row): symbol for row, line in enumerate(grid) for col, symbol in enumerate(line)}
    door = next((cell for cell, symbol in cells.items() if symbol == "D"), (0, 0))
    tiles = []
    for (col, row), symbol in cells.items():
        if symbol in ".b":
            wall = next((name for name, (dx, dy) in blueprints.DIRS.items() if cells.get((col + dx, row - dy)) == "#"), "")
            tiles.append((symbol == "b", -abs(col - door[0]) - abs(row - door[1]), row, col, wall))
    return [(site["x"] + col, site["y"] - row, wall) for _, _, row, col, wall in sorted(tiles)]


def _go_in(sit, tile):
    here = scripts.position(sit.me)
    return DONE if here[:2] == tuple(tile[:2]) else [{"do": "travel", "x": tile[0], "y": tile[1]}]


def furnish(sit, thing):
    """Make something for the room and set it down there, each thing on a tile of its own while there is one."""
    owned = prosperity.house(sit)
    if not owned:
        return None
    site = prosperity.site_of(sit, owned)
    tiles = _floor(site)
    if thing.key == "mat":
        return _matting(sit, thing, site, tiles)
    # Only what stays there takes a tile up: a chisel she laid down to work with would send her on to the next one, chisel in hand.
    used = {tuple(place[:2]) for key, place in (prosperity.notes(sit).get("things") or {}).items() if key in goods.BY_KEY and goods.BY_KEY[key].place == "room"}
    tile = next((tile for tile in tiles[:-1] if tile[:2] not in used and (thing.key != "sign" or tile[2])), tiles[0])
    extra = {}
    if thing.key == "sign":  # hung on the wall she faces, and only a sign with a name on it makes a named house
        extra = {"do": "build", "dir": tile[2], "choose": f"{sit.box.get('character') or 'My'}{chr(39) + 's' if sit.box.get('character') else ''} house"}
    return goods.make(sit, thing, spot=lambda sit: _go_in(sit, tile), **extra)


def _matting(sit, thing, site, tiles):
    """Mats on half the floor, all cut before she goes in to lay them."""
    here = scripts.position(sit.me)
    inside = prosperity.room(sit) == site["name"]
    laid = {scripts.place(here, row)[:2] for row in sit.observation.get("nearby") or []
            if isinstance(row, dict) and scripts._distance(row) < 99 and goods.named(row.get("name"), thing.words)} if inside else set()
    wanted = (len(blueprints.interior(site)) + 1) // 2 - len(laid & blueprints.interior(site))
    if inside and wanted <= 0:
        return DONE
    have = goods.count(sit.me, thing.stack)
    if not have or have < wanted and not inside:
        return goods.material(sit, thing.stack, wanted)
    step = _go_in(sit, next((tile for tile in tiles if tile[:2] not in laid), tiles[0]))
    return goods.craft(sit, thing.recipe, thing.stack) if step == DONE else step


def visit(sit):
    """Go in and look round: what the room has and lacks shows only from inside."""
    owned = prosperity.house(sit)
    if not owned:
        return DONE
    if prosperity.room(sit) != owned:
        return _go_in(sit, _floor(prosperity.site_of(sit, owned))[0])
    state = prosperity.notes(sit)
    if (state.get("room") or {}).get("in") != owned or state["room"]["at"] < state.get("played", 0):
        state["room"] = {"in": owned, "have": [], "at": state.get("played", 0)}  # no closed room to judge
    return DONE


# Food put by ----------------------------------------------------------------------------------------------------


def larder(sit):
    """Cooked food to carry: hunted or gathered, and cooked at the fire at home."""
    if not prosperity.meal(sit) and (step := cooking(sit)):
        note_fire(sit.box, step)
        return step
    goods.memo(sit).pop("cooking", None)
    if prosperity.meal(sit):
        return DONE
    return scripts.from_chest(sit, lambda name: sit.kit.is_food(name) and scripts.is_ready(name)) or scripts.hunt(sit)


def cooking(sit):
    """The next step for raw food she carries or has on a fire: lay it on, light the fire, wait beside it, take it off.
    None when there is no such food, or it has had its time."""
    looks = goods.memo(sit).get("cooking", 0)
    if step := scripts.cook(sit, laid=looks > 0):
        return step
    if sit.carrying(sit.kit.is_food):
        return scripts.to_fire(sit, prosperity.HOME_RANGE) or scripts.campfire(sit)
    if not 0 < looks <= COOKING_LOOKS:
        return None
    if sit.nearest(lambda row: scripts.is_fire(sit, row)):
        return [{"do": "wait", "ticks": 50}]
    if not (step := scripts.to_fire(sit, prosperity.HOME_RANGE)):
        goods.memo(sit).pop("cooking")  # a campfire burns up in the end, and the food is gone with it
    return step


def note_fire(box, plan):
    """Keep count of her looks at food on a fire, so that she does not wait there for ever."""
    memo, did = box.setdefault("work", {}), plan[0].get("do") if plan else ""
    if did in ("cook", "wait"):
        memo["cooking"] = 1 if did == "cook" else memo.get("cooking", 0) + 1
    elif did == "pick_up":  # what is off the fire needs no waiting for
        memo.pop("cooking", None)


# The job in hand ------------------------------------------------------------------------------------------------


def _can_wait(sit, job):
    """True for what makes life nicer and no more: a second garment, a mat, bandages to have by her."""
    if job.startswith("wear:"):
        wear = gear.look(sit)
        return bool(wear) and not wear.pressing
    return job in ("mend", "bandages", "greens") or job in goods.BY_KEY and goods.BY_KEY[job].place == "room"


def do(sit, job):
    """The next step of a job: DONE when there is nothing left of it, study.LATER when it has to wait, None when she cannot do it.

    A loose thing with something solid on every side of it is got at the workshop's way, or left where it lies."""
    step = _do(sit, job)
    wanted = step[0].get("target") if isinstance(step, list) and step and step[0].get("do") == "pick_up" else None
    row = next((row for row in sit.rows() if row.get("ref") == wanted), None) if wanted else None
    if not row or not maker.works(sit).walled_in(row):
        return step
    if step := maker.works(sit).pick_up(row):
        return step
    sit.ignored = set(sit.ignored) | {wanted}
    return _do(sit, job)


def _do(sit, job):
    kind, _, subject = job.partition(":")
    maker.works(sit).leash = CLOSE if _can_wait(sit, job) else maker.ROAMS
    if kind in ("chapter", "advance"):
        if kind == "advance":
            prosperity.notes(sit)["advancing"] = subject
        return study.study(sit, subject)
    if kind == "wear":
        return gear.fetch(sit, subject)
    if job in ("dress", "mend", "bandages", "herbs", "antidote", "greens"):
        return {"dress": gear.dress, "mend": gear.mend, "bandages": care.stock, "herbs": care.herbs, "antidote": care.antidote, "greens": greens.step}[job](sit)
    if job in ("house", "visit", "larder"):
        return {"house": house, "visit": visit, "larder": larder}[job](sit)
    if job == "settle":
        return settling.step(sit)
    if job == "bench":
        row, step = study.bench(sit)
        return DONE if row else step
    if job in ("door", "repair"):
        owned = prosperity.house(sit)
        return {"door": homestead.secure, "repair": homestead.repair}[job](sit, prosperity.site_of(sit, owned)) if owned else DONE
    if job == "store":
        return homestead.store(sit)
    if job == "well":
        return homestead.well(sit)
    if job in ("read", "shelve", "book"):
        return {"read": study.read, "shelve": study.shelve, "book": study.open_book}[job](sit)
    thing = goods.BY_KEY[job]
    if thing.makes:
        return maker.works(sit).renew(thing)
    if thing.place == "room":
        return furnish(sit, thing)
    if thing.place == "yard":
        return goods.make(sit, thing, spot=lambda sit: goods.yard(sit, 3 if job == "campfire" else 1))
    if thing.place == "shore":
        return goods.make(sit, thing, spot=goods.shore)
    return goods.get(sit, thing)


def give_up(sit, job, soon=False):
    """A job that will not work out leaves the list, and the sum, until a new chapter opens another way or some time has passed."""
    prosperity.give_up(sit, job, soon)
    kind, _, subject = job.partition(":")
    if kind in ("chapter", "advance"):
        study.notes(sit)["set_aside"].append(subject)


def _again(sit):
    """Take a chapter up again once its rest is over."""
    aside, out = study.notes(sit)["set_aside"], goods.memo(sit).get("out") or {}
    for subject in list(aside):
        jobs = [job for job in ("chapter:" + subject, "advance:" + subject) if job in out]
        if jobs and not any(goods.given_up(sit, job) for job in jobs):
            aside.remove(subject)
            study.notes(sit)["beyond"].pop(subject, None)
            for job in jobs:
                out.pop(job)


def _clock(memo):
    """Add the time since her last turn at work to what the job in hand has taken her. {job: seconds}"""
    now, spent = time.time(), memo.setdefault("spent", {})
    if job := memo.get("now"):
        spent[job] = spent.get(job, 0) + min(max(0, now - memo.get("clock", now)), TURN)
    memo["clock"] = now
    return spent


def _too_long(spent, job, efforts):
    """True when a thing to make takes her far longer than it was reckoned at: something about it goes wrong."""
    return job in goods.BY_KEY and spent.get(job, 0) > max(AT_LEAST, TIMES * LOG_TIME * efforts.get(job, 0))


def settles(sit):
    """True while the walk to a good place goes before everything else, her first tools too: a fire and a bench would tie her to a bad one."""
    return study.scholar(sit) is not None and getattr(sit.kit, "tree", None) is not None and settling.due(sit) and not prosperity.given_up(sit, "settle")


def step(sit, stuck=False):
    """What to do next to get on, or None when there is nothing left to do. stuck: the job in hand keeps coming to nothing."""
    if study.scholar(sit) is None or getattr(sit.kit, "tree", None) is None:
        return None
    _again(sit)
    for care_of in (care.sweep, homestead.free_door):
        if (step := care_of(sit)) != DONE:
            return step
    memo = goods.memo(sit)
    steps, now, waiting = memo.setdefault("steps", {}), memo.get("now"), memo.get("waiting")
    spent = _clock(memo)
    if stuck and now:
        give_up(sit, now)
    left = prosperity.jobs(sit)
    efforts = memo["efforts"] = {job.name: max(job.effort, (memo.get("efforts") or {}).get(job.name, 0) if job.name in spent else 0) for job in left}
    if _too_long(spent, now, efforts):
        give_up(sit, now, soon=True)
        left = [job for job in left if job.name != now]
    names = [job.name for job in left]
    if subject := prosperity.next_era(sit, left):
        names.insert(0, "advance:" + subject)
    if now not in names:
        steps.pop(now, None)  # it is done
        spent.pop(now, None)
    # One job at a time, then the one that waited for a fire, but a meal before she is starving, and a cure for poison or against scurvy. To
    # change clothes or pick a herb takes a moment, and a chapter somebody else has written is read in a minute.
    for name in (waiting, now, "larder" if prosperity.hungry(sit) else now, "greens" if greens.lacks(sit) == greens.DEPLETED else now, "antidote", "read", "herbs", "dress"):
        if name in names:
            names.remove(name)
            names.insert(0, name)
    later = ""
    for name in names:
        try:
            plan = do(sit, name)
        except Exception:  # a fault in one job must not end her life: it is noted, and the job set aside
            print(f"fault in the job {name}:\n{traceback.format_exc()}")
            plan = None
        if plan == study.LATER:
            memo["waiting"] = later = later or name  # the first of them comes first again
            if maker.works(sit).soon():
                plan = [{"do": "wait", "ticks": 50}]
        if plan in (DONE, study.LATER):
            continue
        if plan and (beast := beasts.awaits(sit.box, plan, sit.observation)):
            sit.kept_off = beast  # another job until it has gone from there
            continue
        if plan and steps.get(name, 0) < (prosperity.LONG_LIMIT if ":" in name or goods.BY_KEY.get(name, goods.SPADE).makes else prosperity.WORK_LIMIT):
            memo["now"], steps[name] = name, steps.get(name, 0) + 1
            return plan
        give_up(sit, name)
    memo["now"] = ""
    plan = study.linger(sit)
    if not plan or beasts.awaits(sit.box, plan, sit.observation):
        return None
    memo["now"] = "linger"
    return plan


# The director may order it by name too ({"script": "progress"}).
scripts.SCRIPTS["progress"] = lambda sit: step(sit) or DONE
