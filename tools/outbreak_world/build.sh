#!/usr/bin/env bash
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
SRC="$HERE/src"
SAP_DIR="$HERE/sapphire"
OUT="$HERE/bin/linux"
mkdir -p "$OUT"

SAPPHIRE_ROOT="${SAPPHIRE_ROOT:-/mnt/d/GitHub/sapphire}"
SAPPHIRE="${SAPPHIRE:-$SAPPHIRE_ROOT/bootstrap/sapphire-sysv_x64}"
SAPPHIRE_STD="${SAPPHIRE_STD:-$SAPPHIRE_ROOT/std}"
BYOND_API_DIR="${BYOND_API_DIR:-/root/byond-516.1694/byond/byondapi}"
BYOND_BIN_DIR="${BYOND_BIN_DIR:-/root/byond-516.1694/byond/bin}"

echo "=== 1. Sapphire contract verification & ELF object emission (sysv_x64 + sysv_x86) ==="
"$SAPPHIRE" check --emit obj --target sysv_x64 --contracts --lint --fmt --pin-safe --std "$SAPPHIRE_STD" "$SAP_DIR/world_store.asm"
"$SAPPHIRE" build --emit obj --target sysv_x64 --std "$SAPPHIRE_STD" "$SAP_DIR/world_store.asm" -o "$OUT/world_store_x64.o"
"$SAPPHIRE" check --emit obj --target sysv_x86 --contracts --lint --fmt --pin-safe --std "$SAPPHIRE_STD" "$SAP_DIR/shim_proc.asm"
"$SAPPHIRE" build --emit obj --target sysv_x86 --std "$SAPPHIRE_STD" "$SAP_DIR/shim_proc.asm" -o "$OUT/shim_proc_x86.o"

echo "=== 2. Building 64-bit outbreak_world (gcc x86_64 + Sapphire ELF64) ==="
gcc -std=c11 -O2 -Wall -Wextra -I"$SRC" "$SRC/outbreak_world_main.c" "$OUT/world_store_x64.o" -lm -o "$OUT/outbreak_world"

echo "=== 3. Building 32-bit liboutbreak_shim.so (gcc -m32 + Sapphire ELF32 PIC + libbyond.so) ==="
if gcc -m32 -x c /dev/null -c -o /dev/null 2>/dev/null; then
	gcc -m32 -std=c11 -O2 -Wall -Wextra -fPIC -shared -I"$SRC" \
		"$SRC/outbreak_shim.c" "$OUT/shim_proc_x86.o" \
		-L"$BYOND_BIN_DIR" -Wl,-rpath,'$ORIGIN' -lbyond \
		-o "$OUT/liboutbreak_shim.so"
	gcc -m32 -std=c11 -O2 -Wall -Wextra -DOW_SHIM_OFFLINE_TEST -I"$SRC" \
		"$SRC/outbreak_shim.c" "$OUT/shim_proc_x86.o" \
		-o "$OUT/test_outbreak_shim_x86"
else
	echo "NOTE: gcc -m32 multilib headers unavailable; skipping 32-bit Linux .so build"
fi

if [ "${SKIP_SELF_TEST:-0}" != "1" ]; then
	echo "=== 4. Running Linux 64-bit sidecar (+ 32-bit shim if built) offline verification ==="
	TMP="$(mktemp -d)"
	trap 'rm -rf "$TMP"' EXIT
	"$OUT/outbreak_world" --self-test "$TMP"
	if [ -x "$OUT/test_outbreak_shim_x86" ]; then
		"$OUT/test_outbreak_shim_x86" "$OUT/outbreak_world" "$TMP" "$TMP/knox_demo.spk"
	fi
fi

echo "Built Linux artifacts in $OUT"
