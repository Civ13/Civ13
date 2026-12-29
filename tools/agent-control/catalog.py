"""Agent control action catalog shared by the CLI, MCP server and tests.

Keep in sync with agent_control_actions() in
code/modules/agent_control/agent_control.dm; tests/agent_control checks both.
"""

TARGET = {
    "type": "string",
    "description": (
        'An object: a ref like "[0x2000001]", "ckey:<ckey>" (that player\'s mob), '
        '"client:<ckey>", "turf:x,y,z", "world", "global" or "global:<var>" (e.g. global:ticker).'
    ),
}
VALUE = {
    "description": (
        'A number, string, boolean or null; or an object {"ref": "[0x..]"}, {"type": "/obj/item"}, '
        '{"ckey": "name"}, {"turf": [x, y, z]}, {"text": "..."} or {"list": [...]}.'
    ),
}
CHARACTER = {"type": "string", "description": "Ref of a character from character_list or character_spawn."}
WINDOW = {"type": "string", "description": "topic/close_window: a window name from character_observe windows"}
SLOT = {"type": "string", "enum": ["back", "mask", "belt", "id", "l_ear", "r_ear", "eyes", "gloves", "head", "shoes", "suit", "uniform", "l_store", "r_store", "shoulder"], "description": "equip: the slot to put the held item in"}
LINK = {"type": "integer", "minimum": 1, "description": "topic: the number of a link in that window"}
LINK_LABEL = {"type": "string", "description": "topic: a link's label, instead of its number"}
DRIVE_CONTROL = {"type": "string", "enum": ["forward", "reverse", "turn_left", "turn_right", "gear_up", "gear_down", "climb", "descend"], "description": "drive: the driver's seat HUD button to press"}
CHARACTER_ACTIONS = ["move", "face", "say", "emote", "click", "use", "craft", "equip", "take", "examine", "drop", "swap_hand", "intent", "resist", "board", "disembark", "drag", "verb", "throw", "ooc", "bug_report", "topic", "close_window", "stance", "drive", "screen", "walk_to", "wake", "sail_crossing"]
RECIPE = {"type": "string", "description": 'craft: a recipe from character_observe self.craftable, e.g. "sharpened stick" or "group/title".'}
ZONE = {"type": "string", "enum": ["head", "eyes", "mouth", "chest", "groin", "l_arm", "r_arm", "l_hand", "r_hand", "l_leg", "r_leg", "l_foot", "r_foot"], "description": "click: the body part to aim at, e.g. a bleeding limb to bandage"}
ONTO = {"type": "string", "description": "drag: what the target is dragged onto, e.g. a boat ref (target is your own ref from self, or a crate)"}
CHOOSE = {"type": "string", "description": "answer to a menu the step opens, e.g. \"Tunnel\" for a shovel"}
VERB = {"type": "string", "description": 'verb: a verb name from character_observe self.verbs, self.item_verbs or a nearby row\'s verbs, e.g. "Lie Down" (target picks whose verb; onto or text is its argument)'}
EXPECT_NAME = {"type": "string", "description": "refuse the step (target_changed) unless the target's name still contains this, e.g. the name observe showed"}
UNTIL = {"type": "object", "additionalProperties": False, "description": "with repeat: stop early once a new message contains message, the active hand holds an item whose name contains holding, or its stack reaches amount", "properties": {
    "message": {"type": "string"}, "holding": {"type": "string"}, "amount": {"type": "integer", "minimum": 1}}}
ITEM = {"type": "string", "description": 'take: the name of a carried or worn item to take into the empty active hand, e.g. "sharpened flint".'}


def _schema(properties=None, required=()):
    return {"type": "object", "properties": properties or {}, "required": list(required), "additionalProperties": False}


ACTIONS = {
    "discover": ("observe", "List actions, this agent's scopes and rights, and handover settings.", _schema()),
    "status": ("observe", "Server, round, map, season and persistence status.", _schema()),
    "players": ("observe", "Connected players with their mob, health, area and admin rank.", _schema()),
    "inspect": ("observe", "Describe one object: type, location, contents and mob state.", _schema({"target": TARGET}, ["target"])),
    "look": ("observe", "List turfs and visible objects around a target (radius 0-7).", _schema({"target": TARGET, "radius": {"type": "integer", "minimum": 0, "maximum": 7}}, ["target"])),
    "context_menu": ("observe", "What right-clicking a tile (at, default the target's own) would list for a mob, and what is left out and why: another storey, invisible, no clicks, or blanked for their client.", _schema({"target": TARGET, "at": TARGET}, ["target"])),
    "find": ("observe", "Find atoms of a type, optionally on one z-level or matching a name.", _schema({"type": {"type": "string"}, "z": {"type": "integer"}, "name": {"type": "string"}, "limit": {"type": "integer", "minimum": 1, "maximum": 200}}, ["type"])),
    "logs": ("observe", "Recent admin log lines, including every agent action. kind \"food\" returns recent food toxin swallows with source, amounts and cause.", _schema({"count": {"type": "integer", "minimum": 1, "maximum": 200}, "kind": {"type": "string", "enum": ["admin", "food"]}})),
    "job": ("observe", "Result of a proc or verb call that was still running.", _schema({"job": {"type": "string"}}, ["job"])),
    "get_vars": ("vars_read", "Read variables of an object or global. Omit names for a summary of all; when that is too large, read it in pages with offset and limit until next_offset is null. Secrets answer {\"protected\": true}.", _schema({"target": TARGET, "names": {"type": "array", "items": {"type": "string"}, "maxItems": 100}, "offset": {"type": "integer", "minimum": 0, "description": "Variables to skip in a summary."}, "limit": {"type": "integer", "minimum": 1, "maximum": 500, "description": "Variables in one page of a summary (default 200)."}}, ["target"])),
    "extract": ("vars_read", "Copy an object and what it links to (contents and variables, nearest first) out of the running world, read-only. Fetch the copy with extract_read. Rows say whether a save keeps the object and list the shown variables a save would drop.", _schema({"target": TARGET, "depth": {"type": "integer", "minimum": 0, "maximum": 8, "description": "Links to follow from the target (default 2)."}, "limit": {"type": "integer", "minimum": 1, "maximum": 5000, "description": "Most objects to copy (default 500)."}, "all": {"type": "boolean", "description": "Also variables that still have their default."}, "contents_only": {"type": "boolean", "description": "Follow contents, not variables."}, "frozen": {"type": "boolean", "description": "Read everything in one go, so nothing changes in between; at most 200 objects."}}, ["target"])),
    "extract_read": ("vars_read", "Progress of an extract, or one part of a finished one. end forgets it.", _schema({"extract": {"type": "string"}, "part": {"type": "integer", "minimum": 1}, "end": {"type": "boolean"}}, ["extract"])),
    "save_record": ("observe", "The record of recent saves and restores. verify also checks map_saves/ and map_backups/ on disk against it.", _schema({"verify": {"type": "boolean"}})),
    "processes": ("observe", "What each background process cost in the last full minute, dearest first: percent of every tick, runs, average and highest percent of a tick per run, runs that stopped at the tick budget, and runs that slept (their cost is not counted).", _schema()),
    "set_var": ("vars_write", "Set one variable on an object or global (logged with old and new value).", _schema({"target": TARGET, "name": {"type": "string"}, "value": VALUE}, ["target", "name", "value"])),
    "call_proc": ("call_proc", "Call a proc on an object, or a global proc when target is omitted.", _schema({"target": TARGET, "proc": {"type": "string"}, "arguments": {"type": "array", "items": VALUE, "maxItems": 16}}, ["proc"])),
    "list_verbs": ("admin_verbs", "Admin verbs this agent's configured rights allow.", _schema()),
    "call_verb": ("admin_verbs", "Run an allowed admin verb by name or path, with optional arguments.", _schema({"verb": {"type": "string"}, "arguments": {"type": "array", "items": VALUE, "maxItems": 16}}, ["verb"])),
    "announce": ("message", "Announce a message to every player.", _schema({"text": {"type": "string"}}, ["text"])),
    "admin_pm": ("message", "Send a private admin message to one player.", _schema({"ckey": {"type": "string"}, "text": {"type": "string"}}, ["ckey", "text"])),
    "narrate": ("message", "Narrate text to one player, or to everyone when ckey is omitted.", _schema({"ckey": {"type": "string"}, "text": {"type": "string"}}, ["text"])),
    "asay": ("message", "Post a message to the online admins.", _schema({"text": {"type": "string"}}, ["text"])),
    "kick": ("moderation", "Disconnect a non-admin player.", _schema({"ckey": {"type": "string"}, "reason": {"type": "string"}}, ["ckey"])),
    "start_round": ("server", "Start the round now from the lobby.", _schema()),
    "restart": ("server", "Restart the world in five seconds (refused during saves).", _schema({"confirm": {"type": "boolean"}, "reason": {"type": "string"}}, ["confirm"])),
    "spawn_atom": ("spawn", "Create 1-20 objects or mobs of a type at a target's turf.", _schema({"type": {"type": "string"}, "target": TARGET, "amount": {"type": "integer", "minimum": 1, "maximum": 20}}, ["type", "target"])),
    "delete_atom": ("spawn", "Delete an object or a mob without a connected player.", _schema({"target": TARGET}, ["target"])),
    "character_spawn": ("characters", "Create a character this agent controls (no ckey needed). With start, a new life begins as a new player's would, where the map picks, and an own character that is still alive is returned instead. With job, it joins like a late joiner: that job's clothes, kit and spawn point.", _schema({"target": TARGET, "start": {"type": "boolean", "description": "Start a new life where the map would start a new player; needs no target."}, "type": {"type": "string"}, "name": {"type": "string"}, "job": {"type": "string", "description": 'A late-join job title on this map, e.g. "Nomad".'}, "stay": {"type": "boolean", "description": "With job: start at the target instead of the job's spawn point."}, "origin": {"type": "string", "description": "A people of this land (id or name, e.g. \"inca\"): gives the mother tongue, name and looks. Default: the people of the birthplace."}})),
    "character_list": ("characters", "Characters this agent may control, including player handovers and characters that arrived from another region; departed lists characters that left through a region gate.", _schema()),
    "land_wake": ("characters", "Ask the host to wake a sleeping land of this group, as a traveller's arrival would. Returns its state: READY, WAKING (eta in seconds) or CLOSED (why).", _schema({"region": {"type": "string"}}, ["region"])),
    "character_session": ("characters", "Check the host-enrolled dedicated slot or continue its settled character with current regional custody. Returns the authoritative region ID when another region is home.", _schema({"resume": {"type": "boolean"}, "expected_slot": {"type": "string"}, "expected_region": {"type": "string"}})),
    "character_join": ("characters", "Submit ordinary Join setup for the host-enrolled dedicated slot. Follow Gateway to the proper region. For post-death entry use the current reenter receipt supplied by character_session and wait for the ordinary cooldown.", _schema({
        "setup": _schema({"name": {"type": "string"}, "gender": {"type": "string", "enum": ["male", "female"]},
                          "age": {"type": "integer"}, "blood": {"type": "string"},
                          "traits": {"type": "array", "items": {"type": "string"}}}, ["name"]),
        "reenter": {"type": "string"},
    }, ["setup"])),
    "character_observe": ("characters", "What a character sees, its own state, messages it heard since an id, its action queue with results since queue_since, prompts the game raised that no step answered, menu windows it was shown (text and numbered links), and sounds it heard. With since_rev (the rev of the last observe) nearby lists only rows that appeared or changed, plus nearby_removed refs. wait_s holds the call until something is new.", _schema({
        "character": CHARACTER, "radius": {"type": "integer", "minimum": 1, "maximum": 7}, "since": {"type": "integer"}, "queue_since": {"type": "integer"},
        "since_rev": {"type": "integer", "description": "rev from the previous observe: return only nearby changes"},
        "prompt_since": {"type": "integer", "description": "prompts after this id (last_prompt)"},
        "window_since": {"type": "integer", "description": "menu windows shown or refreshed after this id (last_window)"},
        "sound_since": {"type": "integer", "description": "sounds after this id (last_sound)"},
        "footsteps": {"type": "boolean", "description": "include footstep sounds (default false)"},
        "brief": {"type": "boolean", "description": "for asking often while it works, walks or drives: health, the vehicle it drives, queue results, mobs, walls and fires only"},
        "wait_s": {"type": "number", "minimum": 0, "maximum": 60, "description": "wait up to this many seconds for a new message, queue result (queue_since), prompt (prompt_since), sound (sound_since) or nearby change (since_rev)"},
    }, ["character"])),
    "character_view": ("characters", "A picture of what a character sees: its view (radius 1-7, default 7) as an appearance dump with overlays, colours, planes and lighting (and the HUD when a player is in the body), the byond-devtools ingame format. The server sends it in parts (part, view); the client and MCP tool fetch them all and, with BYOND_DEVTOOLS set to a byond-devtools checkout, return it rendered as a PNG, animated with frames > 1. The render report lists undrawn: things in view a player could click that drew nothing.", _schema({
        "character": CHARACTER, "radius": {"type": "integer", "minimum": 1, "maximum": 7},
        "frames": {"type": "integer", "minimum": 1, "maximum": 8, "description": "snapshots to take (client side); more than 1 makes an animated PNG"},
        "interval_s": {"type": "number", "minimum": 0.2, "maximum": 10, "description": "seconds between snapshots (default 1)"},
        "view": {"type": "integer", "description": "with part > 1: the view id part 1 returned"},
        "part": {"type": "integer", "minimum": 1, "description": "which part of the dump text (the client fetches them all when omitted)"},
    }, ["character"])),
    "character_act": ("characters", "Make a character act: move, face, say, emote, click, use, craft, equip, take, examine, drop, swap_hand, intent, resist, board (a raft or boat next to you), disembark, drag (target onto onto), verb (a right-click or panel verb of yourself, a held or worn item or something next to you) throw (the held item at target), topic (press a numbered link of a menu window from character_observe windows), close_window, stance (HUD toggles: move, defense, tactic, secondary, face_lock, aim), or drive (driver's seat HUD: control forward, reverse, turn_left, turn_right, gear_up, gear_down, climb, descend), or walk_to (target, or x and y: walk the quickest route up to 32 tiles there, as a player's Ctrl+click does; queue only, its receipt says arrived or why it stopped); use with alternate presses the secondary-use key; screen presses an action of an open machine screen (character_observe screens) or closes it; equip takes an optional slot; board, disembark, drag, verb, throw, topic and screen (except close) only through character_queue. While driving a boat, move steers it one tile; in a car, tank or aircraft seat, or holding turret or drone controls, move presses that arrow key (east/west turn, north/south pick forward/reverse while stopped or change turret range).", _schema({
        "character": CHARACTER,
        "do": {"type": "string", "enum": CHARACTER_ACTIONS},
        "recipe": RECIPE,
        "item": ITEM,
        "amount": {"type": "integer", "minimum": 1},
        "dir": {"type": "string", "enum": ["north", "south", "east", "west", "northeast", "northwest", "southeast", "southwest"]},
        "break_off": {"type": "boolean", "description": "move: step away from timed work that is still going on (self.busy), which ends it; without this a move waits for the work"},
        "text": {"type": "string"},
        "target": TARGET,
        "x": {"type": "integer", "minimum": 1, "description": "walk_to: map x of the destination on your level (instead of target)"},
        "y": {"type": "integer", "minimum": 1, "description": "walk_to: map y of the destination"},
        "modifier": {"type": "string", "enum": ["shift", "ctrl", "alt", "middle"]},
        "intent": {"type": "string", "enum": ["help", "disarm", "grab", "harm"]},
        "choose": CHOOSE,
        "zone": ZONE,
        "onto": ONTO,
        "name": VERB,
        "expect_name": EXPECT_NAME,
        "window": WINDOW,
        "link": LINK,
        "label": LINK_LABEL,
        "slot": SLOT,
        "move": {"type": "string", "enum": ["run", "walk", "sneak", "crawl"], "description": "stance: movement mode"},
        "defense": {"type": "string", "enum": ["dodge", "parry"], "description": "stance"},
        "tactic": {"type": "string", "enum": ["charge", "aim", "rush", "defend"], "description": "stance"},
        "combat": {"type": "string", "enum": ["manual", "measured", "aggressive", "disarming", "low", "guarded", "restrain"], "description": "stance: where attacks aim (manual uses the zone doll)"},
        "secondary": {"type": "string", "enum": ["kick", "jump", "bite"], "description": "stance: the middle-click attack"},
        "face_lock": {"type": "boolean", "description": "stance: keep facing one way while moving"},
        "aim": {"type": "boolean", "description": "stance: gun aim mode (hold fire on a target)"},
        "control": DRIVE_CONTROL,
        "screen": {"type": "string", "description": "screen: a number or title from character_observe screens"},
        "act": {"type": "string", "description": "screen: one of that screen's actions"},
        "page": {"type": "integer", "minimum": 1, "description": "screen: show this part of a long screen in the next character_observe"},
        "kind": {"type": "string", "enum": ["body", "title", "signature", "field_label", "field_answer"], "description": "screen write on paper: what the text is (default body)"},
        "language": {"type": "string", "description": "screen write on paper: a language id from the screen's data (default the character's own)"},
        "field": {"type": "string", "description": "screen write on paper: the blank a field_answer fills, by its section id"},
        "value": {"type": "string", "description": "screen: the action's value, e.g. an id or amount from the screen's data (default 1)"},
        "close": {"type": "boolean", "description": "screen: close it instead"},
        "alternate": {"type": "boolean", "description": "use: the Activate Secondary Object key (gear down, switch turret weapon, drone special)"},
        "hold": {"type": "integer", "minimum": 1, "maximum": 50, "description": "move: deciseconds an arrow key stays down for held turret controls and drones (default 5)"},
    }, ["character", "do"])),
    "character_queue": ("characters", "Queue up to 32 actions (64 pending) that the server runs in order, each when its cooldown allows; results appear in character_observe.", _schema({
        "character": CHARACTER,
        "actions": {"type": "array", "maxItems": 32, "items": {
            "type": "object",
            "properties": {
                "do": {"type": "string", "enum": ["wait"] + CHARACTER_ACTIONS},
                "recipe": RECIPE,
                "item": ITEM,
                "amount": {"type": "integer", "minimum": 1},
                "ticks": {"type": "integer", "minimum": 1, "maximum": 600, "description": "wait only: deciseconds"},
                "dir": {"type": "string", "enum": ["north", "south", "east", "west", "northeast", "northwest", "southeast", "southwest"]},
                "text": {"type": "string"},
                "target": TARGET,
                "destination": {"type": "string", "description": "sail_crossing: the region assigned by the character's owner"},
                "x": {"type": "integer", "minimum": 1, "description": "walk_to: map x of the destination on your level (instead of target)"},
                "y": {"type": "integer", "minimum": 1, "description": "walk_to: map y of the destination"},
                "modifier": {"type": "string", "enum": ["shift", "ctrl", "alt", "middle"]},
                "intent": {"type": "string", "enum": ["help", "disarm", "grab", "harm"]},
                "choose": CHOOSE,
                "zone": ZONE,
                "onto": ONTO,
                "name": VERB,
                "expect_name": EXPECT_NAME,
        "window": WINDOW,
        "link": LINK,
        "label": LINK_LABEL,
        "slot": SLOT,
        "move": {"type": "string", "enum": ["run", "walk", "sneak", "crawl"], "description": "stance: movement mode"},
        "defense": {"type": "string", "enum": ["dodge", "parry"], "description": "stance"},
        "tactic": {"type": "string", "enum": ["charge", "aim", "rush", "defend"], "description": "stance"},
        "combat": {"type": "string", "enum": ["manual", "measured", "aggressive", "disarming", "low", "guarded", "restrain"], "description": "stance: where attacks aim (manual uses the zone doll)"},
        "secondary": {"type": "string", "enum": ["kick", "jump", "bite"], "description": "stance: the middle-click attack"},
        "face_lock": {"type": "boolean", "description": "stance: keep facing one way while moving"},
        "aim": {"type": "boolean", "description": "stance: gun aim mode (hold fire on a target)"},
        "control": DRIVE_CONTROL,
        "screen": {"type": "string", "description": "screen: a number or title from character_observe screens"},
        "act": {"type": "string", "description": "screen: one of that screen's actions"},
        "page": {"type": "integer", "minimum": 1, "description": "screen: show this part of a long screen in the next character_observe"},
        "kind": {"type": "string", "enum": ["body", "title", "signature", "field_label", "field_answer"], "description": "screen write on paper: what the text is (default body)"},
        "language": {"type": "string", "description": "screen write on paper: a language id from the screen's data (default the character's own)"},
        "field": {"type": "string", "description": "screen write on paper: the blank a field_answer fills, by its section id"},
        "value": {"type": "string", "description": "screen: the action's value, e.g. an id or amount from the screen's data (default 1)"},
        "close": {"type": "boolean", "description": "screen: close it instead"},
        "alternate": {"type": "boolean", "description": "use: the Activate Secondary Object key (gear down, switch turret weapon, drone special)"},
        "hold": {"type": "integer", "minimum": 1, "maximum": 50, "description": "move: deciseconds an arrow key stays down for held turret controls and drones (default 5)"},
                "repeat": {"type": "integer", "minimum": 1, "maximum": 30, "description": "run this step up to this many times (each when its cooldown allows); a blocked move or a failure stops it"},
                "until": UNTIL,
            },
            "required": ["do"],
        }},
        "clear": {"type": "boolean", "description": "drop pending steps first (alone, cancels the queue)"},
        "stop_on_failure": {"type": "boolean", "description": "skip the rest when a step fails (default true)"},
    }, ["character"])),
    "character_route": ("characters", "Plan a route for a character to a tile on its level: walking legs, and when deep water is in the way, boat legs with the launch and landing points, boats near the launch and the raft recipe.", _schema({"character": CHARACTER, "target": TARGET, "x": {"type": "integer"}, "y": {"type": "integer"}, "reach": {"type": "integer", "minimum": 0, "maximum": 5, "description": "stop within this many tiles (default 0, or 1 when the goal tile is blocked)"}, "shun": {"type": "array", "items": {"type": "string"}, "description": "refs of creatures the walk keeps 5 tiles away from; past_shunned in the answer means there is no such way"}}, ["character"])),
    "gear_sheet": ("characters", "What kinds of clothing, armor, bags and holders do when worn: slots, the body parts they cover and warm and down to how many degrees, armor, slowing, the wind, sun and rain they keep off, what hangs from them and what they hold.", _schema({"types": {"type": "array", "items": {"type": "string"}, "minItems": 1, "maxItems": 64, "description": "type paths"}}, ["types"])),
    "character_release": ("characters", "Stop controlling a character; spawned ones can be deleted.", _schema({"character": CHARACTER, "delete": {"type": "boolean"}}, ["character"])),
    "visit_status": ("visits", "The running nomad visit (raid or trade): state, party, nearby people, new events since an id, the cue the leader is about to say, and the orders allowed now.", _schema({"since": {"type": "integer"}})),
    "visit_order": ("visits", "Order the running nomad visit: say, retreat, assault, bargain, tactic, focus, loot or price. The party controller checks every order against the current state and bounds.", _schema({
        "order": {"type": "string", "enum": ["say", "retreat", "assault", "bargain", "tactic", "focus", "loot", "price"]},
        "text": {"type": "string", "description": "say: up to 200 characters"},
        "emote": {"type": "string", "description": "say: optional emote, up to 120 characters"},
        "decision": {"type": "string", "enum": ["accept", "counter", "refuse"]},
        "demand": {"type": "integer", "description": "bargain counter: new tribute demand within min_demand..max_demand"},
        "tactic": {"type": "string", "enum": ["advance", "hold", "flank"]},
        "target": TARGET,
        "price": {"type": "integer", "description": "price: half to double the good's base price"},
    }, ["order"])),
    "visit_start": ("visits", "Start a nomad visit (raiders or traders) at the busiest settlement, or near a target.", _schema({"kind": {"type": "string", "enum": ["raid", "trade"]}, "target": TARGET, "size": {"type": "integer", "minimum": 2, "maximum": 6}})),
    "orders_list": ("discord_bridge", "For a Discord user ID: that account's living characters in this land, their faction's work board and open orders, and the order form limits.", _schema({"discord": {"type": "string"}}, ["discord"])),
    "orders_post": ("discord_bridge", "Post a funded work order as the Discord user's officer character in this land. The game re-checks officer standing, the closed strongbox and free order slots.", _schema({"discord": {"type": "string"}, "slot": {"type": "integer", "minimum": 1, "maximum": 4}, "commodity": {"type": "string"}, "quantity": {"type": "integer", "minimum": 1, "maximum": 100}, "denomination": {"type": "string"}, "pay": {"type": "integer", "minimum": 1, "maximum": 50}, "urgent": {"type": "boolean"}}, ["discord", "slot", "commodity", "quantity", "denomination", "pay"])),
    "orders_cancel": ("discord_bridge", "Cancel an open work order as the Discord user's officer character and return its unused coins to the strongbox.", _schema({"discord": {"type": "string"}, "slot": {"type": "integer", "minimum": 1, "maximum": 4}, "order": {"type": "integer", "minimum": 1}}, ["discord", "slot", "order"])),
    "mail_list": ("discord_bridge", "For a Discord user ID: that account's living characters in this land, the fellow faction members each can write to, letters waiting for them at the board, and the travel time.", _schema({"discord": {"type": "string"}}, ["discord"])),
    "mail_send": ("discord_bridge", "Send a letter from the Discord user's character to a living member of the same faction in this land, by name. It waits at the faction's work board after a travel time set by the era.", _schema({"discord": {"type": "string"}, "slot": {"type": "integer", "minimum": 1, "maximum": 4}, "to": {"type": "string"}, "text": {"type": "string", "maxLength": 1000}}, ["discord", "slot", "to", "text"])),
    "plans_list": ("discord_bridge", "For a Discord user ID: that account's living characters in this land and, for a leader or an officer who keeps the plans, the plans and orders on the work board that wait for approval.", _schema({"discord": {"type": "string"}}, ["discord"])),
    "plans_answer": ("discord_bridge", "Approve a plan or order that waits on the work board, or take it down, as the Discord user's leader or officer character. plan is the id plans_list gave.", _schema({"discord": {"type": "string"}, "slot": {"type": "integer", "minimum": 1, "maximum": 4}, "plan": {"type": "string"}, "answer": {"type": "string", "enum": ["approve", "decline"]}}, ["discord", "slot", "plan", "answer"])),
    "discord_view": ("discord_bridge", "The 15x15 view around the Discord user's own living character (in slot, or the one they play now), or around another player's (ckey) when one of the user's verified keys holds a staff rank here. Character_view dump without the HUD, in parts; part 1 returns view and name.", _schema({"discord": {"type": "string"}, "slot": {"type": "integer", "minimum": 1, "maximum": 4}, "ckey": {"type": "string"}, "part": {"type": "integer", "minimum": 1}, "view": {"type": "integer"}}, ["discord"])),
    "discord_watch": ("discord_watch", "The same view as discord_view, read again and again by the play-in-Discord page (tools/discord_activity): without watch it starts one and returns its number; with watch it returns same when nothing changed, or the next frame in parts, holding only the appearances and icons not sent before.", _schema({"discord": {"type": "string"}, "slot": {"type": "integer", "minimum": 1, "maximum": 4}, "ckey": {"type": "string"}, "watch": {"type": "integer"}, "frame": {"type": "integer"}, "part": {"type": "integer", "minimum": 1}}, ["discord"])),
    "discord_plan": ("discord_plan", "The vehicle and building planners for the play-in-Discord page (tools/discord_activity), with no sheet or character: op kinds lists them, page returns one as HTML, check returns a design's figures and findings, room lays out a room for a house, step follows one link of the contraption or harbor planner. The answer is JSON text in parts: ask for part 2 and on with its answer number. Nothing in the world changes.", _schema({"op": {"type": "string", "enum": ["kinds", "page", "check", "room", "step"]}, "kind": {"type": "string"}, "code": {"type": "string"}, "name": {"type": "string"}, "save": {"type": "string"}, "room": {"type": "string"}, "size": {"type": "string"}, "layout": {"type": "string"}, "side": {"type": "string"}, "stone": {"type": "string"}, "wooden": {"type": "string"}, "action": {"type": "string"}, "value": {"type": "string"}, "tool": {"type": "string"}, "selection": {"type": "string"}, "answer": {"type": "string"}, "part": {"type": "integer", "minimum": 1}}, [])),
    "hotel_read": ("hotel", "Reads Hotel Delphine for its page (tools/discord_activity/hotel.mjs, docs/hotel.md). what is lists (rooms, dances, gestures, furniture), room with id (the events after the number in after, or the whole room; here names the players still there), look with id (a guest's limbs) or move with name (the poses of a movement).", _schema({"what": {"type": "string", "enum": ["lists", "room", "look", "move"]}, "id": {"type": "string"}, "after": {"type": "integer"}, "here": {"type": "array", "items": {"type": "string"}}, "name": {"type": "string"}}, ["what"])),
    "hotel_do": ("hotel", "Does something for the guest of player in Hotel Delphine: enter with a name, leave, room (id), walk (x, y), use (thing), say (text), dance (name, or none to stop), gesture (name) or place (thing, x, y, dir) in a room that may be arranged. Returns said when it can't be done.", _schema({"player": {"type": "string"}, "do": {"type": "string", "enum": ["enter", "leave", "room", "walk", "use", "say", "dance", "gesture", "place"]}, "id": {"type": "string"}, "name": {"type": "string"}, "text": {"type": "string"}, "thing": {"type": "string"}, "x": {"type": "integer"}, "y": {"type": "integer"}, "dir": {"type": "integer"}}, ["player", "do"])),
    "discord_play": ("discord_play", "Plays the character of a discord_watch from the play-in-Discord page (tools/discord_activity): only one of the Discord user's own saved characters, and never while its player is in the game. op start and stop; input carries out up to 12 inputs in order (walk, click, double, drag, press, verb, say, emote, answer, close, link) through the procs a player's own click or key reaches; menu lists the things on a tile and each one's commands; commands lists the character's own. What the player would see comes with the watch's frames.", _schema({"discord": {"type": "string"}, "watch": {"type": "integer"}, "op": {"type": "string", "enum": ["start", "stop", "input", "menu", "commands"]}, "inputs": {"type": "array", "items": {"type": "object"}, "maxItems": 12}, "id": {"type": "integer"}, "x": {"type": "integer"}, "y": {"type": "integer"}}, ["discord", "watch", "op"])),
    "panel_view": ("observe", "The view (radius 1 to 7, default 7) around a mob, object or tile given by ref: a mob's own sight, a held thing's holder, anything else its tile. Character_view dump without the HUD, in parts; part 1 returns view and name. For the launcher's phone operator page.", _schema({"target": {"type": "string"}, "radius": {"type": "integer", "minimum": 1, "maximum": 7}, "part": {"type": "integer", "minimum": 1}, "view": {"type": "integer"}}, [])),
    "panel_watch": ("observe", "Incremental live-view delta frames (radius 1 to 7, default 7) around any mob, object or tile, without HUD, in parts. For the launcher's WebPanel live operator map.", _schema({"target": {"type": "string"}, "radius": {"type": "integer", "minimum": 1, "maximum": 7}, "watch": {"type": "integer", "minimum": 1}, "frame": {"type": "integer", "minimum": 1}, "part": {"type": "integer", "minimum": 1}}, [])),
    "ai_slots": ("discord_bridge", "For a Discord user ID: the verified account's unlocked character slots, which one is played now, return waits, and whether this land can send AI job requests.", _schema({"discord": {"type": "string"}}, ["discord"])),
    "ai_request": ("discord_bridge", "Send an AI job request for one of the Discord user's inactive characters through the private transfer dispatch (status, reclaim, study, faction_work, wood, resume, planks, bricks). Returns a job to poll with ai_result. Never wakes a land.", _schema({"discord": {"type": "string"}, "slot": {"type": "integer", "minimum": 1, "maximum": 4}, "job": {"type": "string", "enum": ["status", "reclaim", "study", "faction_work", "wood", "resume", "planks", "bricks"]}, "quantity": {"type": "integer", "minimum": 1, "maximum": 40}}, ["discord", "slot", "job"])),
    "ai_result": ("discord_bridge", "The outcome of an ai_request job: done, and when done a result with state and message.", _schema({"job": {"type": "string"}}, ["job"])),
}

SCOPES = ("*", "observe", "vars_read", "vars_write", "call_proc", "admin_verbs", "message", "moderation", "server", "spawn", "characters", "managed_character", "visits", "ooc", "bug_report", "discord_bridge", "discord_watch", "discord_plan", "discord_play", "hotel")
