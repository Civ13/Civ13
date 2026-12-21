# Phone control panel

The launcher serves a small HTTPS page on the home network so a paired phone can
see the Host tab's region board (run state, players, build, last save, problems,
the manager's "needs you" items) and do the everyday actions. It needs no setup:
the launcher window runs it whenever host.json has server control, and
`Civ13.exe --web-panel` runs it without the window. Stopping the panel never stops a server.

Home Wi-Fi only: the panel answers only on this PC's private IPv4 addresses on its
home networks (every adapter that is up and has a private address and a router, so
Wi-Fi and Ethernet but not Hyper-V or WSL switches), and drops any peer outside that
network's subnet before TLS. It follows the adapters: a new home address is picked
up within 30 seconds. There is no router port forward, tunnel or public address,
so it does not work on mobile data.

## What the phone can do

- Regions: start, save and stop, save and restart, save-update-restart with the
  players' countdown, sleep, wake, update while down, build the update now, clear
  a travel hold, acknowledge a manager alert. A card offers only what fits its state.
- The Gateway can be started or woken any time, but stopped, restarted, updated or
  put to sleep only in the 3 AM (New York) maintenance hour.
- All regions: run the daily maintenance now (shown with its next run; offered when
  the group saves and no run is under way), start the stopped regions, build the
  update beside every region, update the offline regions, match the gateway's build.
- Services: restart the host service (worlds keep running), pause or resume the
  manager's automatic fixes, start, stop or restart Civilizationbot, start or stop
  the chat translator.
- Desktop only, never accepted from a phone: kill, force restart, update without
  saving, fresh world, whole-group fresh world, epoch, config apply, unlock and force
  unlock, region setup, skipping the players' countdown, and stopping, restarting or
  updating every region at once (daily maintenance updates everything instead). If an update finds a region
  that did not save, the phone never force-stops it: the update is cancelled and
  the region started again, and you decide on the PC.

Every action is a question first (60 seconds, one per phone, bound to the phone and
the exact action), then a confirm tap. A receipt is written before the action is
sent, so tapping confirm twice, or retrying after a dropped connection, never sends
it again. Recent actions show on the page with their result; one still "running"
when the panel stopped is marked "unknown, check the PC". At most 30 action
requests a minute per phone.

## Operator page

A phone the PC marked as Operator gets a second page, **Operator**, beside **Servers**: pick a region, see its
players, find objects by type (with an optional name and level), and open any of them to read its description,
location, contents and values, following references from one object to the next. A plain value (a number, short
text or nothing) can be changed with the pencil beside it: the panel reads the value, asks the phone to confirm within
60 seconds, refuses if the value moved since the phone saw it, sends one change and reads it back into a receipt.
Objects, lists and identity or position values (ckey, key, loc, x, y, z and the like) are never changed from the phone.
The world logs each lookup and change under the phone's name; a phone gets at most 60 lookups and 10 changes a minute.
Config values, admin records and players' connections never reach the phone.

Give or take it in Host tab > **Phone panel...** (select the phone, then **Give operator page...**), or with
`Civ13.exe --web-panel --operator <id> on|off`. New phones start without it; reload the page on the phone after
changing it.

The page's **Verbs** list holds the admin verbs the PC owner chose: Host tab > **Phone panel...** > **Phone verbs...**, or
`Civ13.exe --web-panel --verbs`, `--verb add <name> [target|number|text ...]` and `--verb remove <name>`. It starts empty.
Verbs that delete, spawn, kick or ban, restart, send messages, call procs or change permissions are always refused, and
the world must also offer the verb to the panel. A verb's target is the open object (**Run on this**), a player
(`ckey:name`) or a map tile (`turf:x,y,z`). Every run is confirmed on the phone within 60 seconds, counts as one of the
10 changes a minute, and is logged under the phone's name with the world's answer in the receipt.

**View around this** on an open player, object or tile shows a picture of the tiles around it (radius 7, 4 or 2, no
player HUD). The PC asks the world for the view as the phone, draws it with the same renderer as the bot's Discord
pictures (Node.js 22 or newer on the PC) and sends the phone only the picture. One picture is drawn at a time, at most
6 a minute per phone, and the world logs each one under the phone's name. The phone starts the picture and asks for it
until it is drawn (the first one also sets up the renderer); a finished picture waits 2 minutes to be collected.

## Set up (once)

1. Open the launcher. The Host tab logs "Phone panel on https://...". The first
   time, Windows asks whether Civ13 may use the network: allow **Private networks**.
   (If it did not ask, run the line the panel prints once from an administrator prompt:
   `netsh advfirewall firewall add rule name="Civ13 launcher panel" dir=in action=allow protocol=TCP localport=8443-8444 remoteip=localsubnet profile=private`.)
   The home network must be set to **Private** in Windows network settings.
2. Host tab > **Phone panel...** > **Pair a phone...** (or `Civ13.exe --web-panel --pair`).
   It shows an 8-digit code, good for 5 minutes and 5 tries, and the steps below.
3. On the phone, on the home Wi-Fi, open `http://<PC address>:8444/ca.cer` and install
   the certificate as a trusted certificate authority. Check that its SHA-256
   fingerprint matches the one the launcher shows.
   - iPhone: Settings > Profile Downloaded > Install, then Settings > General >
     About > Certificate Trust Settings and turn it on.
   - Android: Settings > Security > Encryption & credentials > Install a
     certificate > CA certificate.
4. Open `https://<PC address>:8443`, enter the code and a name, and bookmark the page.

A DHCP reservation in the router keeps the PC's address, so phones keep their bookmark
and certificate.

### Changing it (optional)

`%LOCALAPPDATA%\Civ13\web-panel.json` is only needed to change the defaults:

| File | Effect |
| --- | --- |
| `{"schema": 1, "enabled": false}` | Panel off |
| `{"schema": 1, "port": 9000}` | Automatic, on another port (the next port serves the certificate) |
| `{"schema": 1, "bind": "192.168.1.8", "lan_cidr": "192.168.1.0/24", "port": 8443}` | One fixed address only (how hosts set it up before 2.3) |

## How it stays safe

- The launcher makes its own certificate authority, signs one certificate for
  exactly the panel's addresses and then discards the authority's private key, so
  nothing else can ever be signed with it. The authority is also name-constrained
  to those addresses. An address the certificate does not name yet, or a certificate
  within 30 days of expiry, makes a new authority; phones then install the new
  `ca.cer`. An adapter going away keeps the certificate.
- The certificate download (plain HTTP, port + 1) answers only while a pairing
  code is open, and serves nothing but the public certificate.
- Pairing gives the phone a random device key in a `Secure; HttpOnly;
  SameSite=Strict` cookie. `web-panel\devices.json` keeps only its SHA-256.
  Codes are stored hashed, expire after 5 minutes, close after 5 wrong tries, and
  the panel takes at most 10 pairing tries a minute.
- Every request must name, in `Host`, the panel's address on the peer's own home
  network (no DNS rebinding), and posts must come from that same address's `Origin`. Requests are one per connection,
  headers 8 KiB, bodies 1 KiB, 10 seconds, 16 connections at once. Every answer has a
  strict Content-Security-Policy and `no-store`.
- The phone sees a fixed set of board fields, never paths, tokens or host config.

## Manage phones

Host tab > **Phone panel...** lists paired phones with **Remove** and the operator page switch. From a console:
`Civ13.exe --web-panel --devices` and `Civ13.exe --web-panel --revoke <id>`.
Removing signs a phone out at once.

## Files

`%LOCALAPPDATA%\Civ13\web-panel\`: `ca.cer` (public), `server.pfx` (the panel's
certificate and key; keep the folder private), `devices.json`, `operator-verbs.json`
(the verbs phones may run), `pairing.json` while a code is open, `receipts\` (the last 200 phone actions).

The older `scripts/gaia-host/mobile_host.py` draft (LAN client certificates,
one server, never activated) was removed in favour of this panel, and so was
host.json's `mobile_url`.

Tests: `dotnet run --project tests/Launcher.Tests.csproj -- --hosting-only`
(WebPanelTests: settings, certificates, pairing, parsing, routing, actions with
fake host scripts, and a loopback HTTPS round trip).
