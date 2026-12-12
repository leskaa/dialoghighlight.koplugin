# Speaker Distinction benchmark results

Across the two samples, v2.6.0 assigned **65 additional quotation ranges** and retained every existing assignment from v2.5.0. Assignment rate is the share of detected ranges given a speaker. Neither sample has independent speaker labels, so these numbers cannot establish attribution accuracy.

## Latest comparison

| Sample | Detected | v2.5.0 assigned | v2.6.0 assigned | Added | Remaining |
| --- | ---: | ---: | ---: | ---: | ---: |
| A | 6,597 | 2,939 (44.55%) | 2,955 (44.79%) | 16 | 3,642 |
| B | 5,510 | 2,979 (54.07%) | 3,028 (54.95%) | 49 | 2,482 |

Sample A gained one pronoun attribution and 15 later quotations. Sample B gained 14 pronoun attributions, 12 continuations and 23 later quotations. In Sample B, 524 of 615 previously unresolved pronoun tags lacked preceding prose in the same paragraph between the previous quote and the current one.

## Historical comparisons

Each row compares two builds on the same input. Times are median milliseconds per full scan, shown as baseline → update in both columns. Compare within a row because timings vary across sessions.

| Sample | Versions | Assigned | Added | Baseline ran first | Update ran first |
| --- | --- | ---: | ---: | ---: | ---: |
| A | 2.2.1 → 2.3.0 | 2,696 → 2,741 | 45 | 619.8 → 630.8 | — |
| A | 2.3.0 → 2.4.0 | 2,741 → 2,928 | 187 | 640.2 → 412.6 | 613.3 → 409.6 |
| B | 2.4.0 → 2.5.0 | 2,716 → 2,979 | 263 | 325.3 → 320.2 | 299.8 → 313.0 |
| A | 2.5.0 → 2.6.0 | 2,939 → 2,955 | 16 | 413.2 → 398.4 | 453.0 → 392.4 |
| B | 2.5.0 → 2.6.0 | 2,979 → 3,028 | 49 | 311.9 → 286.7 | 308.2 → 286.8 |

## Unassigned ranges by context

Each column is a separate snapshot. Pronouns and continuations are grouped first, followed by standalone quotes, nearby common speech verbs, then placement within the paragraph.

| Context | A · 2.3.0 | A · 2.4.0 | B · 2.4.0 | B · 2.5.0 | B · 2.6.0 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Pronouns and continuations | 923 | 917 | 970 | 989 | 963 |
| Standalone quote | 904 | 904 | 448 | 445 | 445 |
| Nearby common speech verb | 489 | 428 | 306 | 239 | 239 |
| First quote after prose | 680 | 620 | 266 | 265 | 265 |
| Later quote in paragraph | 579 | 551 | 672 | 487 | 464 |
| Quote followed by prose | 281 | 249 | 132 | 106 | 106 |

The v2.5.0 parser recognized more pronoun tags, so some remaining misses changed category. The historical comparisons above use matched quote boundaries to count newly assigned ranges.

## Method

| Private input | Spine entries | Text blocks | Simulated pages |
| --- | ---: | ---: | ---: |
| A | 65 | 8,438 | 683 |
| B | 110 | 6,249 | 546 |

Each batch used KOReader’s LuaJIT under WSL with one warm-up and five timed scans. The runner groups complete paragraphs into roughly 1,900-byte pages and retains adjacent-page history. CPU times exclude extraction, layout and painting. Physical reader latency remains unmeasured.

[Run the benchmarks](README.md#benchmarks) with the included original passages or a local EPUB. Private inputs are excluded from the repository.
