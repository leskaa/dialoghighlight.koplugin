# Testing Dialogue Highlight

Run commands from the repository root. The KOReader tests support macOS, Windows and Linux. The other shell examples assume Bash on Linux or Ubuntu WSL. The automated tests use original passages and a generated EPUB. No personal books are required.

## Unit tests and coverage

Install LuaJIT 2.1 and LuaCov 0.17.0. Set `LUAJIT` to the executable path if needed and `LUA_PATH` if LuaCov is installed outside the default module path.

```sh
bash tests/run.sh dialoghighlight-coverage.txt
```

The [runner](run.sh) fails on any test failure, missing source file in the report, or plugin file below 80% line coverage. [Unit tests](spec.lua) simulate KOReader APIs and check quote boundaries, speaker identities, color slots, settings and rendering.

To add a [speaker case](speaker_cases.lua), supply a description, a list of paragraphs and one expected speaker key per outer quotation in reading order. An optional fourth list specifies different expected identities for the full scan, including `@narrator` for first-person tags. Each case starts with empty history and checks both local and indexed attribution. Use `false` when the fallback color should apply.

```lua
{ "ambiguous speaker", {"“Who?” Jo asked.", "“Me,” she said."}, {"jo", false} },
```

## KOReader integration

Install Python 3.8+ and Docker Desktop (macOS or Windows, using Linux containers) or Docker Engine with BuildKit (Linux). Use a local Docker daemon with access to the checkout and any input or output paths. No host KOReader, display server or FUSE mount is needed.

```sh
# macOS, Linux or WSL
python3 tests/integration/run.py
```

```powershell
# Windows PowerShell
py -3 tests/integration/run.py
```

The [launcher](integration/run.py) builds the same [Ubuntu image](integration/Dockerfile) used by CI. The first build needs internet access to download dependencies and verify [KOReader v2026.07.1](https://github.com/koreader/koreader/releases/tag/v2026.07.1) against the pinned SHA-256 for Linux x86-64 or ARM64. Docker caches the runtime. Each test runs offline with the plugin mounted read-only. For CI, use a runner with a Linux Docker engine and Python, and invoke the same command. A failed build or test returns a nonzero exit code.

The [integration runner](integration/run.sh) builds an EPUB from the [sample chapter](integration/book.xhtml) and opens it with a temporary profile. [Pixel checks](integration/check.lua) verify highlighting, unchanged narration and speaker colors across forward and backward turns in light and night mode. The test waits for KOReader to finish the scheduled scan, checks the speaker graph and jumps to the third page to verify pronoun attribution. It counts text reads to catch accidental rescans on indexed turns. Set `KO_TEST_ARTIFACTS` to a directory to retain screenshots and logs for this generated fixture.

### Profile every page of a local EPUB

The [profiler](integration/profile.lua) opens a fresh copy of a book and enables Speaker Distinction. It checks the page number, highlight draw call and index reuse on every page. Run once for timings and again to compare each highlight rectangle with the local detector in night mode.

```sh
export PROFILE_EPUB=/absolute/path/to/sample.epub
python3 tests/integration/run.py
PROFILE_NIGHT=1 VERIFY_BOXES=1 python3 tests/integration/run.py
unset PROFILE_EPUB
```

```powershell
$env:PROFILE_EPUB = 'C:\Books\sample.epub'
py -3 tests/integration/run.py
$env:PROFILE_NIGHT = '1'
$env:VERIFY_BOXES = '1'
py -3 tests/integration/run.py
Remove-Item Env:PROFILE_EPUB, Env:PROFILE_NIGHT, Env:VERIFY_BOXES
```

Use host paths for `PROFILE_EPUB`, `PROFILE_PLUGIN` and `KO_TEST_ARTIFACTS`. The launcher mounts the book and plugin read-only and the optional artifact directory read-write.

For a baseline, set `PROFILE_PLUGIN` to a trusted older plugin directory on the timing run. The profiler reports native EPUB loading, active scan time, elapsed scan time including scheduling, repaint times, and recurring speaker color consistency. Use a separate run for rectangle checks because the extra work changes the interval between frames. Leave `KO_TEST_ARTIFACTS` unset for private books. Retained artifacts include the EPUB copy and reader profile.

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

The runner reports the one-time index build separately from simulated page lookups. Comparisons check repeatability and matching quote boundaries before counting added, lost and reassigned speakers. See [historical results and methodology](RESULTS.md) for interpretation. Keep private inputs and local paths out of published reports.

### Hidden speaker tags

Run `python3 tests/benchmark_masked.py /path/to/sample.epub --baseline /path/to/older/dialoghighlight.koplugin` to measure how often standalone lines recover the original speaker. The [runner](benchmark_masked.py) hides every fifth eligible name and verb in five rotating groups. It keeps the original quotation punctuation. Use `--present` for present-tense tags, including first-person tags such as “I say.” The expected identity for “I” is `@narrator`. A match requires the hidden name to appear as a whole word in the assigned identity. Use `--single` for single-quoted past-tense dialogue. This probes one type of missing tag and does not measure overall attribution accuracy.

Add `--pronouns` to replace eligible names with “he” or “she” while keeping the speech verb. The runner uses at least two consistent possessive body-part descriptions to infer the pronoun. It substitutes all eligible names at once, which can remove useful evidence elsewhere. The original name is the expected answer. Inferred pronouns can be noisy, and a sample with no eligible names yields no result.
