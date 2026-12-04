"""Service the explicitly assigned inactive slots on one Civ13 world."""

import argparse
from concurrent.futures import ThreadPoolExecutor, wait
from functools import partial
import json
import os
import sys
import time

from autopilot import ask_ollama, chat_endpoint, load_player_help_config
from civ13_agent import AgentClient, AgentError


DIRECTIONS = {"north", "south", "east", "west"}
CHOICE_SECONDS = 3.0


def choose_rock(ask, directions):
    options = [f"{i + 1}. {direction}" for i, direction in enumerate(directions)]
    messages = [
        {"role": "system", "content": 'Choose one reachable rock for gathering flint. Reply with {"rock": <listed number>}.'},
        {"role": "user", "content": "\n".join(options)},
    ]
    try:
        answer = json.loads(ask(messages))
    except (OSError, ValueError, TypeError, AttributeError):
        return 0
    index = answer.get("rock") if isinstance(answer, dict) else None
    return index - 1 if type(index) is int and 1 <= index <= len(options) else 0


class Worker:
    def __init__(self, client, ask=None, clock=time.monotonic):
        self.client = client
        self.ask = ask
        self.clock = clock
        self.executor = ThreadPoolExecutor(max_workers=1) if ask else None
        self.decision = None
        self.offset = 0

    def close(self):
        if self.executor:
            self.executor.shutdown(wait=False, cancel_futures=True)

    def cycle(self, *, wait_for_choice=False):
        reply = self.client.request("character_list")
        if not reply.get("ok"):
            return
        jobs = reply["result"].get("inactive_jobs", [])
        if not jobs:
            if self.decision and self.decision[3].done():
                self.decision = None
            return
        self.offset %= len(jobs)
        jobs = jobs[self.offset:] + jobs[:self.offset]
        self.offset += 1
        current_ids = {(job["ref"], job["job"]) for job in jobs}
        if self.decision and self.decision[0] not in current_ids and self.decision[3].done():
            self.decision = None
        for entry in jobs:
            try:
                self.advance(entry, wait_for_choice=wait_for_choice)
            except (AgentError, OSError, TimeoutError) as exc:
                print(f"Inactive job request failed: {exc}", file=sys.stderr)

    def advance(self, entry, *, wait_for_choice=False):
        character, grant = entry["ref"], entry["job"]
        reply = self.client.request("character_observe", {"character": character})
        if not reply.get("ok"):
            return
        view = reply["result"]
        if view.get("job") != grant or view.get("status") != "waiting":
            return
        if not isinstance(view.get("guard"), str):
            return
        if view.get("action") == "study_toolmaking":
            if view.get("ready"):
                self.client.request("character_queue", {"character": character, "job": grant, "guard": view["guard"],
                                                        "actions": [{"do": "study_toolmaking"}]})
            return
        rocks = view.get("rocks", [])[:4]
        if not rocks:
            return
        targets = tuple(rock["target"] for rock in rocks)
        job = (character, grant)
        index = 0
        if self.decision and self.decision[0] == job:
            _, chosen_targets, deadline, future = self.decision
            if future.done():
                self.decision = None
                if targets == chosen_targets and self.clock() <= deadline:
                    index = future.result()
            elif self.clock() < deadline:
                return
        elif self.executor and self.decision is None and len(rocks) > 1:
            directions = [rock.get("direction") for rock in rocks]
            directions = [value if value in DIRECTIONS else "here" for value in directions]
            future = self.executor.submit(choose_rock, self.ask, directions)
            deadline = self.clock() + CHOICE_SECONDS
            self.decision = (job, targets, deadline, future)
            if wait_for_choice:
                wait((future,), timeout=max(0, deadline - self.clock()))
                self.advance(entry)
            return
        self.client.request("character_queue", {"character": character, "job": grant, "guard": view["guard"],
                                                "actions": [{"do": "gather_flint", "target": targets[index]}]})


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--once", action="store_true", help="poll each current job once then exit")
    parser.add_argument("--choose-with-model", action="store_true", help="use the configured model to choose among reachable rocks")
    parser.add_argument("--player-help-config", help="override the existing model configuration path")
    args = parser.parse_args(argv)
    ask = None
    if args.choose_with_model:
        config = load_player_help_config(args.player_help_config)
        if (not config.get("model") or not config.get("ollama_url") or type(config.get("num_ctx")) is not int
                or config["num_ctx"] < 1):
            parser.error("model choices require an existing model, Ollama URL and context limit")
        url = chat_endpoint(config["ollama_url"])
        token = os.environ.get(config.get("auth_token_env") or "CIV13_OLLAMA_TOKEN")
        ask = partial(ask_ollama, url, config["model"], token=token, timeout=CHOICE_SECONDS,
                      num_ctx=config["num_ctx"], think=config.get("think") is True)
    worker = Worker(AgentClient.from_env(timeout=3.0, correlated=True), ask=ask)
    try:
        while True:
            try:
                worker.cycle(wait_for_choice=args.once)
            except (AgentError, OSError, TimeoutError) as exc:
                print(f"Inactive job poll failed: {exc}", file=sys.stderr)
                if args.once:
                    return 1
            if args.once:
                return 0
            time.sleep(1)
    except KeyboardInterrupt:
        return 0
    finally:
        worker.close()


if __name__ == "__main__":
    raise SystemExit(main())
