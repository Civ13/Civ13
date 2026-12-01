# Item examine probe

`probe.dm` creates every `/obj/item` type on a headless world and examines it
through the Examine verb, on the ground and held. It fails on any runtime during
examine and on an examine that prints no "That's ..." name line, except for the
types listed in `examine_probe_own_text()` whose examine deliberately prints its
own text or opens a window. It also logs how many items show a percent sign:
those lines reach the chat page through `receiveExamine` in
`interface/chat/chat.html`, which must not URL-decode BYOND's already decoded
packet a second time (`tests/chat/chat-repeat.browser.test.js` covers that).

```sh
bash scripts/cloud_byond_setup.sh
python3 tests/ecology_spawning/run_linux.py . tests/item_examine/probe.dm 900
```
