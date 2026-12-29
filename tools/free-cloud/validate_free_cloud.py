#!/usr/bin/env python3
"""Offline contract, schema, and security validation suite for tools/free-cloud/ and docs/hosting/free-cloud.md.

Runs with Python 3 stdlib only (zero pip dependencies) on Linux/WSL2 and Windows:
    python3 -m unittest tools/free-cloud/validate_free_cloud.py -v
"""
from __future__ import annotations

import copy
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import unittest

REPO_ROOT = Path(__file__).resolve().parents[2]
FREE_CLOUD_DIR = REPO_ROOT / "tools" / "free-cloud"
OCI_DIR = FREE_CLOUD_DIR / "oci"
SYSTEMD_DIR = FREE_CLOUD_DIR / "systemd"
CONFIGS_DIR = FREE_CLOUD_DIR / "configs"
FREE_CLOUD_DOC = REPO_ROOT / "docs" / "hosting" / "free-cloud.md"

ALL_10_GROUP_FILES = (
    "earth.json",
    "tdm.json",
    "pocket-stronghold.json",
    "fortress.json",
    "hotel.json",
    "deep-crew.json",
    "sol-zero.json",
    "outbreak.json",
    "station.json",
    "kepler-station.json",
)

FORBIDDEN_PUBLIC_PORTS = {80, 443, 1731, 2021, 8080, 8443, 8787, 47302, 47310, 47400, 47401, 55581}
VALID_ASSET_UI_MODES = {"auto", "browse_rsc", "webroot"}


def _load_shard_group():
    sg_path = REPO_ROOT / "scripts" / "shard-group" / "shard_group.py"
    spec = importlib.util.spec_from_file_location("civ13_shard_group", sg_path)
    module = importlib.util.module_from_spec(spec)
    assert spec.loader is not None
    spec.loader.exec_module(module)
    return module


SHARD_GROUP = _load_shard_group()


class FreeCloudValidationTests(unittest.TestCase):
    def test_no_em_dashes_and_unix_lf_on_linux_files(self):
        checked = list(FREE_CLOUD_DIR.rglob("*")) + [FREE_CLOUD_DOC]
        for path in checked:
            if not path.is_file() or "__pycache__" in path.parts:
                continue
            raw = path.read_bytes()
            text = raw.decode("utf-8")
            self.assertNotIn("\u2014", text, f"em dash found in {path}")
            if path.suffix in (".sh", ".service", ".tf", ".tftpl", ".yml", ".example", ".txt"):
                self.assertNotIn(b"\r\n", raw, f"CRLF line endings found in Linux file {path}")

    def test_operator_guide_matches_docs_hosting_conventions(self):
        self.assertTrue(FREE_CLOUD_DOC.is_file(), "docs/hosting/free-cloud.md is missing")
        text = FREE_CLOUD_DOC.read_text(encoding="utf-8")
        for heading in ("Setup", "Management", "Configuration", "Troubleshooting"):
            matches = re.findall(rf"^## {heading}$", text, re.M)
            self.assertEqual(1, len(matches), f"expected exactly one '## {heading}' heading in free-cloud.md")
        for game_id in (
            "main-world",
            "tdm",
            "pocket-stronghold",
            "fortress",
            "hotel",
            "deep-crew",
            "sol-zero",
            "outbreak",
            "station",
            "kepler-station",
        ):
            self.assertIn(game_id, text, f"free-cloud.md must document {game_id}")

    def test_all_10_game_configs_pass_shard_group_validation_and_never_clash(self):
        loaded_groups = []
        for filename in ALL_10_GROUP_FILES:
            cfg_path = CONFIGS_DIR / filename
            self.assertTrue(cfg_path.is_file(), f"missing config template {cfg_path}")
            raw = json.loads(cfg_path.read_text(encoding="utf-8"))

            # Verify unattended zero-admin auto-update + R2 asset streaming keys on every group.
            self.assertIs(raw.get("auto_update"), True, f"{filename} must enable auto_update")
            self.assertIs(raw.get("update_when_empty"), True, f"{filename} must enable update_when_empty")
            self.assertIs(raw.get("start_requires_byond_pager"), False, f"{filename} must disable Windows pager gate on Linux")
            self.assertIn("asset_pack_out_dir", raw, f"{filename} missing asset_pack_out_dir")
            self.assertIn("asset_pack_base_url", raw, f"{filename} missing asset_pack_base_url")
            r2 = raw.get("asset_pack_r2")
            self.assertIsInstance(r2, dict, f"{filename} missing asset_pack_r2 object")
            self.assertIs(r2.get("enabled"), True)
            self.assertLessEqual(float(r2.get("max_gib", 10.0)), 9.5, "R2 cap must stay safely below 10 GB free tier")
            self.assertGreaterEqual(int(r2.get("keep_generations", 0)), 2)

            # Verify Civ13 .dmm maps exist in repository.
            if raw.get("game", "civ13") == "civ13":
                for region in raw["regions"]:
                    map_rel = region.get("map")
                    self.assertTrue(map_rel and (REPO_ROOT / map_rel).is_file(), f"missing map {map_rel} in {filename}")

            # Verify Linux absolute POSIX paths on raw template, and adapt drive prefix when running check_group on Windows.
            for posix_key in ("repository", "root"):
                self.assertTrue(raw[posix_key].startswith("/"), f"{filename} {posix_key} must be a POSIX absolute path")
            for opt_key in ("served_by",):
                if opt_key in raw:
                    self.assertTrue(raw[opt_key].startswith("/srv/civ13/"), f"{filename} {opt_key} must start with /srv/civ13/")
            if "also_serve" in raw:
                self.assertTrue(all(p.startswith("/srv/civ13/") for p in raw["also_serve"]))

            for_check = copy.deepcopy(raw)
            if os.name == "nt":
                for k in ("repository", "root", "served_by"):
                    if isinstance(for_check.get(k), str) and for_check[k].startswith("/"):
                        for_check[k] = "C:" + for_check[k]
                if isinstance(for_check.get("also_serve"), list):
                    for_check["also_serve"] = ["C:" + p if p.startswith("/") else p for p in for_check["also_serve"]]

            checked = SHARD_GROUP.check_group(for_check, cfg_path)
            loaded_groups.append(checked)

        # Verify earth.json names all 9 companion configs in also_serve.
        earth_raw = json.loads((CONFIGS_DIR / "earth.json").read_text(encoding="utf-8"))
        self.assertEqual(9, len(earth_raw["also_serve"]))
        expected_companions = {f"/srv/civ13/groups/{name}" for name in ALL_10_GROUP_FILES if name != "earth.json"}
        self.assertEqual(expected_companions, set(earth_raw["also_serve"]))

        # Verify zero group id, root folder, doorman, relay, standby, transfer, or game port clashes across all 10 games!
        SHARD_GROUP.check_groups_together(loaded_groups)

        # Verify all template groups and regions default to public: false so side-by-side OCI deployments
        # never impersonate or displace live Aurora / civ13.com servers on the BYOND Hub.
        for filename in (*ALL_10_GROUP_FILES, "earth-hybrid-x86-micro.example.json"):
            grp_raw = json.loads((CONFIGS_DIR / filename).read_text(encoding="utf-8"))
            self.assertIs(grp_raw.get("public"), False, f"{filename} group public must default to False")
            for reg in grp_raw["regions"]:
                self.assertNotEqual(reg.get("public"), True, f"{filename} region {reg['id']} must not default to public: True")

    def test_overlay_configs_and_bootstrap_overlay_materialization(self):
        # 1. Every overlay-*-config.local.txt must use a DM-accepted ASSET_UI_MODE (auto, browse_rsc, webroot).
        overlay_templates = (
            "overlay-civ13-config.local.txt",
            "overlay-ps13-config.local.txt",
            "overlay-kepler-config.local.txt",
        )
        for tpl_name in overlay_templates:
            tpl_path = CONFIGS_DIR / tpl_name
            self.assertTrue(tpl_path.is_file(), f"missing overlay template {tpl_path}")
            seen_ui_mode = False
            for raw_line in tpl_path.read_text(encoding="utf-8").splitlines():
                line = raw_line.strip()
                if not line or line.startswith("#"):
                    continue
                parts = line.split(None, 1)
                key, val = parts[0], (parts[1].strip() if len(parts) > 1 else "")
                if key == "ASSET_UI_MODE":
                    seen_ui_mode = True
                    self.assertIn(val, VALID_ASSET_UI_MODES, f"invalid ASSET_UI_MODE {val!r} in {tpl_name}")
                elif key == "ASSET_PRELOAD_POLICY":
                    self.assertIn(val, {"0", "1", "2"}, f"invalid ASSET_PRELOAD_POLICY {val!r} in {tpl_name}")
            self.assertTrue(seen_ui_mode, f"{tpl_name} must declare ASSET_UI_MODE")

        # 2. Every group-level and region-level overlay directory across all 10 game JSONs
        #    must be created by bootstrap-oci-ubuntu.sh, and CIV13_ASSET_CDN_BASE_URL must be substituted.
        bootstrap_text = (OCI_DIR / "bootstrap-oci-ubuntu.sh").read_text(encoding="utf-8")
        self.assertIn("render_overlay_config", bootstrap_text)
        self.assertNotIn("ASSET_UI_MODE cdn", bootstrap_text)

        referenced_overlay_names = set()
        for filename in ALL_10_GROUP_FILES:
            raw = json.loads((CONFIGS_DIR / filename).read_text(encoding="utf-8"))
            if raw.get("overlay"):
                referenced_overlay_names.add(raw["overlay"].rsplit("/", 1)[-1])
            for region in raw["regions"]:
                if region.get("overlay"):
                    referenced_overlay_names.add(region["overlay"].rsplit("/", 1)[-1])

        for overlay_name in sorted(referenced_overlay_names):
            expected_mkdir = f"${{CIV13_BASE}}/groups/overlay/{overlay_name}/config"
            self.assertIn(
                expected_mkdir,
                bootstrap_text,
                f"bootstrap-oci-ubuntu.sh must mkdir -p {expected_mkdir} for shard_group.py setup",
            )

    def test_hybrid_x86_micro_multi_host_config_passes_shard_group_check(self):
        hybrid_path = CONFIGS_DIR / "earth-hybrid-x86-micro.example.json"
        raw = json.loads(hybrid_path.read_text(encoding="utf-8"))
        checked = SHARD_GROUP.check_group(copy.deepcopy(raw), hybrid_path)
        self.assertTrue(SHARD_GROUP.is_multi_host(checked))
        self.assertEqual("oci-arm-primary", SHARD_GROUP.primary_host(checked))
        self.assertIn("oci-x86-micro-1", checked["hosts"])
        self.assertIn("oci-x86-micro-2", checked["hosts"])

    def test_discord_activity_bsm_host_and_cloudflared_templates(self):
        da = json.loads((CONFIGS_DIR / "discord-activity.json").read_text(encoding="utf-8"))
        self.assertEqual(47302, da["port"])
        self.assertIn("civ13", da["games"])
        self.assertIn("kepler-station", da["games"])
        self.assertTrue(da["games"]["civ13"]["planners"])
        self.assertEqual("127.0.0.1", da["voice_gateway"]["router_host"])

        bsm_host = json.loads((CONFIGS_DIR / "bsm-host.json").read_text(encoding="utf-8"))
        self.assertEqual(1, bsm_host["schema"])
        self.assertEqual(9, len(bsm_host["games"]))
        self.assertIn("config", bsm_host["control"], "bsm-host.json control must supply control.config for LocalHosting.Load")
        self.assertTrue(bsm_host["control"]["config"].startswith("/srv/civ13/"))

        cf_yml = (CONFIGS_DIR / "cloudflared-config.yml").read_text(encoding="utf-8")
        self.assertIn("http://127.0.0.1:47302", cf_yml)
        self.assertIn("http://127.0.0.1:47310", cf_yml)
        self.assertNotIn("8787", cf_yml.split("ingress:", 1)[1].split("# Note:", 1)[0])
        self.assertIn("service: http_status:404", cf_yml)

    def test_systemd_units_match_component_cli_contracts_and_loopback_security(self):
        unloaded = (SYSTEMD_DIR / "civ13-unloaded-store.service").read_text(encoding="utf-8")
        self.assertIn("unloaded_store_gateway.py", unloaded)
        self.assertIn("--host 127.0.0.1", unloaded)
        self.assertIn("--port 8787", unloaded)
        self.assertIn("--token-file /etc/civ13/unloaded-store.token", unloaded)
        self.assertIn("IPAddressDeny=any", unloaded)

        host_unit = (SYSTEMD_DIR / "civ13-host.service").read_text(encoding="utf-8")
        self.assertIn("scripts/gaia-host/gaia_host.py", host_unit)
        self.assertIn("--group /srv/civ13/groups/earth.json", host_unit)
        self.assertIn("KillMode=process", host_unit)

        bsm_unit = (SYSTEMD_DIR / "civ13-bsm-manager.service").read_text(encoding="utf-8")
        for expected_flag in (
            "Manager.Cli daemon",
            "--config /srv/civ13/groups/earth.json",
            "--shard-group /srv/civ13/src/Civ13/scripts/shard-group/shard_group.py",
            "--also-companions",
            "--http-bind 127.0.0.1",
            "--http-port 47310",
            "--token-file /etc/civ13/bsm-operator.token",
            "--status-push-url",
            "--status-token-file /etc/civ13/bsm-status.token",
            '"$${extra[@]}"',
        ):
            self.assertIn(expected_flag, bsm_unit)
        self.assertNotRegex(bsm_unit, r"(?<!\$)\$\{extra\[@\]\}", "systemd ExecStart must escape Bash array expansion as $${extra[@]}")

        cf_unit = (SYSTEMD_DIR / "cloudflared-civ13.service").read_text(encoding="utf-8")
        self.assertIn("cloudflared tunnel --no-autoupdate --config /etc/civ13/cloudflared/config.yml run", cf_unit)

    def test_terraform_enforces_always_free_limits_and_blocks_public_http_ws_ports(self):
        variables_tf = (OCI_DIR / "variables.tf").read_text(encoding="utf-8")
        main_tf = (OCI_DIR / "main.tf").read_text(encoding="utf-8")

        self.assertIn('var.primary_shape == "VM.Standard.A1.Flex"', variables_tf)
        self.assertIn('var.micro_shape == "VM.Standard.E2.1.Micro"', variables_tf)
        self.assertIn("var.primary_ocpus <= 4", variables_tf)
        self.assertIn("var.primary_memory_in_gbs <= 24", variables_tf)
        self.assertIn("contains([0, 1, 2], var.micro_worker_count)", variables_tf)
        self.assertIn("local.total_block_volume_gbs <= 200", main_tf)

        # Ensure default port lists contain zero forbidden HTTP/WebSocket/internal ports.
        for list_match in re.finditer(r"default\s*=\s*\[([0-9,\s]+)\]", variables_tf):
            ports = {int(tok.strip()) for tok in list_match.group(1).split(",") if tok.strip()}
            self.assertFalse(ports & FORBIDDEN_PUBLIC_PORTS, f"forbidden public port in Terraform default: {ports}")

        # Verify gitignore protects local terraform.tfvars and tfstate files.
        gitignore = (REPO_ROOT / ".gitignore").read_text(encoding="utf-8")
        self.assertIn("tools/free-cloud/oci/terraform.tfvars", gitignore)
        self.assertIn("tools/free-cloud/oci/*.tfstate", gitignore)

        # Verify bootstrap never uses eval on external repository files.
        bootstrap_text = (OCI_DIR / "bootstrap-oci-ubuntu.sh").read_text(encoding="utf-8")
        self.assertNotRegex(bootstrap_text, r"(?m)^\s*eval\b", "bootstrap-oci-ubuntu.sh must not eval dynamic data")

    def test_bootstrap_shell_syntax_and_dry_run_both_architectures(self):
        script = OCI_DIR / "bootstrap-oci-ubuntu.sh"
        self.assertTrue(script.is_file())
        bash = shutil.which("bash")
        if not bash or (sys.platform == "win32" and "system32" in bash.lower()):
            self.skipTest("native POSIX bash not directly on PATH; run inside WSL2/Linux")

        syntax = subprocess.run([bash, "-n", str(script)], capture_output=True, text=True, check=False)
        self.assertEqual(0, syntax.returncode, syntax.stderr)

        for arch, extra_args in (
            ("aarch64", []),
            ("aarch64", ["--x86-runtime", "fex"]),
            ("aarch64", ["--x86-runtime", "box86"]),
            ("x86_64", []),
        ):
            dry = subprocess.run(
                [bash, str(script), "--dry-run", "--arch-override", arch, "--enable-all-games", *extra_args],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(0, dry.returncode, f"--dry-run failed for {arch} {extra_args}: {dry.stderr}\n{dry.stdout}")
            self.assertIn(f"[civ13-bootstrap][{arch}]", dry.stdout)


if __name__ == "__main__":
    unittest.main()
