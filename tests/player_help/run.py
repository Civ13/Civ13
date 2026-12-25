"""Compile actual DM help service with minimal offline adapters; no game startup."""
import argparse
import contextlib
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile

from render_contract import validate as validate_render

ROOT = Path(__file__).resolve().parents[2]


def source_proc(path, signature):
    """One complete column-zero proc from production source."""
    text = (ROOT / path).read_text(encoding='utf-8')
    start = text.index('\n' + signature) + 1
    following = re.search(r'^(?=[/#])', text[start + len(signature):], re.M)
    return text[start:start + len(signature) + following.start()] if following else text[start:]


def mood_scale_source():
    """The real shared mood scale the Help category reads, not a copy."""
    defines = (ROOT / 'code/__defines/mobs.dm').read_text(encoding='utf-8')
    tiers = re.findall(r'^#define MOOD_TIER_\w+ \d+', defines, re.M)
    assert len(tiers) == 5, tiers
    return '\n'.join(tiers) + '\n' + ''.join((
        source_proc('code/game/mob/living/carbon/human/human_needs.dm', '/proc/mood_tier(value)'),
        source_proc('code/game/mob/living/carbon/human/human_needs.dm', '/proc/mood_tier_name(value)'),
        source_proc('code/_helpers/text.dm', '/proc/capitalize(')))

PRELUDE = '''
#define TRUE 1
#define FALSE 0
#define SECONDS * 10
#define GAME_STATE_PREGAME 1
#define GAME_STATE_SETTING_UP 2
#define GAME_STATE_PLAYING 3
#define GAME_STATE_FINISHED 4
#define PROCESS_PRIORITY_LOW 1
#define SS_NO_INIT 1
#define SS_BACKGROUND 2
#define LAZYINITLIST(L) if (!L) { L = list() }
/datum/subsystem
    var/name
    var/wait
    var/priority
    var/flags
    proc/fire(resumed)
#define AREA_OUTSIDE 1
#define WEATHER_NONE 1
#define ORGAN_BROKEN 32
#define ORGAN_SPLINTED 256
#define ORGAN_ARTERY_CUT 8192
#define WEATHER_WET 2
#define WEATHER_EXTREME 3
#define WEATHER_SMOG 4
#define CONSCIOUS 0
/world
    hub = ""
    visibility = 0
/world/OpenPort(port)
    return ..("none")
/client/New()
    del(src)
    return null
var/season = "WINTER"
var/time_of_day = "Night"
var/list/probe_clients = list()
/datum/probe_chat
    var/is_ready = TRUE
    var/mob/probe_client/client
/mob/probe_client
    var/mob/mob
    var/datum/probe_chat/chat
    var/probe_window
    var/probe_windows = 0
/datum/probe_activity
    proc/feature_used(target, feature)
    proc/help_outcome(target, outcome)
var/datum/probe_activity/player_activity = new
/mob/probe_help
    parent_type = /mob/probe_client
/area
    var/location = AREA_OUTSIDE
    var/weather = WEATHER_WET
/datum/job
/mob
    var/stat = 0
    var/datum/job/original_job
    var/original_job_title = "Sailor"
    var/sleeping = 0
// The core reads world.time, so "later" is every past question made that much older.
/datum/player_help/civ13/probe_limits
    proc/age(deciseconds)
        for (var/account in accounts)
            var/list/times = accounts[account]
            for (var/i in 1 to times.len)
                times[i] -= deciseconds
        for (var/i in 1 to length(global_times))
            global_times[i] -= deciseconds
/datum/player_help/civ13/probe_backend
    var/online = TRUE
    var/fail_write = FALSE
    var/write_calls = 0
    var/probe_account
    pending = list()
    accounts = list()
    global_times = list()
    available()
        return online
    heartbeat_fresh()
        return online
    account_key(key)
        return probe_account || ..()
    send(slot, account, list/request, list/entry)
        write_calls++
        if (fail_write)
            clear_slot(slot)
            return null
        return ..()
    // One question for a named account, as if that account's client had asked.
    proc/enqueue(account, question, mob/probe_client/C, list/target_pair)
        var/kept = probe_account
        probe_account = account
        . = send_question(C, question, target_pair)
        probe_account = kept
/proc/get_area(mob/M)
    return M.loc
// player_help_surroundings.dm needs a real map; tests/room_descriptions runs it.
/proc/player_help_surroundings(mob/living/human/H)
    return list("can_see" = TRUE, "place" = "closed room", "things" = list(list("name" = "oak table", "count" = 1, "kind" = "structure", "nearest" = 1)))
// Production helpers the service calls (weather_systems.dm, agent_windows.dm,
// player_tutorial.dm, player_activity.dm). Weather here is the fixture area's.
// show_browse keeps the last window a stand-in client was shown, so the probes
// read what a player would see after each action.
// The verb runs on /mob/probe_client, the fixture stand-in for /client.
/proc/weather_at(atom/A)
    var/area/Ar = get_area(A)
    return Ar ? Ar.weather : WEATHER_NONE
/proc/show_browse(target, html, options)
    target << browse(html, options)
    var/mob/probe_client/shown = target
    if (istype(shown))
        shown.probe_window = html
        shown.probe_windows++
/mob/probe_client/proc/tutorial_event(id)
    return
/mob/living/human
    var/mob/probe_client/probe_client
    var/obj/item/l_hand
    var/obj/item/r_hand
    var/obj/item/back
    var/obj/item/wear_mask
    var/obj/item/wear_suit
    var/obj/item/w_uniform
    var/obj/item/shoes
    var/obj/item/belt
    var/obj/item/gloves
    var/obj/item/head
    var/obj/item/l_ear
    var/obj/item/r_ear
    var/obj/item/wear_id
    var/obj/item/l_store
    var/obj/item/r_store
    var/health = 45
    var/mood = 50
    var/maxHealth = 100
    var/nutrition = 200
    var/max_nutrition = 400
    var/water = 175
    var/max_water = 350
    var/bodytemperature = 300
    var/cold_wetness = 0.5
    var/on_fire = TRUE
    var/stunned = FALSE
    var/weakened = FALSE
/mob/living/simple_animal/hostile/alligator
/obj/item/organ/external
    var/mob/living/human/owner
    var/brute_dam = 0
    var/burn_dam = 0
    var/status = 0
    var/tourniquet = FALSE
    var/list/wounds = list()
/datum/wound
    var/internal = FALSE
    var/probe_bleeding = FALSE
    proc/bleeding()
        return probe_bleeding
/mob/living/human
    var/list/probe_organs = list()
    proc/get_organ(part)
        return probe_organs[part]
/obj/item/stack
    var/amount = 5
/obj/item/weapon/storage
var/list/clients = list()
var/probe_inspections = 0
var/datum/probe_map/map = new
/datum/probe_map
    var/title = "Nomads (Gaia)"
    var/ID = "NOMADS_GAIA"
    var/gamemode = "Classic (Stone Age Start)"
    var/age = "5000 B.C."
    var/ordinal_age = 0
    var/civilizations = TRUE
'''
PROBE = '''
/proc/check(condition, label)
    if (!condition)
        world.log << "FAIL: [label]"
        failures++
var/failures = 0
/world/New()
    world.OpenPort("none")
    check(!world.port && !world.visibility, "fixture starts offline")
    world.OpenPort(59474)
    check(!world.port, "fixture refuses reopening")
    world.log << "BEGIN"
    player_help_type = /datum/player_help/civ13
    var/datum/player_help/civ13/H = player_help()
    check(H.root == "SQL/player-help/", "the bridge's spool folder")
    H.root = "spool/"
    var/mob/probe_help/asker = new
    probe_clients += asker
    asker.ask_player_help()
    check(asker.probe_windows == 1 && asker.player_help_action_token && !length(H.accounts), "window opens while the helper is unavailable and spends no allowance")
    check(findtext(asker.probe_window, "What do you need help with?") && findtext(asker.probe_window, "not answering right now"), "empty window explains itself and says the helper is not answering")
    check(findtext(asker.probe_window, "name='token' value='[asker.player_help_action_token]'") && findtext(asker.probe_window, "Do not enter personal information"), "window carries its action token and the data notice")
    H.handle_action(asker, list("action" = "ask", "token" = asker.player_help_action_token, "question" = "How do I play?"))
    check(asker.probe_windows == 2 && !length(H.pending) && !length(H.accounts) && !asker.player_help_pending, "question to an unavailable helper spends no allowance")
    check(findtext(asker.probe_window, "unavailable right now") && findtext(asker.probe_window, "value=\\"How do I play?\\""), "unavailable refusal is shown in the window with the question kept")
    var/datum/player_help/civ13/probe_limits/L = new
    var/account = md5("same authenticated account across reconnect")
    check(L.reserve(account) == 1, "first account admission")
    check(findtext(L.reserve(account), "pending"), "one outstanding across reconnect")
    L.clear_slot(1)
    check(findtext(L.reserve(account), "wait"), "rapid repeats retain account cooldown")
    L.age(50)
    check(findtext(L.reserve(account), "wait"), "cooldown still running after five seconds")
    L.age(100)
    check(L.reserve(account) == 1, "cooldown expiry")
    L.clear_slot(1)
    for(var/i=3,i<=5,i++)
        L.age(150)
        check(L.reserve(account) == 1, "burst admission [i] of 5")
        L.clear_slot(1)
    L.age(150)
    check(findtext(L.reserve(account), "wait"), "burst quota after cooldown")
    L.age(600)
    check(L.reserve(account) == 1, "burst expiry")
    L.clear_slot(1)
    L.accounts = list()
    L.global_times = list()
    L.limits["window_requests"] = 2
    for(var/i=1,i<=2,i++)
        check(L.reserve(account) == 1, "window setup admission")
        L.clear_slot(1)
        L.age(300)
    check(findtext(L.reserve(account), "wait"), "long window quota")
    L.accounts = list()
    L.global_times = list()
    L.limits["global_requests"] = 1
    check(L.reserve(md5("global one")) == 1, "global first")
    L.clear_slot(1)
    check(findtext(L.reserve(md5("global two")), "busy"), "global quota rejects distinct accounts")
    L.global_times = list()
    L.accounts = list()
    L.limits["global_requests"] = 30
    L.limits["max_accounts"] = 1
    check(L.reserve(md5("bounded one")) == 1, "state capacity setup")
    L.clear_slot(1)
    check(findtext(L.reserve(md5("bounded two")), "busy") && L.accounts.len == 1, "bounded account state rejects without evicting cooldown")
    L.age(6000)
    check(L.reserve(md5("bounded two")) == 1, "expired account state reclaimed")
    L.clear_slot(1)
    L.accounts = list()
    L.global_times = list()
    L.limits["max_accounts"] = 2048
    for(var/i=1,i<=8,i++)
        check(L.reserve(md5("queue [i]")) == i, "bounded queue admission")
    check(findtext(L.reserve(md5("queue overflow")), "busy"), "global queue saturation")
    // Disconnected recipients still reserve their accounts until completion/timeout.
    H.pending = list()
    H.pending["1"] = list("id"="disconnected", "account"=account, "deadline"=world.time + 100)
    H.poll()
    check(length(H.pending) == 1, "disconnect does not release pending account")
    if (H.pending["1"])
        H.pending["1"]["deadline"] = 0
    H.poll()
    check(!length(H.pending), "timeout releases disconnected request")
    var/datum/player_help/civ13/probe_backend/B = new
    B.root = "spool/"
    B.online = FALSE
    check(findtext(B.enqueue(account, "Question", null), "unavailable") && !B.accounts.len, "unavailable submission spends no allowance")
    B.online = TRUE
    player_help_instance = B
    B.probe_account = md5("injected authenticated client")
    asker.ask_player_help()
    B.handle_action(asker, list("action" = "ask", "token" = asker.player_help_action_token, "question" = "How do I play?"))
    check(B.pending.len == 1 && asker.player_help_pending == "How do I play?", "window question publishes ready backend request")
    check(findtext(asker.probe_window, "Looking through the guides") && findtext(asker.probe_window, " disabled>Waiting</button>"), "window shows the question waiting with the box locked")
    B.handle_action(asker, list("action" = "ask", "token" = asker.player_help_action_token, "question" = "Again?"))
    check(findtext(asker.probe_window, "still pending") && B.pending.len == 1 && asker.player_help_pending == "How do I play?", "repeated submission retains pending account")
    var/mob/probe_help/reconnected = new
    probe_clients += reconnected
    reconnected.ask_player_help()
    B.handle_action(reconnected, list("action" = "ask", "token" = reconnected.player_help_action_token, "question" = "Second question"))
    check(findtext(reconnected.probe_window, "still pending") && B.pending.len == 1 && !reconnected.player_help_pending, "second client with same account cannot duplicate dispatch")
    var/mob/probe_help/leaving = new
    leaving.player_help_action_token = "left"
    B.handle_action(leaving, list("action" = "ask", "token" = "left", "question" = "Disconnected"))
    check(B.pending.len == 1 && !leaving.probe_windows, "disconnected client cannot submit")
    B.probe_account = null
    probe_clients -= asker
    probe_clients -= reconnected
    B.clear_slot(1)
    B.accounts = list()
    B.global_times = list()
    player_help_instance = H
    var/long_question = ""
    for(var/i=1,i<=501,i++)
        long_question += "x"
    check(findtext(B.enqueue(account, long_question, null), "500") && !B.accounts.len, "oversized submission spends no allowance")
    B.fail_write = TRUE
    check(findtext(B.enqueue(account, "Question", null), "could not send") && !B.pending.len, "write failure releases pending lock")
    check(findtext(B.enqueue(account, "Question", null), "wait"), "write failure retains cooldown against retry flood")
    B.fail_write = FALSE
    check(B.enqueue(md5("backend success"), "Question", null) == TRUE, "actual queue publishes request")
    var/list/sent = B.read_json("spool/1.request.json", 16384)
    check(sent["account"] == md5("backend success") && sent["question"] == "Question", "server request includes bounded account and question")
    var/list/render_contract = sent["render_contract"]
    check(islist(render_contract) && render_contract.len == 2 && render_contract["version"] == 1, "actual request advertises render protocol")
    var/list/render_capabilities = islist(render_contract) ? render_contract["capabilities"] : null
    check(islist(render_capabilities) && render_capabilities.len == 1 && render_capabilities[1] == "markdown-basic-v1", "actual request advertises Markdown capability")
    text2file(json_encode(list("id"=sent["id"], "status"="unavailable")), "spool/1.response.json")
    B.poll()
    check(!B.pending.len && !fexists("spool/1.ready"), "failed response releases queue and removes dispatch marker")
    var/list/context = H.game_context()
    check(context["map"] == "Nomads (Gaia)" && context["gamemode"] == map.gamemode, "actual map and mode snapshot")
    var/area/local_area = new
    var/mob/living/human/player = new(local_area)
    player.back = new /obj/item/weapon/storage(player)
    player.back.name = "backpack"
    var/obj/item/stack/material = new(player.back)
    material.name = "iron"
    var/obj/item/hidden = new(player)
    hidden.name = "not an equipment slot"
    var/list/inventory = H.inventory_context(player)
    var/list/rows = inventory["items"]
    check(rows.len == 2 && rows[2]["quantity"] == 5 && rows[2]["place"] == "backpack", "carried storage and stack quantities only")
    for(var/i=1,i<=30,i++)
        new /obj/item(player.back)
    inventory = H.inventory_context(player)
    check(inventory["items"].len == 24 && inventory["truncated"], "bounded inventory flagged incomplete")
    var/mob/living/human/budget_player = new(local_area)
    budget_player.back = new /obj/item/weapon/storage(budget_player)
    for(var/i=1,i<=70,i++)
        new /obj(budget_player.back)
    probe_inspections = 0
    var/list/budget_inventory = H.inventory_context(budget_player)
    check(probe_inspections == 64 && budget_inventory["truncated"], "combined entry and child inspection budget reaches exactly 64")
    var/list/snapshot = H.game_context(player)
    var/list/condition = snapshot["player"]
    check(condition["health_percent"] == 45 && condition["wetness_percent"] == 50, "asking player condition")
    check(condition["mood_category"] == "Neutral" && !("mood" in condition), "visible mood category without raw mood")
    check(condition["surroundings"]["can_see"] && condition["surroundings"]["things"][1]["name"] == "oak table", "visible surroundings ride along with the condition")
    check(!("role" in condition), "no role without an assigned job")
    player.original_job = new /datum/job
    player.original_job_title = "Colony Medic"
    check(H.game_context(player)["player"]["role"] == "Colony Medic" && !("role" in condition), "assigned job title snapshot is detached")
    player.mood = 10
    check(H.game_context(player)["player"]["mood_category"] == "Horrible" && condition["mood_category"] == "Neutral", "mood snapshot is detached")
    check(H.mood_category(19.9) == "Horrible" && H.mood_category(20) == "Bad" && H.mood_category(39.99) == "Bad" && H.mood_category(40) == "Neutral" && H.mood_category(60) == "Good" && H.mood_category(80) == "Excellent", "a boundary mood belongs to the higher category")
    check(snapshot["season"] == "WINTER" && snapshot["time_of_day"] == "Night", "public environment")
    check("On fire" in condition["active_effects"], "active public effect")
    player.health = 80
    check(H.game_context(player)["player"]["health_percent"] == 80 && condition["health_percent"] == 45, "fresh detached snapshot")
    check(!context["player"], "no player condition without asking human")
    map = null
    check(H.game_context()["map"] == "Unknown", "unavailable map snapshot")
    map = new
    check(!H.available(), "unconfigured")
    text2file(json_encode(list("enabled"=TRUE,"sequence"="old")), "spool/health.json")
    check(!H.available(), "first heartbeat is not proof of running worker")
    fdel("spool/health.json")
    text2file(json_encode(list("enabled"=TRUE,"sequence"="new")), "spool/health.json")
    check(H.available(), "changed heartbeat ready")
    sleep(101)
    check(!H.available(), "stale heartbeat")
    fdel("spool/health.json")
    text2file(json_encode(list("enabled"=FALSE,"sequence"="disabled")), "spool/health.json")
    check(!H.available(), "disabled")
    text2file("not json", "spool/bad.json")
    check(isnull(H.read_json("spool/bad.json", 100)), "malformed")
    check(isnull(H.read_json("spool/bad.json", 2)), "oversized")
    var/rendered = H.answer_markup("<script>alert('x')</script>")
    check(!findtext(rendered, "<script>"), "escaped HTML")
    check(findtext(rendered, "&lt;script&gt;"), "text retained")
    check(H.response_format(list("answer"="legacy")) == "markdown-basic-v1", "old worker response compatibility")
    check(H.response_format(list("render_protocol"=1,"answer_format"="plain-v1")) == "plain-v1", "plain response negotiation")
    check(H.response_format(list("render_protocol"=1,"answer_format"="markdown-basic-v1")) == "markdown-basic-v1", "Markdown response negotiation")
    check(isnull(H.response_format(list("render_protocol"=1))), "partial protocol rejected")
    check(isnull(H.response_format(list("answer_format"="plain-v1"))), "partial format rejected")
    check(isnull(H.response_format(list("render_protocol"=null,"answer_format"=null))), "null metadata rejected")
    check(isnull(H.response_format(list("render_protocol"=2,"answer_format"="plain-v1"))), "unknown protocol rejected")
    check(isnull(H.response_format(list("render_protocol"=1,"answer_format"="html"))), "unknown format rejected")
    var/plain_rendered = H.answer_markup("**literal** <script>x</script>", "plain-v1")
    check(findtext(plain_rendered, "**literal** &lt;script&gt;x&lt;/script&gt;"), "plain is escaped verbatim")
    check(!findtext(plain_rendered, "<b>literal</b>"), "plain is not reparsed")
    check(findtext(H.answer_markup(null, "plain-v1"), "could not be shown"), "plain rejects null")
    var/list/render_cases = json_decode(file2text("render-cases.json"))
    var/list/render_results = list()
    for (var/list/render_case in render_cases)
        var/html = H.answer_markup(render_case["markdown"])
        for (var/expected in render_case["contains"])
            check(findtextEx(html, expected), "Markdown required text: [render_case["name"]]")
        for (var/forbidden in render_case["absent"])
            check(!findtextEx(html, forbidden), "Markdown forbidden text: [render_case["name"]]")
        render_results += list(list("name" = render_case["name"], "html" = html))
    text2file(json_encode(render_results), "render-results.json")
    var/oversized_answer = ""
    for (var/i = 1, i <= 4001, i++)
        oversized_answer += "x"
    check(findtext(H.answer_markup(oversized_answer), "could not be shown"), "renderer enforces answer bound")
    check(findtext(H.answer_markup(oversized_answer, "plain-v1"), "could not be shown"), "plain enforces answer bound")
    text2file(json_encode(list("id"="old", "status"="ok", "answer"="old answer")), "spool/1.response.json")
    check(isnull(H.matching_response(1, "new")), "wrong response identity rejected")
    check(islist(H.matching_response(1, "old")), "matching response accepted")
    fdel("spool/1.response.json")
    for(var/i=1,i<=8,i++)
        H.pending["[i]"] = list("id"="1-2-3", "client"=null, "deadline"=0)
        text2file("request", "spool/[i].request.json")
        text2file("1-2-3", "spool/[i].ready")
        text2file("answer", "spool/[i].response.json")
    H.poll()
    check(!length(H.pending), "disconnected clients release all slots")
    for(var/i=1,i<=8,i++)
        check(!fexists("spool/[i].ready") && !fexists("spool/[i].request.json") && !fexists("spool/[i].response.json"), "spool cleanup")
    world.log << "RESULT: [failures]"
    del(world)
'''


def compiler_succeeded(result, expected_version):
    """Require the selected compiler's exact banner and the existing clean result."""
    banners = re.findall(r'^DM compiler version[^\r\n]*', result.stdout, re.MULTILINE)
    return (result.returncode == 0 and banners == ['DM compiler version ' + expected_version]
            and '0 errors, 0 warnings' in result.stdout
            and 'invalid file' not in (result.stdout + result.stderr).lower())


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--byond-bin', type=Path, required=True)
    parser.add_argument('--expected-byond-version', choices=('516.1681', '516.1694'), default='516.1694')
    parser.add_argument('--output', type=Path, help='Retain isolated sources, logs and hashes in a new directory')
    parser.add_argument('--prepare-only', action='store_true', help='Write the exact isolated fixture without launching any process; requires --output')
    parser.add_argument('--negative-control', choices=['escaping', 'heartbeat', 'identity', 'player-context', 'inventory-budget', 'rate-limit', 'window-first', 'disconnect', 'conversation-generation', 'conversation-action'])
    args = parser.parse_args()
    if args.prepare_only and not args.output:
        parser.error('--prepare-only requires --output')
    if args.output:
        args.output.mkdir(parents=True, exist_ok=False)
    storage = contextlib.nullcontext(str(args.output)) if args.output else tempfile.TemporaryDirectory(prefix='civ13-player-help-')
    with storage as directory:
        temp = Path(directory)
        (temp / 'spool').mkdir()
        production = (ROOT / 'code/game/mob/player_help.dm').read_text(encoding='utf-8')
        # The shared core's queue, answer renderer and text helpers.
        core = '\n'.join((ROOT / 'core/core' / name).read_text(encoding='utf-8')
                         for name in ('datums/markdown.dm', 'datums/text.dm', 'modules/help/player_help.dm'))
        core += source_proc('core/core/modules/discord/discord_link.dm', '/proc/is_guest_account(')
        (temp / 'render-cases.json').write_bytes((ROOT / 'tests/player_help/render-cases.json').read_bytes())
        if production.count('/client/verb/ask_player_help()') != 1 or '/mob/verb/ask_player_help()' in production:
            raise SystemExit('Help must have one client-owned verb, matching Adminhelp ownership')
        # Inject only the unavailable native client/input boundary. The actual
        # verb body runs; reserve/poll below are unmodified production paths.
        production = production.replace('client/', 'mob/probe_client/').replace('/client\n', '/mob/probe_client\n')
        production = production.replace(' in clients)', ' in probe_clients)')
        production = production.replace('H.client', 'H.probe_client')
        if args.negative_control == 'conversation-generation':
            production = production.replace('C.player_help_generation == entry["generation"] && ', '')
        elif args.negative_control == 'conversation-action':
            production = production.replace('token == C.player_help_action_token', 'TRUE')
        elif args.negative_control == 'rate-limit':
            core = core.replace('if (retry)', 'if (FALSE && retry)')
        elif args.negative_control == 'window-first':
            target = '\texpire_conversations()\n\tbind_body(C, C.mob)\n\tshow_window(C)'
            if production.count(target) != 1:
                raise SystemExit('Window control target changed')
            production = production.replace(target, '\tif (!available())\n\t\treturn\n' + target)
        elif args.negative_control == 'disconnect':
            condition = '\t\tif (!still_there(asker, entry))\n\t\t\tasker = null\n'
            if core.count(condition) != 1:
                raise SystemExit('Disconnect control target changed')
            core = core.replace(condition, '\t\tif (!still_there(asker, entry))\n\t\t\tclear_slot(i)\n\t\t\tcontinue\n')
        production = production.replace('inspected++', 'inspected++; probe_inspections++')
        if args.negative_control == 'inventory-budget':
            production = production.replace('queue.len >= 64 || inspected + children_inspected >= 64', 'queue.len >= 64 || children_inspected + children_inspected >= 64')
        elif args.negative_control == 'player-context':
            production = production.replace('round(100 * H.health / max(1, H.maxHealth))', '100')
        elif args.negative_control == 'escaping':
            target = '/datum/markdown/proc/escape(value)\n\treturn html_encode(value)'
            if core.count(target) != 1:
                raise SystemExit('Escaping control target changed')
            core = core.replace(target, '/datum/markdown/proc/escape(value)\n\treturn value')
        elif args.negative_control == 'heartbeat':
            core = core.replace('return root && heartbeat_confirmed && world.time - heartbeat_time < 100 ? TRUE : FALSE', 'return TRUE')
        elif args.negative_control == 'identity':
            core = core.replace('islist(response) && response["id"] == id ?', 'islist(response) ?')
        (temp / 'production.dm').write_text(core + '\n' + production, encoding='utf-8')
        conversation_probe = (ROOT / 'tests/player_help/conversation_probe.dm').read_text(encoding='utf-8')
        injury_probe = (ROOT / 'tests/player_help/injury_probe.dm').read_text(encoding='utf-8')
        probe = PROBE.replace('    world.log << "RESULT: [failures]"', conversation_probe + '\n' + injury_probe + '\n    world.log << "RESULT: [failures]"')
        (temp / 'probe.dme').write_text(PRELUDE + mood_scale_source() + '\n#include "production.dm"\n' + probe, encoding='utf-8')
        if args.prepare_only:
            (temp / 'prepared.json').write_text(json.dumps({
                'control': args.negative_control,
                'production_sha256': hashlib.sha256((ROOT / 'code/game/mob/player_help.dm').read_bytes()).hexdigest(),
                'core_sha256': hashlib.sha256(core.encode()).hexdigest(),
                'files': {name: hashlib.sha256((temp / name).read_bytes()).hexdigest()
                          for name in ('production.dm', 'probe.dme', 'render-cases.json')},
                'no_processes_launched': True,
            }, indent=2))
            print('Help fixture prepared without compilation or runtime')
            return
        compiler = args.byond_bin / ('dm.exe' if (args.byond_bin / 'dm.exe').exists() else 'DreamMaker')
        daemon = args.byond_bin / ('dd.exe' if (args.byond_bin / 'dd.exe').exists() else 'DreamDaemon')
        built = subprocess.run([str(compiler), 'probe.dme'], cwd=temp, capture_output=True, text=True, timeout=90)
        (temp / 'compile.log').write_text(built.stdout + built.stderr)
        print(built.stdout)
        if not compiler_succeeded(built, args.expected_byond_version):
            raise SystemExit('Fixture compilation failed')
        ran = subprocess.run([str(daemon), 'probe.dmb', '-invisible', '-trusted', '-close', '-log', 'probe.log'], cwd=temp, capture_output=True, text=True, timeout=40)
        output = ran.stdout + ran.stderr + (temp / 'probe.log').read_text(errors='replace')
        (temp / 'runtime.log').write_text(output)
        (temp / 'receipt.json').write_text(json.dumps({
            'control': args.negative_control, 'compiler_exit': built.returncode,
            'daemon_exit': ran.returncode, 'production_sha256': hashlib.sha256((ROOT / 'code/game/mob/player_help.dm').read_bytes()).hexdigest(),
            'generated_sha256': hashlib.sha256(production.encode()).hexdigest(),
            'scope': 'Actual verb and window actions with an injected client boundary; actual queue/admission/poll with isolated storage, no live client or LLM'
        }, indent=2))
        if ran.returncode:
            raise SystemExit('Native daemon exited unexpectedly')
        if args.negative_control:
            expected = {'escaping': 'escaped HTML', 'heartbeat': 'first heartbeat is not proof of running worker',
                        'identity': 'wrong response identity rejected',
                        'player-context': 'asking player condition',
                        'inventory-budget': 'combined entry and child inspection budget reaches exactly 64',
                        'rate-limit': 'rapid repeats retain account cooldown',
                        'window-first': 'window opens while the helper is unavailable and spends no allowance',
                        'disconnect': 'disconnect does not release pending account',
                        'conversation-generation': 'reset invalidates stale completion and releases slot',
                        'conversation-action': 'copied action token cannot select another client'}[args.negative_control]
            if ('FAIL: ' + expected) not in output or any(error in output.lower() for error in ('runtime error:', 'bad ref', 'unhandled exception')):
                print(output)
                raise SystemExit('Negative control not detected')
            print('Expected negative control detected:', args.negative_control)
        elif 'RESULT: 0' not in output or 'FAIL:' in output or any(error in output.lower() for error in ('runtime error:', 'bad ref', 'unhandled exception')):
            print(output)
            raise SystemExit('Native help probe failed')
        else:
            cases = json.loads((temp / 'render-cases.json').read_text())
            results = json.loads((temp / 'render-results.json').read_text())
            if [row['name'] for row in results] != [case['name'] for case in cases]:
                raise SystemExit('Native render cases missing or reordered')
            for case, result in zip(cases, results):
                validate_render(case, result['html'])
            print('Native help probe PASS')


if __name__ == '__main__':
    main()
