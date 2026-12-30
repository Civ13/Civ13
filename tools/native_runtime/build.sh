#!/usr/bin/env bash
# Build the portable 32-bit x86 BYOND C ABI runtime inspector for Linux.
set -euo pipefail

here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
src="$here/src"
tests="$here/tests"
out="$here/bin/linux"
mkdir -p "$out"

resolve_byondapi() {
	local cand
	for cand in "${BYOND_API_DIR:-}" "${BYOND_ROOT:-}/byondapi" "${BYOND_BIN:-}/../byondapi" "$HOME/byond/byondapi" "/usr/local/byond/byondapi"; do
		if [[ -n "$cand" && -f "$cand/byondapi.h" ]]; then
			echo "$cand"
			return 0
		fi
	done
	return 1
}

resolve_byond_bin() {
	local cand
	for cand in "${BYOND_BIN:-}" "${BYOND_ROOT:-}/bin" "$HOME/byond/bin" "/usr/local/byond/bin"; do
		if [[ -n "$cand" && -f "$cand/libbyond.so" ]]; then
			echo "$cand"
			return 0
		fi
	done
	return 1
}

cxxflags=(-std=c++17 -O2 -Wall -Wextra -Werror -m32)
host_cxxflags=(-std=c++17 -Wall -Wextra -Werror)

if [[ "${NATIVE_RUNTIME_HARDENED_TEST:-1}" == "1" ]]; then
	# GCC 15's -fanalyzer emits false-positive -Wanalyzer-malloc-leak inside
	# libstdc++ STL headers (std::unordered_map / std::basic_string exception
	# paths); suppress only that warning here while ASan/LSan checks real leaks.
	g++ "${host_cxxflags[@]}" -O2 -fanalyzer -Wno-analyzer-malloc-leak -DCIV13_NATIVE_OFFLINE_TEST -I"$src" \
		"$src/civ13_runtime.cpp" "$tests/test_native_runtime_offline.cpp" \
		-o "$out/test_native_runtime_analyzer"
	"$out/test_native_runtime_analyzer"
	g++ "${host_cxxflags[@]}" -O1 -g -fsanitize=address,undefined -fno-omit-frame-pointer \
		-DCIV13_NATIVE_OFFLINE_TEST -I"$src" \
		"$src/civ13_runtime.cpp" "$tests/test_native_runtime_offline.cpp" \
		-o "$out/test_native_runtime_san"
	UBSAN_OPTIONS=halt_on_error=1:print_stacktrace=1 "$out/test_native_runtime_san"
fi

if [[ "${NATIVE_RUNTIME_SKIP_M32:-0}" != "1" ]]; then
	g++ "${cxxflags[@]}" -DCIV13_NATIVE_OFFLINE_TEST -I"$src" \
		"$src/civ13_runtime.cpp" "$tests/test_native_runtime_offline.cpp" \
		-o "$out/test_native_runtime_offline"
	"$out/test_native_runtime_offline"

	if api_dir="$(resolve_byondapi)" && bin_dir="$(resolve_byond_bin)"; then
		g++ "${cxxflags[@]}" -shared -fPIC -fvisibility=hidden -I"$api_dir" -I"$src" \
			"$src/civ13_runtime.cpp" -L"$bin_dir" -lbyond -Wl,-rpath,'$ORIGIN' \
			-o "$out/libciv13_runtime.so"
		ls -l "$out/libciv13_runtime.so"
	else
		echo "Note: byondapi.h / libbyond.so not found; built and ran offline test only." >&2
	fi
fi
