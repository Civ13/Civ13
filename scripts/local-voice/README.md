# Experimental on-device chat voice

This is a player-side prototype, not a game server or launcher dependency. It
is off by default and does not change the existing OS voice when unpaired.
Do not install or run it on a game server. It does not download models or
send chat to another service. The model packs are not bundled.

1. In a Python 3.12 virtual environment, install `python -m pip install -r scripts/local-voice/requirements.txt`.
2. Unpack Sherpa's [Kokoro v1.0 full-precision
   pack](https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-multi-lang-v1_0.tar.bz2)
   and, optionally, its [KittenTTS Nano INT8
   pack](https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kitten-nano-en-v0_8-int8.tar.bz2).
   Check the model packs' included notices before redistributing them. The
   tested archives have these SHA-256 digests:

   - Kokoro: `60703707bc05ccd48d60e1eb723f38b07d6e474795a0b6a588d7220400e0f7a4`
   - KittenTTS: `6fa5be852612ce761094ba74ee6123b4fc4acfefa79bf64dc63acae4a83af2fd`
3. Run on the same PC as the client:

   ```text
   python scripts/local-voice/worker.py --kokoro "<Kokoro directory>" --kitten "<Kitten directory>"
   ```

   Either pack can be omitted. For a lower-powered machine, supply just Kitten.
   For controlled comparisons, `--threads` accepts 1 to 4, and the optional
   `--kokoro-speaker` and `--kitten-speaker` select an ID in the pack.
   `--whole-sentences` turns off clause splitting, described below.
4. Wait for the warmed-up message. In the Civ13 chat settings, paste the
   pairing code into **Experimental local voice worker pairing code**, click
   **Pair**, and then **Preview local voice**. Only pair chat windows you trust;
   never post the code in chat. The code is not saved and changes on worker
   restart. A successful worker preview identifies Kokoro or KittenTTS and reports when the first audio was queued (not audible latency).
5. Turn on **Read incoming IC speech aloud on this device** to read new,
   readable in-character messages. Forgetting the pairing stops in-flight
   speech and restores the prior system-voice path. Closing the chat discards
   the code. If a browser blocks loopback requests or cannot stream audio,
   use the local system voice; do not disable browser protections.

The helper binds only to `127.0.0.1:62138`. It accepts a single bounded
synthesis request at a time, requires the per-process pairing token, does
not log request bodies, and streams PCM chunks as sentences finish. A long
sentence is cut after commas and similar punctuation (or between words when
it has none), so its first clause plays while the rest is generated. On a
four-core cloud CPU that cut the wait for a 140-character sentence from about
2.1 s to 0.7 s with Kokoro. Use the full-precision Kokoro pack: the INT8 one
was about three times slower in the same test. It tries
Kokoro first, then KittenTTS if Kokoro cannot load or fails before emitting
audio. If the helper is unavailable, busy, or does not return a first chunk
within three seconds, chat can use an explicitly local system voice. It
does not repeat speech that already started. Changing chat tabs, turning
speech off, or leaving the page cancels playback.

## Verification

```sh
python3 -B tests/chat/test_local_voice_worker.py
node tests/chat/chat-local-speech.browser.test.js
```

Set `CHROMIUM_PATH` and `CHAT_TEST_TMP` as described in
[the chat test README](../../tests/chat/README.md). The worker tests use a
loopback address and small fake models. The Chromium test exercises the
production chat, not the actual Dream Seeker embedded browser.

For a native check, use an isolated local game on a test machine. Run the
preview on both packs, then repeat with the game rendering a normally
populated scene. Compare time to first audible speech, gaps between
sentences, and game frame time on the same lines. Start with four Kokoro
threads; do not assume that cloud CPU measurements transfer to a player
machine. Leave the prototype off by default until this check passes.
