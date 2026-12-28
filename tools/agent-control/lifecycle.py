"""Ada's life between runs: where the character is, when a new one is needed, and the watcher that must stay up.

The watcher (autopilot.py --watch --autonomous) asks a Life for the lands of the shard group instead of polling one
port. Life keeps one fact on disk, the land the character was last seen in, and from it decides each time:

  the land lists a living character      play it there
  the land says the character left       look for them in the land they went to
  the land does not answer               wait; when another land is up, ask it to wake that one, as a traveller would
  the land answers and lists nobody      after a grace time, start a new life in the home land

A new life starts only when the land they were last in, and every other land that answers, says there is no living
character. A land that refuses the agent's token is left alone for a while: the game locks an address out after a few
refused logins.
"""

import json
import os
import time

GONE_CONFIRM = 60  # seconds a land must keep saying nobody is there before a new life starts
ARRIVAL_WAIT = 900  # the same after a journey: a crossing settles, or is turned back, within this time
UNANSWERED = 60  # seconds a land may stay silent before another land is asked to wake it
WAKE_EVERY = 300
REFUSED_WAIT = 1800
SPAWN_RETRY = 60
SEARCH_EVERY = 300  # seconds between looks at every other land: one that sleeps takes its whole timeout to say nothing
STATE_FILE = "life.json"
HEARTBEAT = "watcher.alive"
REFUSED = ("unauthorized", "forbidden", "locked_out", "bad_token", "denied")


def load_lands(path):
    """Region id -> game port, from the host's group.json. Read on every poll, since a land's port can change."""
    with open(path, encoding="utf-8-sig") as handle:
        group = json.load(handle)
    lands = {}
    for region in group.get("regions") or []:
        if isinstance(region, dict) and isinstance(region.get("id"), str) and type(region.get("port")) is int:
            lands[region["id"]] = region["port"]
    if not lands:
        raise ValueError("the group file names no regions")
    return lands


def write_json(path, data):
    with open(path + ".tmp", "w", encoding="utf-8") as out:
        json.dump(data, out, indent=1)
    os.replace(path + ".tmp", path)


def beat(log_dir, now=time.time):
    """Mark the watcher as alive, for the host service (scripts/shard-group/agent_runs.py)."""
    try:
        with open(os.path.join(log_dir, HEARTBEAT), "w", encoding="utf-8") as out:
            out.write(str(int(now())))
    except OSError:
        pass  # a missed beat is made up by the next one


class Life:
    def __init__(self, group_path, home, name, log_dir, make_client, goal="", clock=time.monotonic):
        self.group_path, self.home, self.name, self.goal = group_path, home, name, goal
        self.make_client, self.clock = make_client, clock
        self.log_dir, self.path = log_dir, os.path.join(log_dir, STATE_FILE)
        self.lands = load_lands(group_path)
        if home not in self.lands:
            raise ValueError(f"{home} is not a land of this group")
        self.clients = {}  # (land, port) -> client
        self.refused = {}  # land -> when it may be asked again
        self.region = home
        self.known = False  # whether a file or a land told us where the character is
        self.followed = ""  # the last journey followed, so an old one is not followed again after a later death
        try:
            with open(self.path, encoding="utf-8") as handle:
                saved = json.load(handle)
            self.followed = str(saved.get("followed") or "")
            if saved.get("region") in self.lands:
                self.region, self.known = saved["region"], True
        except (OSError, ValueError, AttributeError):
            pass
        self.gone_since = self.silent_since = None
        self.asked_wake = self.asked_spawn = self.searched = None
        self.travelling = False
        self.watching = False  # True in the watcher, False in the run that plays the character
        self.status = ""

    def say(self, text):
        if text != self.status:
            print(text, flush=True)
            self.status = text

    def _refresh(self):
        try:
            self.lands = load_lands(self.group_path)
        except (OSError, ValueError) as exc:  # being rewritten: keep the ports we have
            self.say(f"could not read the group file: {exc}")

    def client(self, land):
        key = (land, self.lands[land])
        if key not in self.clients:
            self.clients = {k: v for k, v in self.clients.items() if k[0] != land}
            self.clients[key] = self.make_client("127.0.0.1", self.lands[land])
        return self.clients[key]

    def ask(self, land, action, args=None):
        """(result, error) of one request to a land; error is "silent" when it does not answer."""
        if land not in self.lands or self.refused.get(land, 0) > self.clock():
            return None, "refused" if land in self.lands else "silent"
        if self.watching:
            beat(self.log_dir)  # a round over many sleeping lands takes minutes
        try:
            reply = self.client(land).request(action, args or {})
        except Exception as exc:  # stopped, asleep or saving
            return None, f"silent ({exc})"
        if reply.get("ok"):
            return reply.get("result") or {}, ""
        error = str(reply.get("error") or "failed")
        if error in REFUSED:
            self.refused[land] = self.clock() + REFUSED_WAIT
            return None, "refused"
        return None, f"{error} {reply.get('detail', '')}".strip()

    def settle(self, land, travelling=False):
        if land != self.region or not self.known or travelling:
            self.region, self.known = land, True
            try:
                write_json(self.path, {"region": land, "name": self.name, "followed": self.followed})
            except OSError as exc:
                self.say(f"could not write {self.path}: {exc}")
        self.travelling = travelling
        self.gone_since = self.silent_since = None

    @staticmethod
    def living(result):
        return [row for row in (result or {}).get("characters") or []
                if isinstance(row, dict) and row.get("kind") == "spawned" and row.get("stat") != 2]

    def poll(self):
        """Rows to play in self.region right now (possibly none, while waiting or starting a new life)."""
        self._refresh()
        now = self.clock()
        result, error = self.ask(self.region, "character_list")
        if result is None:
            self.gone_since = None
            self.silent_since = now if self.silent_since is None else self.silent_since
            self.say(f"{self.region}: {error}; waiting for it")
            if error == "refused":
                return None
            if now - self.silent_since >= UNANSWERED and (self.asked_wake is None or now - self.asked_wake >= WAKE_EVERY):
                self.asked_wake = now
                self.wake(self.region)
            if not self.known and (self.searched is None or now - self.searched >= SEARCH_EVERY):
                self.search()
            return None
        self.silent_since = None
        rows = self.living(result)
        if rows:
            self.settle(self.region)
            self.say(f"{rows[0].get('name')} is in {self.region}")
            if not rows[0].get("lasting") and self.region == self.home:
                # Placed by hand: make them the agent's own character, so a restart of the land keeps them.
                self.ask(self.region, "character_spawn", {"start": True})
            return result.get("characters")
        left = [row for row in result.get("departed") or [] if isinstance(row, dict) and row.get("destination") in self.lands]
        journey = f"{self.region}|{left[-1].get('ref')}|{left[-1].get('time')}" if left else ""
        if left and journey != self.followed and left[-1]["destination"] != self.region:
            self.say(f"{left[-1].get('name')} left {self.region} for {left[-1]['destination']}")
            self.followed = journey
            self.settle(left[-1]["destination"], travelling=True)
            return None
        self.gone_since = now if self.gone_since is None else self.gone_since
        wait = ARRIVAL_WAIT if self.travelling else GONE_CONFIRM
        if now - self.gone_since < wait:
            self.say(f"nobody of ours is alive in {self.region}; making sure before a new life starts")
            return None
        if self.asked_spawn is None or now - self.asked_spawn >= SPAWN_RETRY:
            self.asked_spawn = now
            if not self.search():
                self.start()
        return None

    def search(self):
        """Look for a living character in the other lands that answer; True when one was found."""
        self.searched = self.clock()
        for land in self.lands:
            if land == self.region:
                continue
            result, _ = self.ask(land, "character_list")
            if self.living(result):
                self.settle(land)
                return True
        return False

    def wake(self, land):
        for other in [self.home] + [name for name in self.lands if name != self.home]:
            if other == land:
                continue
            result, _ = self.ask(other, "land_wake", {"region": land})
            if result is not None:
                self.say(f"asked {other} to wake {land}: {result.get('state')} {result.get('why') or ''}".rstrip())
                return True
        return False

    def start(self):
        result, error = self.ask(self.home, "character_spawn", {"start": True, "name": self.name})
        if result is None:
            self.say(f"a new life cannot start in {self.home} yet: {error}")
            return
        self.settle(self.home)
        self.say(f"a new life started for {self.name} in {self.home} at ({result.get('x')},{result.get('y')})")

    def ready(self, land):
        """"" when the character may travel to land and be played there, else why not (yet)."""
        self._refresh()
        if land not in self.lands:
            return "nobody could play you there"
        result, error = self.ask(land, "character_list")
        if result is not None:
            return ""
        if error == "refused":
            return "that land does not know you yet, so you would be stuck there"
        if self.wake(land):
            return "that land is still waking up; try again in a minute"
        return "that land is not answering"

    def child_env(self):
        return dict(os.environ, CIV13_HOST="127.0.0.1", CIV13_PORT=str(self.lands[self.region]))
