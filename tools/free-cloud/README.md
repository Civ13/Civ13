# Free Cloud Hosting Stack (Oracle Cloud Always Free + Cloudflare Free)

Zero-cost ($0/month) headless Linux infrastructure for hosting the full BYOND Server Manager
(BSM), Civ13, Pocket Stronghold 13, Kepler Station, and `civ13-core` 10-game stack on Oracle
Cloud Always Free paired with Cloudflare Free (Tunnel, Worker, R2, and Access Zero Trust).

For the step-by-step operator guide, see [`docs/hosting/free-cloud.md`](../../docs/hosting/free-cloud.md).

## Directory Layout

| Path | Purpose |
| --- | --- |
| `oci/versions.tf`, `variables.tf`, `main.tf`, `outputs.tf` | Terraform stack hard-guarded to Always Free limits (`VM.Standard.A1.Flex` <= 4 OCPUs / 24 GiB RAM, optional 0..2 `VM.Standard.E2.1.Micro` AMD x86_64 workers, <= 200 GiB total block storage, BYOND-only TCP Security List) |
| `oci/cloud-init.yaml.tftpl`, `terraform.tfvars.example` | Cloud-init first-boot template and example Terraform variables |
| `oci/bootstrap-oci-ubuntu.sh` | Idempotent Ubuntu 24.04 bootstrap supporting both `aarch64` (`binfmt_misc` + multiarch `i386` sysroot for 32-bit BYOND/shims + native ARM64 Python/Node/.NET/`savestream_helper`/`cloudflared`) and `x86_64` |
| `systemd/civ13-unloaded-store.service` | Loopback-only (`127.0.0.1:8787`) SQLite WAL unloaded-object store gateway |
| `systemd/civ13-host.service` | Multi-game host service (`gaia_host.py --group /srv/civ13/groups/earth.json serve`) with sleep/wake, doorman, relay, `discord_activity`, and unattended zero-admin auto-updating |
| `systemd/civ13-bsm-manager.service` | Headless .NET 8 BSM self-healing `Manager.Cli daemon` (`127.0.0.1:47310` operator API + Cloudflare `/status.json` edge status push) |
| `systemd/cloudflared-civ13.service` | Outbound-only Cloudflare Tunnel (`play.<domain>` -> `127.0.0.1:47302`, `ops.<domain>` -> `127.0.0.1:47310`) |
| `configs/earth.json` + 9 companion `*.json` | Clash-free group configurations for all 10 BSM games (`main-world`, `tdm`, `pocket-stronghold`, `fortress`, `hotel`, `deep-crew`, `sol-zero`, `outbreak`, `station`, `kepler-station`) |
| `configs/earth-hybrid-x86-micro.example.json` | Optional multi-host topology pairing the 24 GiB ARM64 primary with 2 Always Free `VM.Standard.E2.1.Micro` AMD x86_64 VMs |
| `configs/discord-activity.json`, `cloudflared-config.yml`, `bsm-host.json` | Templates for Discord Activity (WebGL2 play, Hotel Delphine, Planners, Replay Viewer, Browser Voice), Cloudflare Tunnel, and BSM schema-1 `host.json` |
| `validate_free_cloud.py` | Offline contract and schema test suite (`python3 -m unittest tools/free-cloud/validate_free_cloud.py -v`) |
