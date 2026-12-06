# Phone control panel

The launcher serves a small HTTPS page on the home network so a paired phone can
see the Host tab's region board (run state, players, build, last save, problems,
the manager's "needs you" items) and do the everyday actions. The launcher window
runs it whenever `web-panel.json` exists; `Civ13.exe --web-panel` runs it without
the window. Stopping the panel never stops a server.

Home Wi-Fi only: the panel listens on one private IPv4 address of this PC and drops
any peer outside that address's home subnet before TLS. There is no router port
forward, tunnel or public address, so it does not work on mobile data.

## What the phone can do

- Regions: start, save and stop, save and restart, save-update-restart with the
  players' countdown, sleep, wake, update while down, build the update now, clear
  a travel hold, acknowledge a manager alert. A card offers only what fits its state.
- The Gateway can be started or woken any time, but stopped, restarted, updated or
  put to sleep only in the 3 AM (New York) maintenance hour.
- Services: restart the host service (worlds keep running), start, stop or restart
  Civilizationbot, start or stop the chat translator.
- Desktop only, never accepted from a phone: kill, force restart, update without
  saving, fresh world, whole-group fresh world, epoch, config apply, unlock and force
  unlock, region setup, skipping the players' countdown. If an update finds a region
  that did not save, the phone never force-stops it: the update is cancelled and
  the region started again, and you decide on the PC.

Every action is a question first (60 seconds, one per phone, bound to the phone and
the exact action), then a confirm tap. A receipt is written before the action is
sent, so tapping confirm twice, or retrying after a dropped connection, never sends
it again. Recent actions show on the page with their result; one still "running"
when the panel stopped is marked "unknown, check the PC". At most 30 action
requests a minute per phone.

## Set up (once)

1. Find the PC's home address: `ipconfig`, the adapter's **IPv4 Address** (for
   example `192.168.1.8`) and its subnet (usually `192.168.1.0/24`).
2. Create `%LOCALAPPDATA%\Civ13\web-panel.json` (the launcher root beside `host.json`):
   ```json
   {"schema": 1, "bind": "192.168.1.8", "lan_cidr": "192.168.1.0/24", "port": 8443}
   ```
   Give the PC a fixed address (a DHCP reservation in the router) so it keeps working.
3. Allow the two ports through Windows Firewall for the home subnet only, from an
   administrator prompt (the panel prints this line with your values):
   ```
   netsh advfirewall firewall add rule name="Civ13 launcher panel" dir=in action=allow protocol=TCP localport=8443-8444 remoteip=192.168.1.0/24 profile=private
   ```
   The home network must be set to **Private** in Windows network settings.
4. Open the launcher. The Host tab logs "Phone panel on https://...". (Without
   the window: `Civ13.exe --web-panel` in a console.)
5. Host tab > **Phone panel...** > **Pair a phone...** (or `Civ13.exe --web-panel --pair`).
   It shows an 8-digit code, good for 5 minutes and 5 tries, and the steps below.
6. On the phone, on the home Wi-Fi, open `http://192.168.1.8:8444/ca.cer` and install
   the certificate as a trusted certificate authority. Check that its SHA-256
   fingerprint matches the one `--pair` printed.
   - iPhone: Settings > Profile Downloaded > Install, then Settings > General >
     About > Certificate Trust Settings and turn it on.
   - Android: Settings > Security > Encryption & credentials > Install a
     certificate > CA certificate.
7. Open `https://192.168.1.8:8443`, enter the code and a name, and bookmark the page.

## How it stays safe

- The launcher makes its own certificate authority, signs one certificate for
  exactly the panel's address and then discards the authority's private key, so
  nothing else can ever be signed with it. The authority is also name-constrained
  to that one address. A new address, or a certificate within 30 days of expiry,
  makes a new authority; phones then install the new `ca.cer`.
- The certificate download (plain HTTP, port + 1) answers only while a pairing
  code is open, and serves nothing but the public certificate.
- Pairing gives the phone a random device key in a `Secure; HttpOnly;
  SameSite=Strict` cookie. `web-panel\devices.json` keeps only its SHA-256.
  Codes are stored hashed, expire after 5 minutes, close after 5 wrong tries, and
  the panel takes at most 10 pairing tries a minute.
- Every request must name the panel's own address in `Host` (no DNS rebinding);
  pairing must come from the panel's own `Origin`. Requests are one per connection,
  headers 8 KiB, bodies 1 KiB, 10 seconds, 16 connections at once. Every answer has a
  strict Content-Security-Policy and `no-store`.
- The phone sees a fixed set of board fields, never paths, tokens or host config.

## Manage phones

Host tab > **Phone panel...** lists paired phones with **Remove**. From a console:
`Civ13.exe --web-panel --devices` and `Civ13.exe --web-panel --revoke <id>`.
Removing signs a phone out at once.

## Files

`%LOCALAPPDATA%\Civ13\web-panel\`: `ca.cer` (public), `server.pfx` (the panel's
certificate and key; keep the folder private), `devices.json`, `pairing.json`
while a code is open, `receipts\` (the last 200 phone actions).

The older `scripts/gaia-host/mobile_host.py` draft (LAN client certificates,
one server, never activated) was removed in favour of this panel, and so was
host.json's `mobile_url`.

Tests: `dotnet run --project tests/Launcher.Tests.csproj -- --hosting-only`
(WebPanelTests: settings, certificates, pairing, parsing, routing, actions with
fake host scripts, and a loopback HTTPS round trip).
