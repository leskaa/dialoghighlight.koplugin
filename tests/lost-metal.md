# The Lost Metal benchmark

Speaker Distinction v2.5.0 assigned 263 more ranges than v2.4.0. Both runs in each order returned identical quote boundaries and speaker keys for every previously assigned range.

| Metric | v2.4.0 | v2.5.0 |
| --- | ---: | ---: |
| Assigned out of 5,510 | 2,716 | 2,979 |
| Assignment rate | 49.29% | 54.07% |
| Unassigned | 2,794 | 2,531 |
| Median scan time, older build first | 325.3 ms | 320.2 ms |
| Median scan time, newer build first | 299.8 ms | 313.0 ms |

## What changed

The largest gain came from speakers resuming after an action. In *“Maybe,” Nell said, folding her arms. “Or maybe not.”* both lines now receive Nell’s color. The detector also recognizes more delivery verbs and tags describing where a voice came from. After a third speaker joins, guesses can resume after four explicitly attributed alternating turns in successive paragraphs.

| Context of original miss | Original misses | Newly assigned |
| --- | ---: | ---: |
| Pronoun tags and continuations | 970 | 0 |
| Later quote in a paragraph | 672 | 179 |
| Standalone quote | 448 | 3 |
| Other nearby common speech verbs | 306 | 58 |
| First quote after prose | 266 | 0 |
| Quote followed by other prose | 132 | 23 |

The diagnostic grouped pronouns and bare quotes first, then nearby common speech verbs, then paragraph position. The categories describe context. The book has no independent speaker labels, so assignment rate cannot establish accuracy. The 24 additional original regression passages include ambiguous examples that should keep the fallback color.

## Reproduce the benchmark

From the project root, run the following with Python 3 and LuaJIT. Use an unencrypted EPUB with XML-compatible chapters. Set LUAJIT if the executable is outside PATH. Omit the baseline argument to time just the current build. Use only trusted plugin folders because the runner executes their Lua code.

```sh
python3 tests/benchmark_epub.py "/path/to/book.epub" --baseline "/path/to/older/dialoghighlight.koplugin"
```

The Calibre edition scanned here had 110 spine entries and 6,249 text blocks. The runner grouped paragraphs into 546 simulated pages of roughly 1,900 bytes and carried adjacent-page history forward. Each batch used one warm-up and five timed scans under WSL with KOReader’s LuaJIT. The timing excludes EPUB extraction, real page layout and painting. The timing difference changed direction with run order. Physical device latency was not measured.

The runner prints aggregate results. The EPUB is read locally and is not included in the test suite.
