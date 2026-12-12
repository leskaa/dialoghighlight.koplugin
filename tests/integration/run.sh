#!/usr/bin/env bash
set -euo pipefail

here=$(cd -- "$(dirname -- "$0")" && pwd)
if [[ $# -ne 1 || ! -x "$1" ]]; then
    echo "Usage: bash $0 /path/to/squashfs-root/AppRun" >&2
    exit 2
fi
launcher=$(cd -- "$(dirname -- "$1")" && pwd)/$(basename -- "$1")
plugin=$(cd -- "$here/../../dialoghighlight.koplugin" && pwd)

if [[ -n "${KO_TEST_ARTIFACTS:-}" ]]; then
    mkdir -p -- "$KO_TEST_ARTIFACTS"
    run_dir=$(mktemp -d "$KO_TEST_ARTIFACTS/dialoghighlight.XXXXXX")
else
    run_dir=$(mktemp -d)
fi
run_dir=$(cd -- "$run_dir" && pwd)
if [[ -z "${KO_TEST_ARTIFACTS:-}" ]]; then
    # A fresh directory from mktemp is the only directory this script removes.
    trap 'rm -rf -- "$run_dir"' EXIT
fi

mkdir -p "$run_dir/profile/patches" "$run_dir/profile/plugins" "$run_dir/config" "$run_dir/cache"
cp -R -- "$plugin" "$run_dir/profile/plugins/"
cp -- "$here/check.lua" "$run_dir/profile/patches/2-dialoghighlight-integration.lua"
cat > "$run_dir/profile/settings.reader.lua" <<'LUA'
return {
    language = "en",
    color_rendering = true,
    night_mode = false,
    virtual_keyboard_enabled = false,
    last_migration_date = 20260623,
}
LUA
python3 "$here/make_epub.py" "$run_dir/sample.epub"

export KO_HOME="$run_dir/profile" KO_TEST_OUTPUT="$run_dir"
export XDG_DOCUMENTS_DIR="$run_dir" XDG_CONFIG_HOME="$run_dir/config" XDG_CACHE_HOME="$run_dir/cache"
export EMULATE_READER_W=720 EMULATE_READER_H=960
export SDL_VIDEODRIVER=offscreen SDL_RENDER_DRIVER=software

status=0
timeout 45s "$launcher" "$run_dir/sample.epub" > "$run_dir/koreader.log" 2>&1 || status=$?
if [[ $status -ne 0 ]] || ! grep -Fxq 'PASS Dialogue Highlight integration' "$run_dir/koreader.log"; then
    cat "$run_dir/koreader.log" >&2
    echo "Integration test failed (KOReader exit $status)." >&2
    if [[ -n "${KO_TEST_ARTIFACTS:-}" ]]; then echo "Artifacts: $run_dir" >&2; fi
    exit 1
fi
grep -E '^PASS ' "$run_dir/koreader.log"
if [[ -n "${KO_TEST_ARTIFACTS:-}" ]]; then echo "Artifacts: $run_dir"; fi
