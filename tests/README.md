# Testing Dialogue Highlight

Run commands from the repository root on Linux or Ubuntu WSL. The automated tests use original passages and a generated EPUB. No personal books are required.

## Unit tests and coverage

Install LuaJIT 2.1 and LuaCov 0.17.0. Set `LUAJIT` to the executable path if needed and `LUA_PATH` if LuaCov is installed outside the default module path.

```sh
bash tests/run.sh dialoghighlight-coverage.txt
```

The [runner](run.sh) fails on any test failure, missing source file in the report, or plugin file below 80% line coverage. [Unit tests](spec.lua) simulate KOReader APIs and check quote boundaries, speaker identities, color slots, settings and rendering.

To add a [speaker case](speaker_cases.lua), supply a description, a list of paragraphs and one expected speaker key per outer quotation in reading order. Each case starts with empty history. Use `false` when the fallback color should apply.

```lua
{ "ambiguous speaker", {"“Who?” Jo asked.", "“Me,” she said."}, {"jo", false} },
```

## KOReader integration

Use Bash, Python 3, GNU `timeout` and an extracted KOReader AppImage. CI uses [KOReader v2026.07.1](https://github.com/koreader/koreader/releases/tag/v2026.07.1). From the repository root, set the path to your downloaded AppImage.

```sh
app=/absolute/path/to/koreader.AppImage
runtime=$(mktemp -d)
chmod +x "$app"
(cd "$runtime" && "$app" --appimage-extract)
bash tests/integration/run.sh "$runtime/squashfs-root/AppRun"
```

The [integration runner](integration/run.sh) builds an EPUB from the [sample chapter](integration/book.xhtml) and opens it with a temporary profile. [Pixel checks](integration/check.lua) verify highlighting, unchanged narration and speaker colors across forward and backward turns in light and night mode. Set `KO_TEST_ARTIFACTS` to a directory to retain screenshots and logs.

## Benchmarks

The [passage benchmark](benchmark.lua) times the regression cases with speaker recognition off and on. It reports median CPU time per corpus across five batches of 50 scans after warm-up. Pass an optional plugin directory to test another build.

```sh
luajit tests/benchmark.lua
```

The [EPUB benchmark](benchmark_epub.py) accepts a local, unencrypted EPUB with XML-compatible chapters. It prints aggregate results. Supply a trusted older plugin directory to compare builds in both orders. The runner executes Lua from both directories.

```sh
python3 tests/benchmark_epub.py /path/to/sample.epub
python3 tests/benchmark_epub.py /path/to/sample.epub --baseline /path/to/older/dialoghighlight.koplugin
```

Comparisons check repeatability and matching quote boundaries before counting added, lost and reassigned speakers. See [historical results and methodology](RESULTS.md) for interpretation. Keep private inputs and local paths out of published reports.
