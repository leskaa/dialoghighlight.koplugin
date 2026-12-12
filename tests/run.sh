#!/usr/bin/env bash
set -euo pipefail

suite=$(cd -- "$(dirname -- "$0")" && pwd)
report="$PWD/dialoghighlight-coverage.txt"
if [[ $# -gt 0 ]]; then report=$1; fi
if [[ "$report" != /* ]]; then report="$PWD/$report"; fi
runtime=luajit
if [[ -n "${LUAJIT:-}" ]]; then runtime=$LUAJIT; fi
scratch=$(mktemp -d)
trap 'rm -f -- "$scratch/luacov.stats.out"; rmdir -- "$scratch"' EXIT

if ! "$runtime" -e 'require("luacov.runner")' >/dev/null 2>&1; then
    echo "LuaJIT and LuaCov 0.17.0 are required. Set LUAJIT and LUA_PATH if needed." >&2
    exit 1
fi

cd -- "$suite/.."
plugin=dialoghighlight.koplugin
shopt -s globstar nullglob
sources=("$plugin"/**/*.lua)
if (( ${#sources[@]} == 0 )); then
    echo "No source files found in $plugin." >&2
    exit 1
fi
"$runtime" -joff "$suite/spec.lua" "$plugin" "$scratch/luacov.stats.out" "$report" "${sources[@]}"
