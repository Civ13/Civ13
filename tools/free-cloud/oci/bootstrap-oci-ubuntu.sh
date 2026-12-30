#!/usr/bin/env bash
# Automated Ubuntu 24.04 LTS bootstrap for hosting the full Civ13 + BSM + civ13-core
# 10-game stack on Oracle Cloud Always Free ($0/month) across BOTH:
#   - VM.Standard.A1.Flex (aarch64 / Ampere Altra ARM64, 4 OCPUs, 24 GiB RAM)
#   - VM.Standard.E2.1.Micro (x86_64 / AMD EPYC, 1 GiB RAM optional hybrid workers)
#
# Architecture split on aarch64:
#   - 32-bit x86 (i386) via binfmt_misc + multiarch i386 sysroot:
#       DreamMaker, DreamDaemon, libbyond.so, libext.so, librust_g.so, libdflib.so,
#       and 32-bit libsavestream.so (cross-compiled locally with i686-linux-gnu-gcc).
#   - Native 64-bit ARM64 (zero emulation overhead):
#       Python 3.12 (gaia_host.py, shard_group.py, relay.py, transfer agents,
#       unloaded_store_gateway.py, asset_packs.py, publish_r2.py), Node.js 22
#       (discord_activity server.mjs, Hotel Delphine, Planners, Replay Viewer,
#       Browser Voice, byond-devtools, tgui builds), .NET 8 (BSM Manager.Cli),
#       64-bit savestream_helper (spawned over AF_UNIX socketpair from 32-bit shim),
#       SQLite WAL stores, and cloudflared.
#
# Usage:
#   sudo bash tools/free-cloud/oci/bootstrap-oci-ubuntu.sh [options]
#
# Options:
#   --env-file <path>         Load environment overrides (default: /etc/civ13/free-cloud.env if present)
#   --x86-runtime <mode>      aarch64 x86 translator: auto (default), fex, box86, or qemu
#   --arch-override <arch>    Override uname -m (aarch64 or x86_64) for --dry-run testing
#   --enable-all-games        Enable all 10 BSM games in /srv/civ13/groups/earth.json (default on primary)
#   --main-only               Keep only main-world enabled initially
#   --skip-systemd            Install files/units without starting systemd services
#   --verify-only             Run non-destructive post-install verification checks only
#   --dry-run                 Print planned actions without mutating system state

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_HINT="$(cd -- "${SCRIPT_DIR}/../../.." && pwd)"

ENV_FILE="/etc/civ13/free-cloud.env"
DRY_RUN=0
VERIFY_ONLY=0
SKIP_SYSTEMD=0
ARCH_OVERRIDE=""
CLI_X86_RUNTIME=""
CLI_ENABLE_ALL=""

while (($# > 0)); do
	case "$1" in
	--env-file)
		ENV_FILE="${2:?missing path for --env-file}"
		shift 2
		;;
	--x86-runtime)
		CLI_X86_RUNTIME="${2:?missing mode for --x86-runtime}"
		shift 2
		;;
	--arch-override)
		ARCH_OVERRIDE="${2:?missing arch for --arch-override}"
		shift 2
		;;
	--enable-all-games)
		CLI_ENABLE_ALL="1"
		shift
		;;
	--main-only)
		CLI_ENABLE_ALL="0"
		shift
		;;
	--skip-systemd)
		SKIP_SYSTEMD=1
		shift
		;;
	--verify-only)
		VERIFY_ONLY=1
		shift
		;;
	--dry-run)
		DRY_RUN=1
		shift
		;;
	-h|--help)
		sed -n '2,33p' "${BASH_SOURCE[0]}" | sed 's/^# \?//'
		exit 0
		;;
	*)
		echo "ERROR: unknown option: $1" >&2
		exit 2
		;;
	esac
done

if [[ -f "$ENV_FILE" ]]; then
	# shellcheck disable=SC1090
	source "$ENV_FILE"
fi

CIV13_USER="${CIV13_USER:-civ13}"
CIV13_BASE="${CIV13_BASE:-/srv/civ13}"
CIV13_OPT="${CIV13_OPT:-/opt/civ13}"
CIV13_ETC="${CIV13_ETC:-/etc/civ13}"
if [[ ! "$CIV13_USER" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]]; then
	echo "ERROR: invalid CIV13_USER '${CIV13_USER}'" >&2
	exit 1
fi
for _dir_var in "$CIV13_BASE" "$CIV13_OPT" "$CIV13_ETC"; do
	if [[ ! "$_dir_var" =~ ^/[A-Za-z0-9._/-]+$ ]] || [[ "$_dir_var" == *".."* ]]; then
		echo "ERROR: invalid path override '${_dir_var}' (must be a clean absolute POSIX path)" >&2
		exit 1
	fi
done
CIV13_HOST_ROLE="${CIV13_HOST_ROLE:-primary}"
CIV13_HOST_ID="${CIV13_HOST_ID:-oci-arm-primary}"
CIV13_PUBLIC_HOST="${CIV13_PUBLIC_HOST:-127.0.0.1}"
CIV13_ASSET_CDN_BASE_URL="${CIV13_ASSET_CDN_BASE_URL:-}"
CIV13_STATUS_PUSH_URL="${CIV13_STATUS_PUSH_URL:-}"
CIV13_BYOND_TCP_PORTS="${CIV13_BYOND_TCP_PORTS:-1713 1714 1730 1901 1921 1925 1941 1961 1981 2001 2002 2003 2041}"
CIV13_X86_RUNTIME="${CLI_X86_RUNTIME:-${CIV13_X86_RUNTIME:-auto}}"
if [[ -n "$CLI_ENABLE_ALL" ]]; then
	CIV13_ENABLE_ALL_GAMES="$CLI_ENABLE_ALL"
else
	CIV13_ENABLE_ALL_GAMES="${CIV13_ENABLE_ALL_GAMES:-$([[ "$CIV13_HOST_ROLE" == "primary" ]] && echo 1 || echo 0)}"
fi

CIV13_REPO_URL="${CIV13_REPO_URL:-https://github.com/Civ13/Civ13.git}"
CIV13_REPO_BRANCH="${CIV13_REPO_BRANCH:-master}"
PS13_REPO_URL="${PS13_REPO_URL:-https://github.com/Valgorithms/Pocket-Stronghold-13.git}"
KEPLER_REPO_URL="${KEPLER_REPO_URL:-https://github.com/valzargaming/kepler-station.git}"
DEVTOOLS_REPO_URL="${DEVTOOLS_REPO_URL:-https://github.com/Civ13/byond-devtools.git}"
BSM_REPO_URL="${BSM_REPO_URL:-https://github.com/valzargaming/byond-server-manager.git}"

RAW_ARCH="${ARCH_OVERRIDE:-$(uname -m)}"
case "$RAW_ARCH" in
aarch64|arm64)
	HOST_ARCH="aarch64"
	DEB_ARCH="arm64"
	DOTNET_RID="linux-arm64"
	NODE_DIST_ARCH="linux-arm64"
	;;
x86_64|amd64)
	HOST_ARCH="x86_64"
	DEB_ARCH="amd64"
	DOTNET_RID="linux-x64"
	NODE_DIST_ARCH="linux-x64"
	;;
*)
	echo "ERROR: unsupported CPU architecture: ${RAW_ARCH} (expected aarch64 or x86_64)" >&2
	exit 1
	;;
esac

PAGE_SIZE="$(getconf PAGESIZE 2>/dev/null || echo 4096)"

log() {
	printf '[civ13-bootstrap][%s] %s\n' "$HOST_ARCH" "$*"
}

run_cmd() {
	if ((DRY_RUN)); then
		printf '[dry-run] '
		printf '%q ' "$@"
		printf '\n'
		return 0
	fi
	"$@"
}

retry() {
	local attempt
	for attempt in 1 2 3; do
		if "$@"; then
			return 0
		fi
		log "Attempt ${attempt}/3 failed: $*"
		sleep 4
	done
	return 1
}

require_root() {
	if ((DRY_RUN || VERIFY_ONLY)); then
		return 0
	fi
	if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
		echo "ERROR: bootstrap-oci-ubuntu.sh must run as root (use sudo or --dry-run)." >&2
		exit 1
	fi
}

# -- 1. Memory, zram, Swap & Kernel Sysctl Tuning (10 Games in 24 GiB RAM) ----

configure_memory_and_swap() {
	local total_ram_mb swap_gib
	total_ram_mb="$(awk '/MemTotal:/ { printf "%d", $2 / 1024 }' /proc/meminfo 2>/dev/null || echo 24576)"
	if ((total_ram_mb >= 16000)); then
		swap_gib="${CIV13_SWAP_GIB:-8}"
	else
		swap_gib="${CIV13_SWAP_GIB:-2}"
	fi

	log "Configuring zram (zstd, 50% RAM cap) + ${swap_gib} GiB /swapfile + sysctl tuning (RAM=${total_ram_mb} MiB)"
	run_cmd apt-get install -y -qq systemd-zram-generator zstd

	if ((!DRY_RUN)); then
		mkdir -p /etc/systemd/zram-generator.conf.d
		cat >/etc/systemd/zram-generator.conf.d/civ13.conf <<'EOF'
[zram0]
zram-size = ram / 2
compression-algorithm = zstd
swap-priority = 100
fs-type = swap
EOF
		systemctl daemon-reload || true
		systemctl start systemd-zram-setup@zram0.service || true

		if [[ ! -f /swapfile ]]; then
			fallocate -l "${swap_gib}G" /swapfile || dd if=/dev/zero of=/swapfile bs=1M count="$((swap_gib * 1024))" status=none
			chmod 0600 /swapfile
			mkswap /swapfile >/dev/null
		fi
		if ! swapon --show=NAME --noheadings | grep -qx '/swapfile'; then
			swapon -p 10 /swapfile || true
		fi
		if ! grep -q '^/swapfile ' /etc/fstab; then
			echo '/swapfile none swap sw,pri=10 0 0' >>/etc/fstab
		fi

		cat >/etc/sysctl.d/90-civ13-free-cloud.conf <<'EOF'
# Keep idle frozen DreamDaemon pages eligible for zram compression without thrashing live worlds.
vm.swappiness = 25
vm.vfs_cache_pressure = 50
vm.page-cluster = 0
# Doorman + routing relay + 10 games TCP backlog and keepalive tuning.
net.core.somaxconn = 4096
net.ipv4.tcp_max_syn_backlog = 4096
net.ipv4.tcp_keepalive_time = 60
net.ipv4.tcp_keepalive_intvl = 15
net.ipv4.tcp_keepalive_probes = 4
EOF
		sysctl --system >/dev/null || true
	fi
}

# -- 2. Multiarch i386 Sysroot & ARM64 Transparent x86 Execution --------------

configure_apt_i386_sources_arm64() {
	log "Configuring Ubuntu 24.04 multiarch arm64 + i386 APT sources (scoping ports.ubuntu.com to arm64)"
	if ((DRY_RUN)); then
		return 0
	fi

	# Ubuntu 24.04 Noble uses DEB822 /etc/apt/sources.list.d/ubuntu.sources pointing at ports.ubuntu.com,
	# which does not carry binary-i386. Pin existing ports.ubuntu.com stanzas to arm64 before adding i386.
	if [[ -f /etc/apt/sources.list.d/ubuntu.sources ]]; then
		python3 - <<'PY'
from pathlib import Path

src = Path("/etc/apt/sources.list.d/ubuntu.sources")
text = src.read_text(encoding="utf-8")
blocks = [b for b in text.strip().split("\n\n") if b.strip()]
updated = []
for block in blocks:
    lines = block.splitlines()
    if any("ports.ubuntu.com" in line for line in lines) and not any(line.lower().startswith("architectures:") for line in lines):
        lines.append("Architectures: arm64")
    updated.append("\n".join(lines))
src.write_text("\n\n".join(updated) + "\n", encoding="utf-8")
PY
	fi

	if [[ -f /etc/apt/sources.list ]] && grep -q 'ports.ubuntu.com' /etc/apt/sources.list; then
		sed -i -E 's|^deb(\s+)(http://ports\.ubuntu\.com)|deb [arch=arm64]\1\2|g' /etc/apt/sources.list
	fi

	local codename
	codename="$(. /etc/os-release && echo "${VERSION_CODENAME:-noble}")"
	cat >/etc/apt/sources.list.d/civ13-i386-archive.list <<EOF
deb [arch=i386] http://archive.ubuntu.com/ubuntu ${codename} main universe
deb [arch=i386] http://archive.ubuntu.com/ubuntu ${codename}-updates main universe
deb [arch=i386] http://security.ubuntu.com/ubuntu ${codename}-security main universe
EOF
}

install_i386_runtime_and_translator() {
	if [[ "$HOST_ARCH" == "aarch64" ]]; then
		configure_apt_i386_sources_arm64
	fi

	run_cmd dpkg --add-architecture i386
	retry run_cmd apt-get update -qq

	local common_pkgs=(
		ca-certificates curl wget unzip xz-utils jq git make
		build-essential pkg-config sqlite3 python3 python3-venv
		zlib1g-dev
	)
	local i386_pkgs=(
		libc6:i386
		libstdc++6:i386
		libgcc-s1:i386
		zlib1g:i386
	)

	run_cmd apt-get install -y -qq "${common_pkgs[@]}" "${i386_pkgs[@]}"
	# Ubuntu 24.04 t64 transition packages with fallback names.
	run_cmd apt-get install -y -qq libcurl4t64:i386 libssl3t64:i386 || \
		run_cmd apt-get install -y -qq libcurl4:i386 libssl3:i386

	if [[ "$HOST_ARCH" == "x86_64" ]]; then
		run_cmd apt-get install -y -qq gcc-multilib libc6-i386 lib32z1
		ACTIVE_X86_INTERPRETER=""
		log "x86_64 host detected: 32-bit i386 BYOND binaries run directly on hardware IA32 compat mode"
		return 0
	fi

	# aarch64: install i686 cross-compiler for 32-bit libsavestream.so + binfmt_misc translator.
	run_cmd apt-get install -y -qq gcc-i686-linux-gnu libc6-dev-i386-cross
	# Always install qemu-user-static + binfmt-support as baseline / fallback binfmt_misc provider.
	run_cmd apt-get install -y -qq qemu-user-static binfmt-support

	if ((!DRY_RUN)); then
		mkdir -p /etc/qemu-binfmt
		if [[ ! -e /etc/qemu-binfmt/i386 ]]; then
			ln -s / /etc/qemu-binfmt/i386
		fi
		systemctl restart systemd-binfmt.service || true
	fi

	local requested="$CIV13_X86_RUNTIME"
	if [[ "$PAGE_SIZE" != "4096" && ( "$requested" == "fex" || "$requested" == "box86" ) ]]; then
		log "WARNING: kernel page size is ${PAGE_SIZE} (not 4096); falling back from ${requested} to qemu-i386-static"
		requested="qemu"
	fi

	ACTIVE_X86_INTERPRETER="/usr/bin/qemu-i386-static"

	if [[ "$requested" == "fex" || "$requested" == "auto" ]]; then
		if command -v FEXInterpreter >/dev/null 2>&1; then
			ACTIVE_X86_INTERPRETER="$(command -v FEXInterpreter)"
		elif [[ "$requested" == "fex" && "$PAGE_SIZE" == "4096" ]]; then
			run_cmd apt-get install -y -qq software-properties-common
			if ((DRY_RUN)); then
				run_cmd add-apt-repository -y ppa:fex-emu/fex
				run_cmd apt-get update -qq
				run_cmd apt-get install -y -qq fex-emu-armv8.2
				ACTIVE_X86_INTERPRETER="/usr/bin/FEXInterpreter"
			elif run_cmd add-apt-repository -y ppa:fex-emu/fex && retry run_cmd apt-get update -qq && run_cmd apt-get install -y -qq fex-emu-armv8.2; then
				ACTIVE_X86_INTERPRETER="$(command -v FEXInterpreter)"
			fi
		fi
	fi

	if [[ "$ACTIVE_X86_INTERPRETER" == "/usr/bin/qemu-i386-static" && ( "$requested" == "box86" || "$requested" == "auto" ) && "$PAGE_SIZE" == "4096" ]]; then
		if command -v box86 >/dev/null 2>&1; then
			ACTIVE_X86_INTERPRETER="$(command -v box86)"
		elif [[ "$requested" == "box86" ]]; then
			if ((!DRY_RUN)); then
				curl -fsSL https://ryanfortner.github.io/box86-debs/KEY.gpg | gpg --dearmor --yes -o /usr/share/keyrings/box86-archive-keyring.gpg
				echo "deb [arch=arm64 signed-by=/usr/share/keyrings/box86-archive-keyring.gpg] https://ryanfortner.github.io/box86-debs/debian ./" >/etc/apt/sources.list.d/box86.list
				retry apt-get update -qq
				if apt-get install -y -qq box86-generic-arm:arm64 || apt-get install -y -qq box86-generic-arm; then
					ACTIVE_X86_INTERPRETER="$(command -v box86)"
				fi
			else
				log "[dry-run] install box86-generic-arm from ryanfortner box86-debs"
				ACTIVE_X86_INTERPRETER="/usr/local/bin/box86"
			fi
		fi
	fi

	log "Selected aarch64 32-bit x86 runtime interpreter: ${ACTIVE_X86_INTERPRETER}"
}

# -- 3. Native 64-Bit Runtimes: Node 22 LTS, .NET 8 SDK, and cloudflared ------

install_native_64bit_runtimes() {
	log "Ensuring native ${DEB_ARCH} Node.js 22 LTS, .NET 8 SDK, and cloudflared"

	# Node.js 22 LTS (native arm64 or amd64)
	local need_node=1
	if command -v node >/dev/null 2>&1; then
		local major
		major="$(node -p 'process.versions.node.split(".")[0]' 2>/dev/null || echo 0)"
		if ((major >= 22)); then
			need_node=0
		fi
	fi
	if ((need_node)); then
		if ((DRY_RUN)); then
			log "[dry-run] install Node.js 22 LTS (${DEB_ARCH}) via NodeSource"
		else
			mkdir -p /etc/apt/keyrings
			curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key | gpg --dearmor --yes -o /etc/apt/keyrings/nodesource.gpg
			echo "deb [arch=${DEB_ARCH} signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_22.x nodistro main" >/etc/apt/sources.list.d/nodesource.list
			retry apt-get update -qq
			apt-get install -y -qq nodejs
		fi
	fi

	# .NET 8 SDK (native arm64 and amd64 are built into Ubuntu 24.04 Noble official repositories!)
	if ! command -v dotnet >/dev/null 2>&1; then
		DOTNET_CLI_TELEMETRY_OPTOUT=1 run_cmd apt-get install -y -qq dotnet-sdk-8.0
	fi

	# cloudflared (native arm64 or amd64)
	if ! command -v cloudflared >/dev/null 2>&1; then
		if ((DRY_RUN)); then
			log "[dry-run] install cloudflared (${DEB_ARCH}) from pkg.cloudflare.com"
		else
			mkdir -p /usr/share/keyrings
			curl -fsSL https://pkg.cloudflare.com/cloudflare-main.gpg -o /usr/share/keyrings/cloudflare-main.gpg
			local codename
			codename="$(. /etc/os-release && echo "${VERSION_CODENAME:-noble}")"
			echo "deb [arch=${DEB_ARCH} signed-by=/usr/share/keyrings/cloudflare-main.gpg] https://pkg.cloudflare.com/cloudflared ${codename} main" >/etc/apt/sources.list.d/cloudflared.list
			retry apt-get update -qq
			apt-get install -y -qq cloudflared
		fi
	fi
}

# -- 4. Service User, Directory Layout & Git Repositories ---------------------

prepare_user_and_repositories() {
	log "Preparing user ${CIV13_USER}, directories under ${CIV13_BASE}, and source checkouts"
	if ((!DRY_RUN)); then
		if ! id -u "$CIV13_USER" >/dev/null 2>&1; then
			useradd --system --create-home --home-dir "/home/${CIV13_USER}" --shell /bin/bash "$CIV13_USER"
		fi
		mkdir -p \
			"${CIV13_BASE}/src" \
			"${CIV13_BASE}/groups/overlay/shared/config" \
			"${CIV13_BASE}/data/unloaded-store" \
			"${CIV13_BASE}/assets-out/civ13" \
			"${CIV13_BASE}/assets-out/ps13" \
			"${CIV13_BASE}/assets-out/kepler" \
			"${CIV13_OPT}/byond" \
			"${CIV13_OPT}/byond/wrapper" \
			"${CIV13_OPT}/x86-runtime" \
			"${CIV13_OPT}/lib32" \
			"${CIV13_OPT}/bsm" \
			"${CIV13_ETC}/cloudflared" \
			"/home/${CIV13_USER}/.byond/bin"
		chown -R "${CIV13_USER}:${CIV13_USER}" "${CIV13_BASE}" "/home/${CIV13_USER}/.byond"
		chown root:"${CIV13_USER}" "${CIV13_ETC}" "${CIV13_ETC}/cloudflared"
		chmod 0750 "${CIV13_ETC}" "${CIV13_ETC}/cloudflared"
	else
		log "[dry-run] create ${CIV13_USER}, ${CIV13_BASE}/{src,groups,data,assets-out}, ${CIV13_OPT}, ${CIV13_ETC}"
	fi

	clone_or_init_repo() {
		local url="$1" dest="$2" branch="${3:-}"
		if ((DRY_RUN)); then
			log "[dry-run] clone/update ${url} -> ${dest}"
			return 0
		fi
		if [[ ! -d "${dest}/.git" ]]; then
			if [[ -n "$branch" ]]; then
				retry sudo -u "$CIV13_USER" git clone --recurse-submodules --branch "$branch" "$url" "$dest"
			else
				retry sudo -u "$CIV13_USER" git clone --recurse-submodules "$url" "$dest"
			fi
		else
			retry sudo -u "$CIV13_USER" git -C "$dest" submodule update --init --recursive
		fi
	}

	clone_or_init_repo "$CIV13_REPO_URL" "${CIV13_BASE}/src/Civ13" "$CIV13_REPO_BRANCH"
	if [[ "$CIV13_HOST_ROLE" == "primary" ]]; then
		clone_or_init_repo "$PS13_REPO_URL" "${CIV13_BASE}/src/Pocket-Stronghold-13"
		clone_or_init_repo "$KEPLER_REPO_URL" "${CIV13_BASE}/src/Kepler-Station-13"
		clone_or_init_repo "$DEVTOOLS_REPO_URL" "${CIV13_BASE}/src/byond-devtools"
	fi
	clone_or_init_repo "$BSM_REPO_URL" "${CIV13_BASE}/src/byond-server-manager"
}

# -- 5. Pinned BYOND 516 + 32-bit Native Shims + 64-bit Helpers ---------------

install_byond_and_shims() {
	local civ13_checkout="${CIV13_BASE}/src/Civ13"
	if [[ ! -f "${civ13_checkout}/tools/byond/version.json" && -f "${REPO_HINT}/tools/byond/version.json" ]]; then
		civ13_checkout="$REPO_HINT"
	fi

	local byond_ver byond_url byond_mirror byond_sha
	read -r byond_ver byond_mirror byond_url byond_sha < <(
		python3 - "${civ13_checkout}/tools/byond/version.json" <<'PY'
import json, sys
pin = json.loads(open(sys.argv[1], encoding="utf-8").read())
linux = pin["linux"]
print(pin["version"], linux.get("communityMirrorUrl") or linux["url"], linux["url"], linux["sha256"])
PY
	)

	log "Installing pinned BYOND ${byond_ver} (sha256=${byond_sha:0:16}...) into ${CIV13_OPT}/byond"
	if ((!DRY_RUN)); then
		local stamp="${CIV13_OPT}/byond/.installed-version"
		local current_ver=""
		if [[ -f "$stamp" ]]; then
			current_ver="$(cat "$stamp" 2>/dev/null || true)"
		fi
		if [[ "$current_ver" != "$byond_ver" || ! -x "${CIV13_OPT}/byond/bin/DreamDaemon" ]]; then
			local tmpdir
			tmpdir="$(mktemp -d)"
			if ! retry curl -fsSL --connect-timeout 15 --max-time 90 "$byond_mirror" -o "${tmpdir}/byond.zip"; then
				retry curl -fsSL --connect-timeout 15 --max-time 90 "$byond_url" -o "${tmpdir}/byond.zip"
			fi
			echo "${byond_sha}  ${tmpdir}/byond.zip" | sha256sum -c -
			rm -rf "${CIV13_OPT}/byond/raw"
			mkdir -p "${CIV13_OPT}/byond/raw"
			unzip -q "${tmpdir}/byond.zip" -d "${CIV13_OPT}/byond/raw"
			(cd "${CIV13_OPT}/byond/raw/byond" && make here >/dev/null)
			ln -sfn "${CIV13_OPT}/byond/raw/byond/bin" "${CIV13_OPT}/byond/bin"
			rm -f "${CIV13_OPT}/byond"/.installed-*
			printf '%s\n' "$byond_ver" >"$stamp"
			rm -rf "$tmpdir"
		fi
	fi

	# Install pinned 32-bit i386 librust_g.so
	local rustg_repo rustg_ver rustg_sha
	read -r rustg_repo rustg_ver rustg_sha < <(
		python3 - "${civ13_checkout}/tools/rust_g/version.json" <<'PY'
import json, sys
pin = json.loads(open(sys.argv[1], encoding="utf-8").read())
print(pin["repository"], pin["version"], pin["sha256"]["librust_g.so"])
PY
	)
	local rustg_url="https://github.com/${rustg_repo}/releases/download/${rustg_ver}/librust_g.so"
	log "Installing pinned 32-bit i386 librust_g.so ${rustg_ver}"
	if ((!DRY_RUN)); then
		local rg_dest="${CIV13_OPT}/lib32/librust_g.so"
		if [[ ! -f "$rg_dest" ]] || ! echo "${rustg_sha}  ${rg_dest}" | sha256sum -c - >/dev/null 2>&1; then
			retry curl -fsSL --connect-timeout 15 --max-time 90 "$rustg_url" -o "${rg_dest}.tmp"
			echo "${rustg_sha}  ${rg_dest}.tmp" | sha256sum -c -
			chmod 0755 "${rg_dest}.tmp"
			mv -f "${rg_dest}.tmp" "$rg_dest"
		fi
		install -m 0755 "$rg_dest" "/home/${CIV13_USER}/.byond/bin/librust_g.so"
		chown "${CIV13_USER}:${CIV13_USER}" "/home/${CIV13_USER}/.byond/bin/librust_g.so"
	fi

	# Install pinned 32-bit i386 libdflib.so for Pocket Stronghold 13 (parsed purely as data, never eval'd)
	local ps13_deps="${CIV13_BASE}/src/Pocket-Stronghold-13/dependencies.sh"
	local dflib_ver="0.1"
	local dflib_sha="0c2c1cb4909ebedbf2e19ad967b280d50c110f15233067ee6dfcf54ac71c9de7"
	if ((!DRY_RUN)) && [[ -f "$ps13_deps" ]]; then
		local parsed_ver="" parsed_sha="" line raw_val
		while IFS= read -r line || [[ -n "$line" ]]; do
			line="${line%%#*}"
			line="${line#"${line%%[![:space:]]*}"}"
			line="${line%"${line##*[![:space:]]}"}"
			if [[ "$line" == "export DFLIB_VERSION="* ]]; then
				raw_val="${line#export DFLIB_VERSION=}"
				raw_val="${raw_val%\"}"
				raw_val="${raw_val#\"}"
				raw_val="${raw_val%\'}"
				raw_val="${raw_val#\'}"
				parsed_ver="$raw_val"
			elif [[ "$line" == "export DFLIB_SHA256="* ]]; then
				raw_val="${line#export DFLIB_SHA256=}"
				raw_val="${raw_val%\"}"
				raw_val="${raw_val#\"}"
				raw_val="${raw_val%\'}"
				raw_val="${raw_val#\'}"
				parsed_sha="$raw_val"
			fi
		done <"$ps13_deps"
		if [[ -n "$parsed_ver" ]]; then
			if [[ ! "$parsed_ver" =~ ^[0-9A-Za-z._-]+$ ]] || [[ "$parsed_ver" == *".."* ]]; then
				echo "ERROR: refusing unsafe DFLIB_VERSION '${parsed_ver}' in ${ps13_deps}" >&2
				exit 1
			fi
			dflib_ver="$parsed_ver"
		fi
		if [[ -n "$parsed_sha" ]]; then
			if [[ ! "$parsed_sha" =~ ^[0-9a-f]{64}$ ]]; then
				echo "ERROR: refusing invalid DFLIB_SHA256 '${parsed_sha}' in ${ps13_deps}" >&2
				exit 1
			fi
			dflib_sha="$parsed_sha"
		fi
	fi
	local dflib_url="https://github.com/Dwarf-Fortress-13/DFLib/releases/download/${dflib_ver}/libdflib.so"
	log "Installing pinned 32-bit i386 libdflib.so ${dflib_ver}"
	if ((!DRY_RUN)); then
		local df_dest="${CIV13_OPT}/lib32/libdflib.so"
		if [[ ! -f "$df_dest" ]] || ! echo "${dflib_sha}  ${df_dest}" | sha256sum -c - >/dev/null 2>&1; then
			retry curl -fsSL --connect-timeout 15 --max-time 90 "$dflib_url" -o "${df_dest}.tmp"
			echo "${dflib_sha}  ${df_dest}.tmp" | sha256sum -c -
			chmod 0755 "${df_dest}.tmp"
			mv -f "${df_dest}.tmp" "$df_dest"
		fi
		install -m 0755 "$df_dest" "/home/${CIV13_USER}/.byond/bin/libdflib.so"
		chown "${CIV13_USER}:${CIV13_USER}" "/home/${CIV13_USER}/.byond/bin/libdflib.so"
	fi

	# Build 32-bit i386 libsavestream.so + NATIVE 64-bit savestream_helper!
	local ss_src="${civ13_checkout}/core/tools/savestream/src"
	log "Building 32-bit i386 libsavestream.so + native 64-bit (${HOST_ARCH}) savestream_helper"
	if ((DRY_RUN)); then
		if [[ "$HOST_ARCH" == "aarch64" ]]; then
			log "[dry-run] i686-linux-gnu-gcc -O2 -std=c99 -shared -fPIC -o ${CIV13_OPT}/lib32/libsavestream.so ${ss_src}/savestream_shim.c -ldl -pthread"
		else
			log "[dry-run] gcc -m32 -O2 -std=c99 -shared -fPIC -o ${CIV13_OPT}/lib32/libsavestream.so ${ss_src}/savestream_shim.c -ldl -pthread"
		fi
		log "[dry-run] gcc -O2 -std=c99 -o ${CIV13_OPT}/lib32/savestream_helper ${ss_src}/savestream_helper.c -lm"
	elif [[ -d "$ss_src" ]]; then
		local cflags=(-O2 -Wall -Wextra -std=c99 -D_DEFAULT_SOURCE -D_GNU_SOURCE)
		if [[ "$HOST_ARCH" == "aarch64" ]]; then
			i686-linux-gnu-gcc "${cflags[@]}" -shared -fPIC -fvisibility=hidden \
				-o "${CIV13_OPT}/lib32/libsavestream.so" "${ss_src}/savestream_shim.c" -ldl -pthread
		else
			gcc "${cflags[@]}" -m32 -shared -fPIC -fvisibility=hidden \
				-o "${CIV13_OPT}/lib32/libsavestream.so" "${ss_src}/savestream_shim.c" -ldl -pthread
		fi
		gcc "${cflags[@]}" -o "${CIV13_OPT}/lib32/savestream_helper" "${ss_src}/savestream_helper.c" -lm
		chmod 0755 "${CIV13_OPT}/lib32/libsavestream.so" "${CIV13_OPT}/lib32/savestream_helper"

		# Place into shared group overlay so shard_group.py distributes both beside every region.dmb!
		install -m 0755 "${CIV13_OPT}/lib32/libsavestream.so" "${CIV13_BASE}/groups/overlay/shared/libsavestream.so"
		install -m 0755 "${CIV13_OPT}/lib32/savestream_helper" "${CIV13_BASE}/groups/overlay/shared/savestream_helper"
		chown "${CIV13_USER}:${CIV13_USER}" \
			"${CIV13_BASE}/groups/overlay/shared/libsavestream.so" \
			"${CIV13_BASE}/groups/overlay/shared/savestream_helper"
	fi

	# Install deterministic DreamDaemon / DreamMaker wrappers that preserve LD_LIBRARY_PATH
	# AND ensure /proc/<pid>/exe basename matches 'DreamDaemon' for process_safety.py on aarch64!
	if ((!DRY_RUN)); then
		if [[ "$HOST_ARCH" == "aarch64" ]]; then
			install -m 0755 "$ACTIVE_X86_INTERPRETER" "${CIV13_OPT}/x86-runtime/DreamDaemon"
			install -m 0755 "$ACTIVE_X86_INTERPRETER" "${CIV13_OPT}/x86-runtime/DreamMaker"
			cat >"${CIV13_OPT}/byond/wrapper/DreamDaemon" <<EOF
#!/usr/bin/env bash
export LD_LIBRARY_PATH="${CIV13_OPT}/byond/bin:${CIV13_OPT}/lib32:\${HOME:-/home/${CIV13_USER}}/.byond/bin:\${LD_LIBRARY_PATH:-}"
exec "${CIV13_OPT}/x86-runtime/DreamDaemon" "${CIV13_OPT}/byond/bin/DreamDaemon" "\$@"
EOF
			cat >"${CIV13_OPT}/byond/wrapper/DreamMaker" <<EOF
#!/usr/bin/env bash
export LD_LIBRARY_PATH="${CIV13_OPT}/byond/bin:${CIV13_OPT}/lib32:\${HOME:-/home/${CIV13_USER}}/.byond/bin:\${LD_LIBRARY_PATH:-}"
exec "${CIV13_OPT}/x86-runtime/DreamMaker" "${CIV13_OPT}/byond/bin/DreamMaker" "\$@"
EOF
		else
			cat >"${CIV13_OPT}/byond/wrapper/DreamDaemon" <<EOF
#!/usr/bin/env bash
export LD_LIBRARY_PATH="${CIV13_OPT}/byond/bin:${CIV13_OPT}/lib32:\${HOME:-/home/${CIV13_USER}}/.byond/bin:\${LD_LIBRARY_PATH:-}"
exec "${CIV13_OPT}/byond/bin/DreamDaemon" "\$@"
EOF
			cat >"${CIV13_OPT}/byond/wrapper/DreamMaker" <<EOF
#!/usr/bin/env bash
export LD_LIBRARY_PATH="${CIV13_OPT}/byond/bin:${CIV13_OPT}/lib32:\${HOME:-/home/${CIV13_USER}}/.byond/bin:\${LD_LIBRARY_PATH:-}"
exec "${CIV13_OPT}/byond/bin/DreamMaker" "\$@"
EOF
		fi
		chmod 0755 "${CIV13_OPT}/byond/wrapper/DreamDaemon" "${CIV13_OPT}/byond/wrapper/DreamMaker"
	fi
}

# -- 6. Build Headless .NET 8 BSM Manager.Cli ---------------------------------

build_bsm_manager_cli() {
	local bsm_proj="${CIV13_BASE}/src/byond-server-manager/tools/server-management/Manager.Cli/Manager.Cli.csproj"
	log "Publishing headless .NET 8 BSM Manager.Cli (-r ${DOTNET_RID}) -> ${CIV13_OPT}/bsm"
	if ((DRY_RUN)); then
		log "[dry-run] dotnet publish ${bsm_proj} -c Release -r ${DOTNET_RID} --self-contained false -o ${CIV13_OPT}/bsm"
		return 0
	fi
	if [[ -f "$bsm_proj" ]]; then
		DOTNET_CLI_TELEMETRY_OPTOUT=1 \
		DOTNET_GENERATE_ASPNET_CERTIFICATE=false \
		DOTNET_CLI_WORKLOAD_UPDATE_NOTIFY_DISABLE=true \
			dotnet publish "$bsm_proj" -c Release -r "$DOTNET_RID" --self-contained false -o "${CIV13_OPT}/bsm"
		chmod 0755 "${CIV13_OPT}/bsm/Manager.Cli"
	else
		log "NOTE: ${bsm_proj} not yet present in checkout; civ13-bsm-manager.service will start once Manager.Cli is published"
	fi
}

# -- 7. OCI Host Netfilter Firewall (BYOND TCP Only, Zero HTTP/WS Public) -----

configure_host_firewall() {
	log "Configuring host iptables firewall: allowing ONLY BYOND TCP ports (${CIV13_BYOND_TCP_PORTS})"
	if ((DRY_RUN)); then
		return 0
	fi
	# OCI Ubuntu images include iptables rules rejecting inbound traffic past port 22.
	# Insert stateful ACCEPT rules before the OCI REJECT rule for each configured BYOND TCP port,
	# while explicitly refusing HTTP/WebSocket/internal ports (80, 443, 1731, 2021, 8787, 47302, 47310).
	if command -v iptables >/dev/null 2>&1; then
		local port
		for port in $CIV13_BYOND_TCP_PORTS; do
			case "$port" in
			80|443|1731|2021|8080|8443|8787|47302|47310|55581)
				echo "ERROR: refusing to open HTTP/WebSocket/internal port ${port} on host firewall" >&2
				exit 1
				;;
			esac
			if ! iptables -C INPUT -p tcp -m state --state NEW --dport "$port" -j ACCEPT 2>/dev/null; then
				iptables -I INPUT 5 -p tcp -m state --state NEW --dport "$port" -j ACCEPT || \
					iptables -A INPUT -p tcp -m state --state NEW --dport "$port" -j ACCEPT
			fi
		done
		if [[ -d /etc/iptables ]] && command -v iptables-save >/dev/null 2>&1; then
			iptables-save >/etc/iptables/rules.v4 || true
		fi
	fi
}

# -- 8. Secrets, Group Config Materialization & Systemd Services --------------

materialize_configs_and_systemd() {
	local tpl_dir="${CIV13_BASE}/src/Civ13/tools/free-cloud"
	if [[ ! -d "$tpl_dir" && -d "${REPO_HINT}/tools/free-cloud" ]]; then
		tpl_dir="${REPO_HINT}/tools/free-cloud"
	fi

	log "Materializing tokens, group configs, overlays, and systemd units from ${tpl_dir}"
	if ((DRY_RUN)); then
		return 0
	fi

	generate_token_if_missing() {
		local path="$1"
		if [[ ! -f "$path" ]]; then
			python3 -c 'import secrets; print(secrets.token_hex(32))' >"$path"
			chown root:"${CIV13_USER}" "$path"
			chmod 0640 "$path"
		fi
	}

	generate_token_if_missing "${CIV13_ETC}/unloaded-store.token"
	generate_token_if_missing "${CIV13_ETC}/bsm-operator.token"
	generate_token_if_missing "${CIV13_ETC}/bsm-status.token"

	rewrite_configured_paths() {
		local target_file="$1"
		python3 - "$target_file" "$CIV13_USER" "$CIV13_BASE" "$CIV13_OPT" "$CIV13_ETC" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
user, base, opt, etc = sys.argv[2:6]
text = path.read_text(encoding="utf-8")
text = (
    text.replace("/srv/civ13", base)
        .replace("/opt/civ13", opt)
        .replace("/etc/civ13", etc)
        .replace("/home/civ13", f"/home/{user}")
        .replace("User=civ13", f"User={user}")
        .replace("Group=civ13", f"Group={user}")
)
path.write_text(text, encoding="utf-8")
PY
	}

	if [[ ! -f "${CIV13_ETC}/r2.env" && -f "${tpl_dir}/configs/r2.env.example" ]]; then
		install -m 0640 -o root -g "$CIV13_USER" "${tpl_dir}/configs/r2.env.example" "${CIV13_ETC}/r2.env"
	fi
	if [[ ! -f "${CIV13_ETC}/free-cloud.env" && -f "${tpl_dir}/configs/free-cloud.env.example" ]]; then
		install -m 0640 -o root -g "$CIV13_USER" "${tpl_dir}/configs/free-cloud.env.example" "${CIV13_ETC}/free-cloud.env"
		rewrite_configured_paths "${CIV13_ETC}/free-cloud.env"
	fi
	if [[ ! -f "${CIV13_ETC}/discord-activity.json" && -f "${tpl_dir}/configs/discord-activity.json" ]]; then
		install -m 0640 -o root -g "$CIV13_USER" "${tpl_dir}/configs/discord-activity.json" "${CIV13_ETC}/discord-activity.json"
		rewrite_configured_paths "${CIV13_ETC}/discord-activity.json"
	fi
	if [[ ! -f "${CIV13_ETC}/cloudflared/config.yml" && -f "${tpl_dir}/configs/cloudflared-config.yml" ]]; then
		install -m 0640 -o root -g "$CIV13_USER" "${tpl_dir}/configs/cloudflared-config.yml" "${CIV13_ETC}/cloudflared/config.yml"
		rewrite_configured_paths "${CIV13_ETC}/cloudflared/config.yml"
	fi

	# Copy group JSON templates if absent, substituting branch, paths, public_host, and optional CDN base URL.
	local game_json
	for game_json in earth tdm pocket-stronghold fortress hotel deep-crew sol-zero outbreak station kepler-station; do
		local src_cfg="${tpl_dir}/configs/${game_json}.json"
		local dst_cfg="${CIV13_BASE}/groups/${game_json}.json"
		if [[ -f "$src_cfg" && ! -f "$dst_cfg" ]]; then
			python3 - "$src_cfg" "$dst_cfg" "$CIV13_PUBLIC_HOST" "$CIV13_ASSET_CDN_BASE_URL" "$CIV13_ENABLE_ALL_GAMES" "$CIV13_REPO_BRANCH" "$CIV13_BASE" "$CIV13_OPT" "$CIV13_ETC" <<'PY'
import json, sys
from pathlib import Path

src, dst, pub_host, cdn_base, enable_all, civ13_branch, base_dir, opt_dir, etc_dir = sys.argv[1:10]
raw_text = (
    Path(src).read_text(encoding="utf-8")
    .replace("/srv/civ13", base_dir)
    .replace("/opt/civ13", opt_dir)
    .replace("/etc/civ13", etc_dir)
)
cfg = json.loads(raw_text)
if pub_host:
    cfg["public_host"] = pub_host
clean_branch = civ13_branch.strip()
if clean_branch and cfg.get("game", "civ13") == "civ13":
    remote = cfg.get("fetch") or "origin"
    cfg["revision"] = clean_branch if clean_branch.startswith(f"{remote}/") else f"{remote}/{clean_branch}"
cdn_base = cdn_base.strip().rstrip("/")
if cdn_base:
    game = cfg.get("game", "civ13")
    slug = "ps13" if game == "ps13" else ("kepler" if game == "kepler" else "civ13")
    cfg["asset_pack_base_url"] = f"{cdn_base}/{slug}"
else:
    cfg.pop("asset_pack_base_url", None)
    if isinstance(cfg.get("asset_pack_r2"), dict):
        cfg["asset_pack_r2"]["enabled"] = False
if Path(dst).name == "earth.json" and enable_all != "1":
    cfg["also_serve"] = []
Path(dst).write_text(json.dumps(cfg, indent=2) + "\n", encoding="utf-8")
PY
			chown "${CIV13_USER}:${CIV13_USER}" "$dst_cfg"
			chmod 0644 "$dst_cfg"
		fi
	done

	# Create every group and region overlay folder referenced by all 10 game configs,
	# and render overlay config.local.txt files with CIV13_ASSET_CDN_BASE_URL substituted
	# (or commented out when CIV13_ASSET_CDN_BASE_URL is unset so assets.example.com never leaks).
	mkdir -p \
		"${CIV13_BASE}/groups/overlay/shared/config" \
		"${CIV13_BASE}/groups/overlay/tdm/config" \
		"${CIV13_BASE}/groups/overlay/pocket-stronghold/config" \
		"${CIV13_BASE}/groups/overlay/fortress/config" \
		"${CIV13_BASE}/groups/overlay/hotel/config" \
		"${CIV13_BASE}/groups/overlay/deep-crew/config" \
		"${CIV13_BASE}/groups/overlay/sol-zero/config" \
		"${CIV13_BASE}/groups/overlay/outbreak/config" \
		"${CIV13_BASE}/groups/overlay/station/config" \
		"${CIV13_BASE}/groups/overlay/kepler-station/config"

	render_overlay_config() {
		local src_tpl="$1" dst_file="$2" slug="$3"
		if [[ -f "$dst_file" ]]; then
			return 0
		fi
		python3 - "$src_tpl" "$dst_file" "$CIV13_ASSET_CDN_BASE_URL" "$slug" <<'PY'
import re, sys
from pathlib import Path

src_tpl, dst_file, cdn_base, slug = sys.argv[1:5]
cdn_base = cdn_base.strip().rstrip("/")
out_lines = []
for line in Path(src_tpl).read_text(encoding="utf-8").splitlines():
    if re.match(r"^ASSET_CDN_BASE_URL\s+", line):
        if cdn_base:
            out_lines.append(f"ASSET_CDN_BASE_URL {cdn_base}/{slug}")
        else:
            out_lines.append(f"#ASSET_CDN_BASE_URL https://assets.example.com/{slug}")
    elif not cdn_base and re.match(r"^ASSET_UI_MODE\s+webroot\b", line):
        out_lines.append("#ASSET_UI_MODE webroot")
    else:
        out_lines.append(line)
Path(dst_file).write_text("\n".join(out_lines) + "\n", encoding="utf-8")
PY
	}

	render_overlay_config \
		"${tpl_dir}/configs/overlay-civ13-config.local.txt" \
		"${CIV13_BASE}/groups/overlay/shared/config/config.local.txt" \
		"civ13"
	for ps_game in pocket-stronghold fortress; do
		render_overlay_config \
			"${tpl_dir}/configs/overlay-ps13-config.local.txt" \
			"${CIV13_BASE}/groups/overlay/${ps_game}/config/config.local.txt" \
			"ps13"
	done
	render_overlay_config \
		"${tpl_dir}/configs/overlay-kepler-config.local.txt" \
		"${CIV13_BASE}/groups/overlay/kepler-station/config/config.local.txt" \
		"kepler"

	# Seed per-companion Civ13 SERVER_NAME overlays if absent (distinct (OCI Cloud) titles so side-by-side hosts never impersonate live Aurora/civ13.com).
	local civ_comp server_title
	for civ_comp in \
		"tdm:Civilization 13 (OCI Cloud) - TDM Barracks" \
		"hotel:Civilization 13 (OCI Cloud) - Hotel Delphine" \
		"deep-crew:Civilization 13 (OCI Cloud) - Deep Crew" \
		"sol-zero:Civilization 13 (OCI Cloud) - Sol Zero" \
		"outbreak:Civilization 13 (OCI Cloud) - Outbreak" \
		"station:Civilization 13 (OCI Cloud) - Extended Station"; do
		local comp_id="${civ_comp%%:*}"
		server_title="${civ_comp#*:}"
		local comp_local="${CIV13_BASE}/groups/overlay/${comp_id}/config/config.local.txt"
		if [[ ! -f "$comp_local" ]]; then
			printf 'SERVER_NAME %s\n' "$server_title" >"$comp_local"
		fi
	done
	chown -R "${CIV13_USER}:${CIV13_USER}" "${CIV13_BASE}/groups/overlay"

	# Install systemd units (rendering configured account and path overrides consistently)
	local unit
	for unit in civ13-unloaded-store.service civ13-host.service civ13-bsm-manager.service cloudflared-civ13.service; do
		if [[ -f "${tpl_dir}/systemd/${unit}" ]]; then
			install -m 0644 "${tpl_dir}/systemd/${unit}" "/etc/systemd/system/${unit}"
			rewrite_configured_paths "/etc/systemd/system/${unit}"
		fi
	done
	systemctl daemon-reload

	if ((!SKIP_SYSTEMD)); then
		systemctl enable --now civ13-unloaded-store.service
		systemctl enable civ13-host.service
		if [[ -x "${CIV13_OPT}/bsm/Manager.Cli" ]]; then
			systemctl enable civ13-bsm-manager.service
		fi
		if [[ -f "${CIV13_ETC}/cloudflared/credentials.json" ]] || grep -qE '^tunnel:\s*[0-9a-f-]{36}' "${CIV13_ETC}/cloudflared/config.yml" 2>/dev/null; then
			systemctl enable --now cloudflared-civ13.service || true
		fi
	fi
}

# -- 9. Post-Bootstrap Smoke Verification -------------------------------------

verify_installation() {
	log "Running post-bootstrap verification checks"
	if ((DRY_RUN)); then
		log "[dry-run] verify DreamMaker, DreamDaemon, libsavestream.so (i386), savestream_helper (${HOST_ARCH}), node, dotnet, cloudflared"
		return 0
	fi

	local dm="${CIV13_OPT}/byond/wrapper/DreamMaker"
	local dd="${CIV13_OPT}/byond/wrapper/DreamDaemon"
	local ss_so="${CIV13_OPT}/lib32/libsavestream.so"
	local ss_helper="${CIV13_OPT}/lib32/savestream_helper"

	for required_bin in "$dm" "$dd" "$ss_so" "$ss_helper"; do
		if [[ ! -x "$required_bin" ]]; then
			echo "ERROR: missing executable ${required_bin}" >&2
			exit 1
		fi
	done

	file "$ss_so" | grep -q 'ELF 32-bit LSB shared object, Intel 80386'
	if [[ "$HOST_ARCH" == "aarch64" ]]; then
		file "$ss_helper" | grep -q 'ELF 64-bit LSB.*ARM aarch64'
	else
		file "$ss_helper" | grep -q 'ELF 64-bit LSB.*x86-64'
	fi

	# Verify DreamMaker + DreamDaemon boot civ13-core cleanly in an isolated /tmp workdir.
	local core_dir="${CIV13_BASE}/src/Civ13/core"
	if [[ -f "${core_dir}/core.dme" ]]; then
		local smoke_tmp
		smoke_tmp="$(mktemp -d)"
		tar -C "$core_dir" --exclude='.git' -cf - . | tar -C "$smoke_tmp" -xf -
		(
			cd "$smoke_tmp"
			"$dm" -max_errors 0 core.dme | tee "${smoke_tmp}/compile.log"
			grep -qE '0 errors, 0 warnings' "${smoke_tmp}/compile.log"
			python3 tools/ci/smoke.py --byond-bin "${CIV13_OPT}/byond/wrapper"
		)
		rm -rf "$smoke_tmp"
	fi

	log "Verification PASSED on ${HOST_ARCH}"
}

main() {
	require_root
	if ((VERIFY_ONLY)); then
		verify_installation
		return 0
	fi
	configure_memory_and_swap
	install_i386_runtime_and_translator
	install_native_64bit_runtimes
	prepare_user_and_repositories
	install_byond_and_shims
	build_bsm_manager_cli
	configure_host_firewall
	materialize_configs_and_systemd
	verify_installation
	log "Bootstrap complete. Next: run 'sudo -u ${CIV13_USER} python3 ${CIV13_BASE}/src/Civ13/scripts/shard-group/shard_group.py --config ${CIV13_BASE}/groups/earth.json setup' and 'sudo systemctl start civ13-host.service civ13-bsm-manager.service'."
}

main "$@"
