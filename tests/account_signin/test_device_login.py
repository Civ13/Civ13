"""Remembered computers (code/modules/accounts/device_login.dm): the page's hash chain, run in Node, and
source contracts for the order of client/New and for who may be remembered. The sign-in itself needs
Dream Seeker."""
import hashlib
import json
import re
import shutil
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GAME = (ROOT / 'code/modules/accounts/device_login.dm').read_text(encoding='utf-8')
PAGE = (ROOT / 'interface/device_login/device_login.html').read_text(encoding='utf-8')
CLIENT = (ROOT / 'code/modules/client/client_procs.dm').read_text(encoding='utf-8-sig')
RELAY = (ROOT / 'code/modules/persistence/region_relay.dm').read_text(encoding='utf-8-sig')

# Runs the page with a stand-in for BYOND's storage and the page's address, and prints what it sent.
HARNESS = r'''
const vm = require('vm'), crypto = require('crypto');
const { script, steps, kept } = JSON.parse(require('fs').readFileSync(0, 'utf8'));
const items = kept ? { 'civ13-remembered': kept } : {}, sent = [];
const element = () => ({ appendChild() {}, addEventListener() {}, textContent: '' });
const window = { domainStorage: { getItem: k => items[k] ?? null, setItem: (k, v) => { items[k] = v; } } };
Object.defineProperty(window, 'location', { set: url => sent.push(url) });
vm.runInNewContext(script, { window, crypto: crypto.webcrypto, setTimeout,
	document: { getElementById: element, createElement: element, querySelectorAll: () => [] } });
for (const [name, data] of steps) {
	if (data.accounts) for (const account of data.accounts)
		account.id = account.id ?? JSON.parse(items['civ13-remembered'])[account.ckey].id;
	window[name](JSON.stringify(data));
}
console.log(JSON.stringify({ sent, kept: items['civ13-remembered'] ?? null }));
'''


def proc(text, name):
    start = text.index('\n' + name) + 1
    end = text.find('\n/', start)
    return text[start:] if end < 0 else text[start:end]


def sha(text):
    return hashlib.sha256(text.encode()).hexdigest()


def fields(url):
    return dict(part.split('=', 1) for part in url.split('?', 1)[1].split('&'))


@unittest.skipUnless(shutil.which('node'), 'needs node')
class Page(unittest.TestCase):
    def run_page(self, steps, kept=None):
        script = re.search(r'<script>(.*?)</script>', PAGE, re.S).group(1)
        done = subprocess.run(['node', '-e', HARNESS], input=json.dumps({'script': script, 'steps': steps, 'kept': kept}),
                              capture_output=True, text=True, timeout=60, check=True)
        return json.loads(done.stdout)

    def test_each_sign_in_shows_the_link_before_the_last(self):
        made = self.run_page([['deviceMake', {'ckey': 'val', 'links': 1000}]])
        answer = fields(made['sent'][-1])
        secret = json.loads(made['kept'])['val']['secret']
        self.assertEqual(answer['device_login'], 'made')
        self.assertRegex(answer['id'], r'^[0-9a-f]{32}$')
        self.assertNotIn(secret, ''.join(made['sent']))
        top = answer['top']
        for left in (999, 998):
            ask = {'go_on': 'val', 'accounts': [{'ckey': 'val', 'name': 'Val', 'id': answer['id'], 'left': left}]}
            shown = fields(self.run_page([['deviceAsk', ask]], made['kept'])['sent'][-1])
            self.assertEqual(shown['device_login'], 'continue')
            self.assertEqual(sha(shown['proof']), top)
            top = shown['proof']

    def test_the_hello_names_accounts_but_never_a_secret(self):
        kept = json.dumps({'val': {'id': 'a' * 32, 'secret': 'b' * 64}})
        hello = fields(self.run_page([], kept)['sent'][0])
        self.assertEqual((hello['device_login'], hello['store'], hello['known']), ('hello', '1', 'val.' + 'a' * 32))

    def test_a_dropped_account_is_gone(self):
        kept = json.dumps({'val': {'id': 'a' * 32, 'secret': 'b' * 64}})
        self.assertEqual(self.run_page([['deviceDrop', {'ckey': 'val'}]], kept)['kept'], '{}')


class Rules(unittest.TestCase):
    def test_the_key_is_settled_before_anything_reads_it(self):
        relay = proc(RELAY, '/client/New(')
        self.assertLess(relay.index('device_login_recognise('), relay.index('region_event.accept_arrival(ckey'))
        self.assertLess(relay.index('device_login_recognise('), relay.index('relay_lookup(src)'))
        new = proc(CLIENT, '/client/New(')
        order = [new.index(part) for part in ('device_login_recognise(', 'mine_world_refuses_guests()', 'directory[ckey] = src',
                                              'device_login_body()', '. = ..()', 'quickBan_rejected("Server")', 'device_login_renew()')]
        self.assertEqual(order, sorted(order))

    def test_the_body_gets_its_key_back_when_the_player_leaves_first(self):
        self.assertIn('device_login_body()', proc(CLIENT, '/client/Del('))

    def test_page_messages_are_heard_before_there_is_a_player_mob(self):
        topic = proc(CLIENT, '/client/Topic(')
        self.assertLess(topic.index('device_login_topic(href_list)'), topic.index('if (!usr || usr != mob)'))

    def test_only_byonds_own_login_can_remember(self):
        genuine = proc(GAME, '/client/proc/device_login_genuine(')
        for check in ('!device_session', '!IsGuestKey(key)', 'public_address()', '!local_connection()'):
            self.assertIn(check, genuine)
        remember = proc(GAME, '/client/proc/device_login_manage(')
        self.assertLess(remember.index('!device_login_genuine()'), remember.index('device_login_make('))
        self.assertIn('!device_login_genuine()', proc(GAME, '/client/proc/device_login_renew('))
        self.assertIn('if(device_session)', (ROOT / 'code/modules/client/discord_verify.dm').read_text(encoding='utf-8'))

    def test_staff_and_players_elsewhere_are_checked_again_after_the_choice(self):
        settle = proc(GAME, '/client/proc/device_login_settle(')
        spent = settle.index('device_login_spend(')
        self.assertLess(spent, settle.rindex('device_login_staff(account)'))
        self.assertLess(spent, settle.rindex('device_login_elsewhere(account)'))
        for name in ('/client/proc/device_login_offer(', '/client/proc/device_login_renew(', '/client/proc/device_login_manage('):
            self.assertIn('device_login_staff(', proc(GAME, name))

    def test_a_link_counts_only_once_it_is_written_as_used(self):
        spend = proc(GAME, '/proc/device_login_spend(')
        self.assertLess(spend.index('device["top"] = proof'), spend.index('return device_login_save('))
        self.assertIn('device["cid"] != cid', spend)


if __name__ == '__main__':
    unittest.main()
