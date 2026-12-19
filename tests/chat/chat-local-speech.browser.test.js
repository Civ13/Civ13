// Exact chat page and receiveMessage, with a counted local/remote speech provider.
// No installed voice, network service or BYOND server is used.
'use strict';
const assert = require('assert/strict');
const fs = require('fs');
const path = require('path');
const { pathToFileURL } = require('url');
const root = path.resolve(__dirname, '../..');
const chrome = process.env.CHROME_BIN || process.env.CHROMIUM_PATH;
const scratch = process.env.CHAT_TEST_TMP;
if (!chrome || !scratch) throw new Error('Set CHROMIUM_PATH and CHAT_TEST_TMP');
fs.mkdirSync(scratch, { recursive: true });
process.env.TMPDIR = scratch;
const modulePath = process.env.PLAYWRIGHT_CORE_PATH || path.join(root, 'tgui/node_modules/playwright-core');
const lock = JSON.parse(fs.readFileSync(path.join(root, 'tgui/package-lock.json'), 'utf8'));
assert.equal(require(path.join(modulePath, 'package.json')).version, lock.packages['node_modules/playwright-core'].version);
const { chromium } = require(modulePath);
const dir = fs.mkdtempSync(path.join(scratch, 'chat-local-speech-'));
const file = path.join(dir, 'fixture.html');
const html = fs.readFileSync(path.join(root, 'interface/chat/chat.html'), 'utf8');
const bridge = "window.location.href = 'byond://?chat_ready=1';";
assert.equal(html.split(bridge).length, 2);
fs.writeFileSync(file, html.replace(bridge, 'window.__chatTestReady = true;'));
fs.copyFileSync(path.join(root, 'code/js/purify.min.js'), path.join(dir, 'purify.min.js'));
for (const filename of fs.readdirSync(path.join(root, 'interface/fonts'))) {
  if (filename.endsWith('.ttf')) fs.copyFileSync(path.join(root, 'interface/fonts', filename), path.join(dir, filename));
}
const tts = body => "<span class='chattype-ic'><span class='name'>Not spoken</span> says, <span class='chat-local-voice'><span class='chat-tr'>" + body + '</span></span></span>';
const send = (page, html) => page.evaluate(raw => window.receiveMessage(encodeURIComponent(raw)), html);
const speakLog = page => page.evaluate(() => window.calls);
const finish = page => page.evaluate(() => window.active.onend());
const status = page => page.locator('#chat-tts-status').textContent();
const openSettings = page => page.locator('#chat-tab-settings').click();

(async () => {
  const browser = await chromium.launch({ executablePath: chrome, args: ['--no-sandbox'] });
  try {
    const context = await browser.newContext();
    const external = [];
    await context.route('**/*', async route => {
      if (/^(file|data):/.test(route.request().url())) return route.continue();
      external.push(route.request().url());
      return route.abort();
    });
    const page = await context.newPage();
    const errors = [];
    page.on('pageerror', err => errors.push(err.message));
    await page.addInitScript(() => {
      window.calls = [];
      window.cancels = 0;
      window.pcmStarts = [];
      window.pcmStops = 0;
      window.workerRequests = [];
      window.workerTracks = [];
      window.workerMode = 'ok';
      window.gains = [];
      window.gainDisconnects = 0;
      window.gainFades = [];
      window.finishAudio = () => {
        for (const node of window.workerTracks.splice(0)) if (node.onended) node.onended();
      };
      window.AudioContext = class {
        constructor() { this.state = 'running'; this.currentTime = 0; this.destination = {}; }
        createBuffer(channels, frames, rate) {
          return { duration: frames / rate, getChannelData: () => new Float32Array(frames) };
        }
        createBufferSource() {
          const node = {
            connect() {}, disconnect() {},
            start(at) { window.pcmStarts.push(at); window.workerTracks.push(node); },
            stop() { window.pcmStops++; },
          };
          return node;
        }
        createGain() {
          const node = { gain: { value: 1, setTargetAtTime(v) { window.gainFades.push(v); } }, connect() {}, disconnect() { window.gainDisconnects++; } };
          window.gains.push(node);
          return node;
        }
        resume() { return Promise.resolve(); }
      };
      const realFetch = window.fetch;
      window.fetch = (url, options) => {
        if (url !== 'http://127.0.0.1:62138/speech') return realFetch(url, options);
        window.workerRequests.push({ url, options, text: JSON.parse(options.body).text });
        if (window.workerMode === 'busy') return Promise.resolve(new Response('', { status: 503 }));
        return Promise.resolve(new Response(new ReadableStream({
          start(controller) { window.workerStream = controller; },
          cancel() {},
        }), { headers: { 'Content-Type': 'application/x-ndjson' } }));
      };
      window.sendWorkerData = line => window.workerStream.enqueue(new TextEncoder().encode(line));

      window.voices = [
        { name: 'Hosted Default', localService: false, lang: 'en-US', default: true },
        { name: 'Missing flag', lang: 'en-US' },
        { name: 'Local voice', localService: true, lang: 'en-US' },
      ];
      const synth = new EventTarget();
      synth.getVoices = () => window.voices;
      synth.speak = utterance => {
        window.active = utterance;
        window.calls.push([utterance.text, utterance.voice.name]);
      };
      synth.cancel = () => { window.cancels++; };
      Object.defineProperty(window, 'speechSynthesis', { value: synth, configurable: true });
      Object.defineProperty(window, 'SpeechSynthesisUtterance', {
        value: function (text) { this.text = text; },
        configurable: true,
      });
    });
    if (process.env.CHAT_TEST_HUB_STORAGE === '1') {
      await page.addInitScript(() => {
        // Ask for the Storage object on each use. One taken here, before the page's
        // own scripts run, is sometimes empty after a reload in Chrome.
        let owner = window;
        let native;
        while (owner && !(native = Object.getOwnPropertyDescriptor(owner, 'localStorage'))) owner = Object.getPrototypeOf(owner);
        const backing = () => native.get.call(window);
        window.hubStorage = {
          getItem: key => backing().getItem('hub:' + key),
          setItem: (key, value) => backing().setItem('hub:' + key, value),
          removeItem: key => backing().removeItem('hub:' + key),
        };
        Object.defineProperty(window, 'localStorage', { get() { throw new Error('Disabled in this client'); } });
      });
    }
    await page.goto(pathToFileURL(file).href);
    await page.evaluate(() => window.setChatIdentity('fixturelistener'));
    await send(page, tts('Off by default'));
    assert.deepEqual(await speakLog(page), []);

    await openSettings(page);
    await page.locator('#chat-tts-preview').click();
    assert.deepEqual(await speakLog(page), [['This is your local chat speech preview.', 'Local voice']]);
    assert.ok(!(await page.locator('#chat-tts-on').isChecked()), 'preview does not enable reading');
    await finish(page);
    assert.match(await status(page), /Local preview completed/);
    await page.evaluate(() => { window.calls.length = 0; });
    await page.locator('#chat-tts-on').check();
    await send(page, tts('Hello &amp; <b>friends</b>'));
    assert.deepEqual(await speakLog(page), [['Hello & friends', 'Local voice']]);
    await finish(page);

    await send(page, "<span class='chattype-ic'><span class='chat-notr'>Unheard</span>" + tts('Must not read') + '</span>');
    await send(page, "<span class='chattype-ic'><span class='chat-tr'>Translation only</span></span>");
    await send(page, tts('Not IC').replace('chattype-ic', 'chattype-radio'));
    await send(page, tts('Not OOC').replace('chattype-ic', 'chattype-ooc'));
    await send(page, "<span class='chattype-ic'>&lt;span class='chat-local-voice'&gt;Plain text&lt;/span&gt;</span>");
    assert.equal((await speakLog(page)).length, 1);

    await page.evaluate(() => {
      window.voices = window.voices.filter(v => v.localService !== true);
      speechSynthesis.dispatchEvent(new Event('voiceschanged'));
    });
    await send(page, tts('No hosted fallback'));
    assert.match(await status(page), /No on-device/);
    assert.ok(await page.locator('#chat-tts-preview').isDisabled());
    assert.equal((await speakLog(page)).length, 1);
    await page.evaluate(() => window.voices.push({ name: 'Local voice', localService: true, lang: 'en-US' }));

    await send(page, tts('A'.repeat(400)));
    assert.equal((await speakLog(page)).at(-1)[0].length, 300);
    for (let i = 0; i < 10; i++) await send(page, tts('Queue line ' + i));
    assert.equal((await speakLog(page)).length, 2);
    for (let i = 0; i < 4; i++) await finish(page);
    assert.deepEqual((await speakLog(page)).slice(2).map(line => line[0]), ['Queue line 0', 'Queue line 1', 'Queue line 2']);

    await send(page, tts('Cancel active'));
    await send(page, tts('Discard queued'));
    await page.locator('#chat-tts-on').uncheck();
    assert.equal(await page.evaluate(() => window.cancels), 1);
    await finish(page); // obsolete end callback after cancellation
    assert.equal((await speakLog(page)).at(-1)[0], 'Cancel active');

    await page.locator('#chat-tts-on').check();
    await send(page, tts('Not replayed'));
    await finish(page);
    await page.reload();
    await page.evaluate(() => window.setChatIdentity('fixturelistener'));
    await openSettings(page);
    assert.ok(await page.locator('#chat-tts-on').isChecked(), 'choice follows this browser, not the server');
    assert.match(await page.locator('#messages').textContent(), /Not replayed/);
    assert.deepEqual(await speakLog(page), []);
    await page.evaluate(() => window.selectChatTab(2)); // Radio
    await send(page, tts('Filtered IC'));
    assert.deepEqual(await speakLog(page), []);
    await page.evaluate(() => window.selectChatTab(0));
    await send(page, tts('Live after reload'));
    assert.deepEqual(await speakLog(page), [['Live after reload', 'Local voice']]);

    // Editing the active tab applies its filter without selecting another tab.
    await send(page, tts('Queued before editing'));
    const ic = page.locator('#chat-settings-list .tab-config').first()
      .getByRole('checkbox', { name: 'IC speech and emotes', exact: true });
    const previousCancels = await page.evaluate(() => window.cancels);
    await ic.uncheck();
    assert.equal(await page.evaluate(() => window.cancels), previousCancels + 1,
      'editing the active tab stops its current IC speech');
    await finish(page); // A stale native end event cannot revive the queue.
    await ic.check();
    await send(page, tts('Only new speech after editing'));
    assert.deepEqual((await speakLog(page)).map(line => line[0]),
      ['Live after reload', 'Only new speech after editing']);
    await finish(page);

    // Anchor shanties: fixed verse, separate opt-in, live cues only.
    const session = 'a'.repeat(32);
    const other = 'b'.repeat(32);
    const cue = (id, beat, duration = 20, volume = beat === 0 ? 0 : 100) => page.evaluate(
      ([key, step, time, gain]) => window.receiveShanty(key, String(step), String(time), String(gain)),
      [id, beat, duration, volume]);
    const shantyOption = page.locator('#chat-shanty-on');
    await page.evaluate(() => { window.calls.length = 0; });
    assert.ok(!(await shantyOption.isChecked()));
    assert.match(await page.locator('#chat-shanty-status').textContent(), /Off\. Shanty captions still appear/);
    await cue(session, 1);
    assert.match(await page.locator('#messages').textContent(), /The shantyman calls: "Hands to the capstan!"/);
    assert.deepEqual(await speakLog(page), [], 'ordinary speech does not opt in to shanties');
    await page.locator('#chat-tts-on').uncheck();
    await shantyOption.check();
    assert.match(await page.locator('#chat-shanty-status').textContent(), /sung with the local voice/);
    await cue(session, 2, 20, 25);
    assert.deepEqual(await speakLog(page), [['Heave, hearties, heave!', 'Local voice']]);
    assert.deepEqual(await page.evaluate(() => [window.active.pitch, window.active.rate, window.active.volume]), [1.05, 1.1, 0.25]);
    await cue(session, 2);
    await cue(other, 0, 0);
    const beforeStop = await page.evaluate(() => window.cancels);
    await cue(session, 0, 0, 25);
    assert.equal(await page.evaluate(() => window.cancels), beforeStop, 'invalid stop keeps active sound');
    await cue(session, 0, 0);
    assert.equal(await page.evaluate(() => window.cancels), beforeStop + 1, 'only a matching stop cancels');
    await finish(page);
    await cue(session, 3, 1); // Re-entering hearing range in the same work session.
    assert.deepEqual(await page.evaluate(() => [window.active.pitch, window.active.volume]), [1, 1]);
    await page.waitForFunction(count => window.cancels === count, beforeStop + 2);
    await cue(session, 'arbitrary text');
    await cue('bad-session', 4);
    await cue(session, 4, 21);
    await cue(session, 4, 20, 101);
    await cue(session, 4, 20, 0);
    await page.evaluate(() => window.selectChatTab(2));
    await cue(session, 4);
    await page.evaluate(() => window.selectChatTab(0));
    await page.evaluate(() => { window.voices = window.voices.filter(v => v.localService !== true); });
    await cue(session, 5);
    assert.equal((await speakLog(page)).length, 2, 'no off-tab, invalid or network-voice shanties');
    await page.evaluate(() => window.voices.push({ name: 'Local voice', localService: true, lang: 'en-US' }));
    await cue(session, 6);
    await shantyOption.uncheck();
    assert.equal(await page.evaluate(() => window.cancels), beforeStop + 3, 'mute stops a live shanty');
    await shantyOption.check();
    await page.locator('#chat-tts-on').check();
    await send(page, tts('Ordinary speech has priority'));
    await cue(other, 1);
    await cue(other, 0, 0);
    await finish(page);
    assert.deepEqual((await speakLog(page)).slice(-2).map(line => line[0]),
      ['Up she comes - heave!', 'Ordinary speech has priority'], 'no late cue or stop can interrupt regular speech');
    await page.locator('#chat-tts-on').uncheck();
    await page.reload();
    await page.evaluate(() => window.setChatIdentity('fixturelistener'));
    await openSettings(page);
    assert.ok(await shantyOption.isChecked(), 'shanty opt-in is saved separately');
    assert.ok(!(await page.locator('#chat-tts-on').isChecked()), 'ordinary mute is saved separately');
    assert.deepEqual(await speakLog(page), [], 'shanty captions in history are not replayed');
    await page.locator('#chat-tts-on').check();

    const code = 'A'.repeat(43);
    await page.locator('#chat-tts-worker-code').fill(code);
    await page.locator('#chat-tts-worker-pair').click();
    assert.equal(await page.locator('#chat-tts-worker-code').inputValue(), '');
    await send(page, tts('A local worker sentence. Then another.'));
    const request = await page.evaluate(() => window.workerRequests.map(r => ({
      text: r.text, auth: r.options.headers['X-Civ13-Voice-Token'],
      credentials: r.options.credentials, redirects: r.options.redirect,
    })));
    assert.deepEqual(request, [{ text: 'A local worker sentence. Then another.', auth: code,
      credentials: 'omit', redirects: 'error' }]);
    await page.evaluate(() => window.sendWorkerData('{"engine":"Kok'));
    assert.equal(await page.evaluate(() => window.pcmStarts.length), 0);
    await page.evaluate(() => window.sendWorkerData('oro","rate":24000,"pcm":"AQD//w=="}\n'));
    await page.waitForFunction(() => window.pcmStarts.length === 1);
    assert.equal(await page.evaluate(() => window.workerTracks.length), 1, 'first sentence starts before stream completion');
    await page.evaluate(() => {
      window.sendWorkerData('{"engine":"Kokoro","rate":24000,"pcm":"AQD//w=="}\n{"done":true}\n');
      window.workerStream.close();
    });
    await page.waitForFunction(() => window.pcmStarts.length === 2);
    const starts = await page.evaluate(() => window.pcmStarts);
    assert.ok(starts[1] > starts[0] && starts[1] < starts[0] + 0.001);
    await page.evaluate(() => window.finishAudio());

    await send(page, tts('Fallback only before audio'));
    await page.evaluate(() => {
      window.sendWorkerData('{"done":false}\n');
      window.workerStream.close();
    });
    await page.waitForFunction(() => window.calls.at(-1)[0] === 'Fallback only before audio');
    await finish(page);

    await send(page, tts('No repeated partial audio'));
    await page.evaluate(() => {
      window.sendWorkerData('{"engine":"KittenTTS","rate":24000,"pcm":"AQD//w=="}\n{"done":false}\n');
      window.workerStream.close();
    });
    await page.waitForFunction(() => window.pcmStops === 1);
    assert.equal((await speakLog(page)).at(-1)[0], 'Fallback only before audio');

    await send(page, tts('Stop and forget'));
    await page.evaluate(() => window.sendWorkerData('{"engine":"Kokoro","rate":24000,"pcm":"AQD//w=="}\n'));
    await page.waitForFunction(() => window.pcmStarts.length === 4);
    await page.locator('#chat-tts-worker-disconnect').click();
    assert.equal(await page.evaluate(() => window.pcmStops), 2);
    assert.ok(await page.evaluate(() => window.workerRequests.at(-1).options.signal.aborted));
    await send(page, tts('System voice after forgetting'));
    assert.equal((await speakLog(page)).at(-1)[0], 'System voice after forgetting');
    await finish(page);

    // A valid 20-second utterance must outlive the 15-second network timeout.
    await page.clock.install();
    await page.locator('#chat-tts-worker-code').fill(code);
    await page.locator('#chat-tts-worker-pair').click();
    await send(page, tts('Long, fully received audio'));
    await page.evaluate(() => {
      const pcm = btoa('\x01\x00'.repeat(480000));
      window.sendWorkerData(JSON.stringify({engine: 'Kokoro', rate: 24000, pcm}) + '\n{"done":true}\n');
      window.workerStream.close();
    });
    await page.waitForFunction(() => window.pcmStarts.length === 5);
    await page.clock.fastForward(16000);
    assert.equal(await page.evaluate(() => window.pcmStops), 2, 'completed long speech is not cut off by the network timer');
    await page.evaluate(() => window.finishAudio());
    await send(page, tts('New speech after the long line'));
    assert.equal(await page.evaluate(() => window.workerRequests.at(-1).text), 'New speech after the long line');
    await page.evaluate(() => {
      window.sendWorkerData('{"engine":"Kokoro","rate":24000,"pcm":"AQD//w=="}\n{"done":true}\n');
      window.workerStream.close();
    });
    await page.waitForFunction(() => window.pcmStarts.length === 6);
    await page.evaluate(() => window.finishAudio());

    // A paired worker sings shanty lines through a gain node at the cue's volume.
    const sung = 'c'.repeat(32);
    const sing = (beat, volume = 100, duration = 20) => page.evaluate(
      ([step, time, gain]) => window.receiveShanty('c'.repeat(32), String(step), String(time), String(gain)),
      [beat, duration, volume]);
    const callsBeforeWorker = (await speakLog(page)).length;
    await sing(1, 50);
    assert.equal(await page.evaluate(() => window.workerRequests.at(-1).text), 'Hands to the capstan!');
    assert.equal(await page.evaluate(() => window.gains.at(-1).gain.value), 0.5);
    await page.evaluate(() => window.sendWorkerData('{"engine":"Kokoro","rate":24000,"pcm":"AQD//w=="}\n'));
    await page.waitForFunction(() => window.pcmStarts.length === 7);
    const stopsBeforeBeat = await page.evaluate(() => window.pcmStops);
    await sing(2);
    assert.deepEqual(await page.evaluate(() => window.gainFades), [0], 'a replaced line fades out');
    await page.clock.fastForward(100);
    assert.equal(await page.evaluate(() => window.pcmStops), stopsBeforeBeat + 1, 'the next beat replaces the last line');
    assert.equal(await page.evaluate(() => window.workerRequests.at(-1).text), 'Heave, hearties, heave!');
    await page.evaluate(() => window.receiveShanty('c'.repeat(32), '0', '0', '0'));
    assert.ok(await page.evaluate(() => window.workerRequests.at(-1).options.signal.aborted), 'a stop cue aborts the worker line');
    await sing(3);
    await page.clock.fastForward(2100);
    assert.ok(await page.evaluate(() => window.workerRequests.at(-1).options.signal.aborted), 'a line that misses its beat is dropped');
    assert.equal((await speakLog(page)).length, callsBeforeWorker, 'a late worker line does not fall back after its beat');
    await sing(4);
    await page.evaluate(() => { window.sendWorkerData('{"done":false}\n'); window.workerStream.close(); });
    await page.waitForFunction(() => window.workerRequests.at(-1).options.signal.aborted);
    assert.equal((await speakLog(page)).length, callsBeforeWorker, 'a paired worker failure drops the line, keeping one voice per verse');
    await sing(5);
    await page.evaluate(() => {
      window.sendWorkerData('{"engine":"Kokoro","rate":24000,"pcm":"AQD//w=="}\n{"done":true}\n');
      window.workerStream.close();
    });
    await page.waitForFunction(() => window.pcmStarts.length === 8);
    const stopsBeforeTail = await page.evaluate(() => window.pcmStops);
    await page.clock.fastForward(2300);
    assert.equal(await page.evaluate(() => window.pcmStops), stopsBeforeTail, 'a started line may run a little past its beat');
    await page.clock.fastForward(400);
    await page.clock.fastForward(100);
    assert.equal(await page.evaluate(() => window.pcmStops), stopsBeforeTail + 1, 'but not far past it');
    assert.ok(await page.evaluate(() => window.gainDisconnects >= window.gains.length), 'shanty gain nodes are released');
    await page.locator('#chat-tts-worker-disconnect').click();

    const legacy = await context.newPage();
    await legacy.addInitScript(() => {
      Object.defineProperty(window, 'SpeechSynthesisUtterance', { value: undefined, configurable: true });
    });
    await legacy.goto(pathToFileURL(file).href);
    assert.ok(await legacy.locator('#chat-tts-on').isDisabled());
    assert.ok(await legacy.locator('#chat-tts-preview').isDisabled());
    assert.ok(await legacy.locator('#chat-shanty-on').isDisabled());
    assert.match(await status(legacy), /does not support/);
    await send(legacy, tts('Still readable'));
    assert.match(await legacy.locator('#messages').textContent(), /Still readable/);
    assert.deepEqual(errors, []);
    assert.deepEqual(external, [], 'no request left the test browser; the optional worker is a loopback-only mock');
    console.log('PASS actual chat page: local voice only, opt in, scope, bounds, cancellation, history, legacy and no egress');
  } catch (e) {
    fs.writeFileSync(path.join(dir, 'browser.failure'), String(e.stack));
    throw e;
  } finally {
    await browser.close();
  }
})().catch(error => { console.error(error); process.exitCode = 1; });
