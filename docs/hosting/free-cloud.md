# Hosting on Oracle Cloud Always Free and Cloudflare

Run the full 10-game BYOND Server Manager (BSM), Civ13, Pocket Stronghold 13, Kepler Station, and `civ13-core` stack on
headless Ubuntu 24.04 LTS at $0/month by pairing Oracle Cloud Infrastructure (OCI) Always Free compute with Cloudflare's
free edge (Cloudflare Tunnel, Cloudflare Worker + R2 asset CDN, and Cloudflare Access Zero Trust).

| Resource | Free tier allowance | How this stack uses it |
| --- | --- | --- |
| OCI Ampere ARM64 (`VM.Standard.A1.Flex`) | 4 OCPUs, 24 GiB RAM, 1 public IPv4 | Primary host running all 10 BSM games, doorman, routing relay, transfer agents, `unloaded_store_gateway.py`, `discord_activity`, `Manager.Cli`, and `cloudflared` |
| OCI AMD x86_64 (`VM.Standard.E2.1.Micro`) | Up to 2 VMs, 1 GiB RAM each | Optional hybrid native-x86 workers for lightweight regions (`tutorial`, `railyard`, or standby gateways) over the private VCN |
| OCI Block Volumes & Egress | 200 GiB total storage, 10 TB/month egress | 200 GiB boot disk (or 100 GiB primary + 2 x 50 GiB Micro workers) holding git checkouts, worktrees, world saves, and SQLite WAL ledgers |
| Cloudflare R2 + Worker | 10 GB storage, 1M Class A, 10M Class B/month | Serves immutable content-hashed `civ13-core` asset packs (`packs/*`, `ui/*`), `manifest.json`, and edge-cached `/status.json` with zero repeat R2 reads |
| Cloudflare Tunnel + Access Zero Trust | Free outbound tunnel, up to 50 Access seats | Publishes `discord_activity` (Hotel Delphine, WebGL2 play, Planners, Replay Viewer, Browser Voice) and protects the loopback BSM Operator API with zero public HTTP/WS ports on OCI |

### How 32-bit x86 BYOND runs on ARM64 alongside native 64-bit services

BYOND 516 Linux (`DreamMaker`, `DreamDaemon`, `libbyond.so`, `libext.so`) and game FFI libraries (`librust_g.so`,
`libdflib.so`, and `libsavestream.so`) are 32-bit x86 (`i386`) ELF binaries. `tools/free-cloud/oci/bootstrap-oci-ubuntu.sh`
configures a split-architecture runtime on Ubuntu 24.04 `aarch64`:

- **32-bit `i386` user-mode execution (`binfmt_misc` + multiarch `i386` sysroot)**: Scopes `ports.ubuntu.com` to `arm64`,
  adds `archive.ubuntu.com` for `[arch=i386]` (`libc6:i386`, `libstdc++6:i386`, `libgcc-s1:i386`, `libcurl4t64:i386`,
  `libssl3t64:i386`, `zlib1g:i386`), cross-compiles `libsavestream.so` locally with `i686-linux-gnu-gcc`, and runs
  `DreamMaker` and `DreamDaemon` transparently through `FEXInterpreter`, `box86`, or `qemu-i386-static` (auto-detected
  with 4 KiB kernel page verification).
- **Native 64-bit `aarch64` execution (zero emulation overhead)**: Python 3.12 (`gaia_host.py`, `shard_group.py`,
  `relay.py`, transfer agents, `unloaded_store_gateway.py`, `asset_packs.py`, `publish_r2.py`), Node.js 22
  (`discord_activity/server.mjs`, `voice_gateway.mjs`, `byond-devtools`, `tgui` builds), .NET 8 (`Manager.Cli`
  `linux-arm64`), `cloudflared`, and the 64-bit `savestream_helper` (compiled with native `aarch64` `gcc` and spawned
  by 32-bit `libsavestream.so` over an `AF_UNIX` `socketpair`) all run natively on Ampere ARM64 cores.

## Setup

1. **Deploy the Cloudflare R2 + Worker asset and status edge** (from `civ13-core/tools/cloudflare/asset-edge-worker/`):
   - Create one free R2 bucket (for example `oci-byond-game-assets`) and deploy `worker.mjs` on an additive subdomain
     (for example `https://oci-assets.example.com`) with a `STATUS_PUSH_TOKEN` secret.
   - Create an R2 S3 API token scoped to that bucket for unattended pre-cutover asset pack uploads.
   - Create a Cloudflare Tunnel in Zero Trust pointing `oci-play.example.com` at `http://127.0.0.1:47302` and
     `oci-ops.example.com` at `http://127.0.0.1:47310`, and place a Cloudflare Access policy in front of `oci-ops.example.com`.
2. **Provision the Oracle Cloud Always Free host with Terraform**:
   - Copy `tools/free-cloud/oci/terraform.tfvars.example` to `tools/free-cloud/oci/terraform.tfvars` (git-ignored; never
     commit `terraform.tfvars`) and set your OCI home-region tenancy OCIDs, SSH public key, `public_byond_hostname`,
     `asset_cdn_base_url`, and `status_push_url`.
   - Run:

     ```bash
     cd tools/free-cloud/oci
     terraform init
     terraform plan
     terraform apply
     ```

   - Terraform refuses any non-Always-Free shape, > 4 OCPUs, > 24 GiB RAM, > 2 Micro VMs, > 200 GiB combined block
     storage, or any HTTP/WebSocket port (`80`, `443`, `1731`, `2021`, `8787`, `47302`, `47310`) in the VCN Security
     List.
   - Point a DNS-only (grey-cloud, unproxied) `A` record for `oci-byond.example.com` at `primary_public_ipv4`.
3. **Complete secret files and initialize the region groups** (if provisioning an existing Ubuntu 24.04 VM without
   cloud-init, run `sudo bash tools/free-cloud/oci/bootstrap-oci-ubuntu.sh` first):
   - Fill in `/etc/civ13/r2.env` with your R2 S3 credentials (`chmod 0640 root:civ13`), copy `/etc/civ13/bsm-status.token`
     to match your Worker's `STATUS_PUSH_TOKEN`, and place your tunnel credentials at `/etc/civ13/cloudflared/credentials.json`.
   - Edit `/etc/civ13/cloudflared/config.yml` to set your tunnel UUID and replace `oci-play.example.com` and
     `oci-ops.example.com` with your actual Cloudflare Tunnel hostnames before starting `cloudflared-civ13.service`.
   - Edit `/etc/civ13/discord-activity.json` to set your Discord Application ID and public key, and replace `public_url`
     plus `voice_gateway.allowed_origins` with your actual browser hostname (`https://<your-play-hostname>`).
   - Set up the main world and enabled companion games, then start the services:

     ```bash
     sudo -u civ13 python3 /srv/civ13/src/Civ13/scripts/shard-group/shard_group.py --config /srv/civ13/groups/earth.json setup
     for g in tdm pocket-stronghold fortress hotel deep-crew sol-zero outbreak station kepler-station; do
       sudo -u civ13 python3 /srv/civ13/src/Civ13/scripts/shard-group/shard_group.py --config "/srv/civ13/groups/${g}.json" setup
     done
     sudo systemctl enable --now civ13-unloaded-store.service civ13-host.service civ13-bsm-manager.service cloudflared-civ13.service
     sudo -u civ13 python3 /srv/civ13/src/Civ13/scripts/shard-group/shard_group.py --config /srv/civ13/groups/earth.json start
     ```

## Management

- **Self-healing and status (`Manager.Cli`)**: `civ13-bsm-manager.service` runs BSM's `ReconcileLoop` every 30 seconds
  across `earth.json` and all enabled companion games (`--also-companions`), healing safe lock/stage findings while
  respecting player vetoes and 24-hour escalation caps, and pushing sanitized public status to `/status.json` at the
  Cloudflare edge:

  ```bash
  sudo -u civ13 /opt/civ13/bsm/Manager.Cli status --config /srv/civ13/groups/earth.json --also-companions
  sudo -u civ13 /opt/civ13/bsm/Manager.Cli games --config /srv/civ13/groups/earth.json
  sudo -u civ13 /opt/civ13/bsm/Manager.Cli journal --config /srv/civ13/groups/earth.json --tail 30
  ```

- **Switching individual companion games on or off**:

  ```bash
  sudo -u civ13 /opt/civ13/bsm/Manager.Cli game-on --config /srv/civ13/groups/earth.json --game kepler-station --apply
  sudo -u civ13 /opt/civ13/bsm/Manager.Cli game-off --config /srv/civ13/groups/earth.json --game kepler-station --apply
  ```

- **Remote operator API via Cloudflare Access**: With `ops.example.com` protected by Cloudflare Access Zero Trust and
  the bearer token in `/etc/civ13/bsm-operator.token`, query `GET /api/health`, `GET /api/status`, `GET /api/journal`,
  or `POST /api/commands` (`ack`, `pause`, `resume`, `game-on`, `game-off`, `check-update`) without opening any admin
  port on OCI.
- **Unattended zero-admin auto-updates**: With `"auto_update": true`, `civ13-host.service` periodically fetches
  `origin/master` across `Civ13`, `Pocket-Stronghold-13`, `Kepler-Station-13`, and the `civ13-core` submodule, runs
  storey/tgui prebuilds and `DreamMaker` beside running worlds, builds content-hashed asset packs, and runs
  `core/tools/assets/publish_r2.py` (uploading `packs/*` and `ui/*` first, verifying presence, and uploading
  `manifest.json` last while enforcing the 8.5 GiB R2 free-tier cap). Only after compile and R2 publish succeed does it
  hand over or restart empty worlds (or run a player warning countdown after `auto_update_max_defer_minutes`). Any
  compile or R2 failure aborts the cutover and leaves live worlds running untouched. Host script edits under
  `scripts/gaia-host/` or `scripts/shard-group/` and `discord_activity` updates reload automatically.

## Configuration

### Fitting all 10 BSM games inside 24 GiB RAM

| Game ID | Config file | Default BYOND port(s) | Standby port(s) | Idle / memory behavior in 24 GiB budget |
| --- | --- | --- | --- | --- |
| `main-world` | `earth.json` | `1714` (gateway), `1716` (gaia), `1718` (atlantic), `1723` (tutorial), `1730` (relay), `1713` (doorman) | `1734`, `1736`, `1738`, `1743` | Gateway (~120 MiB) and tutorial (~180 MiB) stay up; Gaia (~1.4 GiB) freezes on `SIGSTOP` after 15 min empty; distant regions move to cold disk (0 MiB RAM) after `cold_after_minutes` |
| `tdm` | `tdm.json` | `1961` (barracks), `1962` (battle) | `1971`, `1972` | Barracks + Battle (~750 MiB combined); updates between rounds |
| `pocket-stronghold` | `pocket-stronghold.json` | `1981` | `1991` | ~450 MiB active; `zram` compresses idle pages 3:1 |
| `fortress` | `fortress.json` | `2001` (lobby), `2002`-`2003` (fort slots) | `2011`-`2013` | Lobby (~220 MiB) stays up; fortress slots (~180 MiB each) save, park to lobby storage, and stop to 0 MiB RAM after 10 min empty |
| `hotel` | `hotel.json` | `2021` (loopback/internal only, via `discord_activity`) | `2031` | ~180 MiB; never exposed on public BYOND ports (`public: false`) |
| `deep-crew` | `deep-crew.json` | `1941` | `1951` | ~320 MiB; restarts onto updates automatically while empty |
| `sol-zero` | `sol-zero.json` | `2041` | `2051` | ~350 MiB; restarts onto updates automatically while empty |
| `outbreak` | `outbreak.json` | `1921` | `1931` | ~650 MiB; flushes records cleanly before stop/update |
| `station` | `station.json` | `1901` | `1911` | `freeze_cold: true` saves and shuts down to 0 MiB RAM after 15 min idle, cold-starting on wake |
| `kepler-station` | `kepler-station.json` | `1925` | `1935` | ~450 MiB; wired into `discord_activity` multi-game hub + R2 `/kepler` asset prefix |

Combined steady-state footprint with `zram` (`zstd`, 12 GiB compressed RAM pool + 8 GiB `/swapfile`), `shared_build: true`
(one compile slot at a time via `compile.lock` and one standby handover at a time via `handover.lock`), and
`evict_below_free_mb: 1536` stays around 6.5-9.5 GiB RSS, leaving over 14 GiB of headroom for Gaia standby handovers
and concurrent `DreamMaker` / `tgui` builds.

### Running side-by-side with Aurora and civ13.com

This stack is 100% additive and designed to run alongside existing Windows (`Aurora` / `%LOCALAPPDATA%\Civ13`) and Linux
(`civ13.com` `tdm.json` / `fortress.json`) hosts without interfering with them:

- **Non-conflicting BYOND Hub defaults**: Every group and region in `tools/free-cloud/configs/*.json` ships with
  `"public": false` and distinct `(OCI Cloud)` `SERVER_NAME` / `SERVERNAME` overlay titles so a newly deployed OCI host
  never duplicates, impersonates, or displaces live Gaia or `civ13.com` servers on the BYOND Hub. Only set
  `"public": true` on a front region when intentionally listing a distinct public server.
- **Additive subdomains, tunnel, and R2 bucket**: Use dedicated `oci-*` DNS records and resources (`oci-byond.<domain>`,
  `oci-play.<domain>`, `oci-ops.<domain>`, `oci-assets.<domain>`, a dedicated Cloudflare Tunnel, and a dedicated R2
  bucket such as `oci-byond-game-assets`) instead of reusing existing `civ13.com` or Aurora tunnel configs, Worker
  routes, or buckets.
- **Opt-in host automation**: `auto_update` defaults to `false`, `asset_pack_*` / `ASSET_CDN_BASE_URL` remain dormant
  when unset, `Doorman.check_self_reload()` only runs when `auto_update` is `true`, and `start_requires_byond_pager`
  keeps defaulting to `true` on Windows, so existing Aurora and `civ13.com` configurations behave identically without
  manual edits.

### BYOND 516 TLS 1.2 and asset streaming settings

- Overlay `config.local.txt` files set `ASSET_CDN_BASE_URL https://oci-assets.example.com/<game>`,
  `ASSET_MANIFEST_PATH data/assets/manifest.json`, `ASSET_PRELOAD_POLICY 1`, and `ASSET_UI_MODE webroot`.
- On your Cloudflare Free zone, keep **Minimum TLS Version** at **TLS 1.2** (never TLS 1.3-only) so BYOND 516 Dream
  Seeker's native HTTP stack can fetch `client.preload_rsc` `.zip` packs; if older Wine/Windows clients lack matching
  ciphers, enable the Worker's HTTP `/packs/` route (`FORCE_HTTPS_EXCEPT_PACKS`) while keeping UI and OAuth on HTTPS.

### Optional hybrid pairing with the 2 free x86_64 Micro VMs

To pair the 24 GiB ARM64 primary with 1 or 2 Always Free `VM.Standard.E2.1.Micro` AMD x86_64 VMs, set
`micro_worker_count = 2` and `primary_boot_volume_gbs = 100` in `terraform.tfvars` (`100 + 2 * 50 = 200 GiB` total).
Use `tools/free-cloud/configs/earth-hybrid-x86-micro.example.json` (`hosts` map with `CIV13_HOST_ID`) to pin lightweight
always-up regions (`tutorial`, `railyard`) onto native x86_64 hardware over the private `10.13.1.0/24` VCN subnet while
keeping memory-heavy persistent worlds and builds on the 24 GiB ARM64 primary.

Before starting the remote regions, establish loopback port forwards on the primary host for each worker's game,
transfer, and doorman ports (either via persistent SSH `-L` / `autossh` systemd tunnels over `10.13.1.0/24` or by running
`bsm-mesh` tunnel sync):

- `oci-x86-micro-1` (`10.13.1.11`): forward `127.0.0.1:1723 -> 10.13.1.11:1723` (game), `127.0.0.1:1733 -> 10.13.1.11:1733` (transfer), and `127.0.0.1:1813 -> 10.13.1.11:1813` (doorman).
- `oci-x86-micro-2` (`10.13.1.12`): forward `127.0.0.1:1725 -> 10.13.1.12:1725` (game), `127.0.0.1:1735 -> 10.13.1.12:1735` (transfer), and `127.0.0.1:1814 -> 10.13.1.12:1814` (doorman).

Confirm that the primary doorman reports both worker hosts reachable before routing players to those regions.

## Troubleshooting

- **OCI `Out of host capacity` during `terraform apply` for `VM.Standard.A1.Flex`**: Change `availability_domain_index`
  in `terraform.tfvars` between `0`, `1`, and `2`; Ampere capacity varies per availability domain within the same home
  region.
- **Players can reach `play.example.com` (Discord Activity / Hotel) but `byond://` joins time out**: Verify two things:
  (1) `byond.example.com` is a grey-cloud **DNS-only** `A` record in Cloudflare (Cloudflare's free HTTP proxy does not
  forward raw BYOND TCP ports `1713`/`1714`/`1730`), and (2) both OCI's VCN Security List (`terraform output
  opened_byond_public_tcp_ports`) and Ubuntu's host `iptables -L INPUT -n` allow those TCP ports (`bootstrap-oci-ubuntu.sh`
  inserts rules ahead of OCI Ubuntu's default `REJECT`).
- **`libbyond.so: cannot open shared object file` or `ELFCLASS32` on ARM64**: Always invoke `/opt/civ13/byond/wrapper/DreamMaker`
  and `/opt/civ13/byond/wrapper/DreamDaemon` (already set in `tools/free-cloud/configs/*.json`), and check
  `systemctl status systemd-binfmt.service` plus `sudo bash tools/free-cloud/oci/bootstrap-oci-ubuntu.sh --verify-only`.
- **An unattended auto-update did not cut over to a new commit**: Check `journalctl -u civ13-host.service -n 100` and
  `<region>/data/shard-host/stage.json`. By design, if `DreamMaker`, `tgui`/`storeys` prebuild, `asset_packs.py`, or
  `publish_r2.py` (for example invalid `/etc/civ13/r2.env` credentials or exceeding the 8.5 GiB R2 cap) fails, the
  cutover is refused before handover so live worlds keep running safely on their previous verified build.
- **BSM Operator API (`ops.example.com`) returns `401` or `403`**: Confirm Cloudflare Access passes authenticated
  operator sessions through to `http://127.0.0.1:47310` and include `Authorization: Bearer <token>` matching
  `/etc/civ13/bsm-operator.token`.
