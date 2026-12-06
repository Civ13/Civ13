# Phone control panel (phase 1: read-only)

`Civ13.exe --web-panel` serves a small HTTPS page on the home network so a phone can
see the Host tab's region board: run state, players, build, last save, problems and
the manager's "needs you" items. Phase 1 only reads. It runs only the host scripts'
`status` and `check-update` (at most every 15 seconds and every 15 minutes), never
an action. Stopping the panel never touches a server.

Home Wi-Fi only: the panel listens on one private IPv4 address of this PC and drops
any peer outside that address's home subnet before TLS. There is no router port
forward, tunnel or public address, so it does not work on mobile data.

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
4. Start the panel: `Civ13.exe --web-panel`. Keep that window open.
5. In a second window: `Civ13.exe --web-panel --pair`. It prints an 8-digit code,
   good for 5 minutes and 5 tries, and the steps below.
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

- `Civ13.exe --web-panel --devices` lists paired phones.
- `Civ13.exe --web-panel --revoke <id>` signs one out at once (no restart needed).

## Files

`%LOCALAPPDATA%\Civ13\web-panel\`: `ca.cer` (public), `server.pfx` (the panel's
certificate and key; keep the folder private), `devices.json`, `pairing.json`
while a code is open.

## Next phases

2. Everyday actions with a confirm tap and replay-safe receipts.
3. Bot, translator and manager acknowledgements.
4. Retire the older `scripts/gaia-host/mobile_host.py` draft; launcher window
   controls for pairing and the panel.

Tests: `dotnet run --project tests/Launcher.Tests.csproj -- --hosting-only`
(WebPanelTests, including a loopback HTTPS round trip).
