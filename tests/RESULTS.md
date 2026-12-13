# Speaker Distinction benchmark results

## Eleven-sample comparison

![Assignment coverage by sample, with gains in percentage points](assignment-coverage.svg)

Both builds detected the same 57,845 quotation ranges across 11 books. Speaker assignments rose from 20,959 (36.23%) on `main` to 39,945 (69.06%) on the feature branch, a gain of 32.82 percentage points. Assignment coverage includes local roles and does not measure accuracy.

| Sample | main (97a776e) | Feature (344fb54) | Added |
| --- | ---: | ---: | ---: |
| A | 2,955 / 6,597 (44.79%) | 4,831 / 6,597 (73.23%) | 1,876 |
| B | 3,028 / 5,510 (54.95%) | 4,588 / 5,510 (83.27%) | 1,560 |
| C | 353 / 4,366 (8.09%) | 2,848 / 4,366 (65.23%) | 2,495 |
| D | 7,430 / 13,277 (55.96%) | 10,637 / 13,277 (80.12%) | 3,207 |
| E | 180 / 1,772 (10.16%) | 1,225 / 1,772 (69.13%) | 1,045 |
| F | 694 / 2,616 (26.53%) | 2,100 / 2,616 (80.28%) | 1,406 |
| G | 684 / 6,086 (11.24%) | 3,732 / 6,086 (61.32%) | 3,048 |
| H | 1,069 / 2,515 (42.50%) | 1,614 / 2,515 (64.17%) | 545 |
| I | 2,587 / 9,398 (27.53%) | 5,139 / 9,398 (54.68%) | 2,552 |
| J | 52 / 364 (14.29%) | 211 / 364 (57.97%) | 159 |
| K | 1,927 / 5,344 (36.06%) | 3,020 / 5,344 (56.51%) | 1,093 |

[Run the benchmarks](README.md#benchmarks) with the included original passages or a local EPUB. Private inputs are excluded from the repository.

## Longer dialogue exchanges

Sample I had 1,807 unresolved standalone quotes before this change. In consecutive dialogue paragraphs, 1,364 had no known speaker on at least one side, 1,329 appeared in runs with fewer than two known speakers, and 100 appeared in runs with more than two. Of the 443 with known speakers on both sides, 116 had the nearest known speaker more than four turns away in at least one direction. These diagnostic counts overlap. Consecutive dialogue paragraphs are an approximation of an exchange.

The earlier short-window pass revisits four turns in each direction. A strict trial extending the range made no gains on I. A permissive trial crossed apparent speaker changes and increased wrong guesses in the hidden-tag tests. The retained pass checks up to 16 consecutive dialogue paragraphs on either side during indexing, stops at scene breaks or mixed turns, and requires named evidence on both sides plus eight surrounding turns. Existing assignments, pronouns and direct addresses can rule out a proposed alternating order.

| Sample | Previously assigned | Updated | Added |
| --- | ---: | ---: | ---: |
| D | 10,630 / 13,277 (80.06%) | 10,637 / 13,277 (80.12%) | 7 |
| I | 5,137 / 9,398 (54.66%) | 5,139 / 9,398 (54.68%) | 2 |
| All eleven | 39,936 / 57,845 (69.04%) | 39,945 / 57,845 (69.06%) | 9 |

The other nine samples matched the baseline. All previous quote boundaries and assignments were preserved. Context review confirmed the new assignments. Hidden-tag and pronoun substitution results matched on all eleven samples. The book-wide counts measure assignment coverage. All 285 unit tests passed with 98.84% line coverage. The generated EPUB passed light- and night-mode integration and both release tests passed.

Six interleaved runs per build per sample put the sum of median simulated page-processing times at 163.65 ms before and 162.10 ms after. The corresponding indexing totals were 2,708.75 and 2,734.05 ms. In two full KOReader runs on I, median highlight time moved from 1.272 ms to 1.221 ms across 2,203 pages. The native book index also gained two assignments.

<details>
<summary>Earlier benchmarks and methodology</summary>

## Replies to direct address

A nearby tagged line can identify an untagged answer when it directly names the addressee. The scan also checks whether a nearby direct address agrees with a pronoun tag. It uses established speaker names and requires the exchange to stay within the same scene.

Sample I rose from 5,135 to 5,137 of 9,398 assigned ranges (54.64% to 54.66%). Local context confirmed one standalone answer and one pronoun tag. A and B each gained two assignments and D gained one. Across all eleven books, 39,936 of 57,845 quotes were assigned (69.04%). The existing assignments and quote boundaries were preserved. Hidden-tag and pronoun-substitution results were unchanged for all samples. A separate trial based on nearby narration assigned a line to the wrong speaker in I and was discarded.

Ten interleaved runs per build on I gave median simulated page-processing times of 30.15 ms before and 29.80 ms after for the full 1,557-page pass. Median book indexing rose from 485 to 511 ms. In the paired full KOReader renders, median highlight time was 1.250 ms before and 1.230 ms after across 2,203 pages. Regression tests cover questions, pronoun agreement and scene boundaries. All 283 tests passed with 98.80% line coverage, and the light and night KOReader integration checks passed.

## Recovery of explicit speech tags

The scan recovers known speakers when a verb-first tag includes a delivery phrase, or when a relative clause, subordinate clause or coordinated action separates a speaker from the speech verb. The new pass operates during indexing and preserves existing assignments.

| Sample | Previously assigned | Updated | Added |
| --- | ---: | ---: | ---: |
| A–G | 29,949 / 40,224 | 29,949 / 40,224 | 0 |
| H | 1,591 / 2,515 (63.26%) | 1,614 / 2,515 (64.17%) | 23 |
| I | 5,131 / 9,398 (54.60%) | 5,135 / 9,398 (54.64%) | 4 |
| J | 211 / 364 (57.97%) | 211 / 364 (57.97%) | 0 |
| K | 2,989 / 5,344 (55.93%) | 3,020 / 5,344 (56.51%) | 31 |
| All samples | 39,871 / 57,845 (68.93%) | 39,929 / 57,845 (69.03%) | 58 |

The baseline analysis found 1,808 standalone quotes and 412 quotes followed by common pronoun tags among I’s 4,267 unassigned ranges. H and K had 144 and 246 unresolved quotations followed by one of four common verb-first tags. J had 96 unassigned ranges with text only before the quote, including narration and ambiguous introductions. These counts describe text patterns and may overlap.

The broader pronoun rules were discarded after an added error in D’s substitution test. The final build matched both recovery tests on all eleven samples and preserved all previous speaker assignments and quote boundaries. These tests do not verify every new assignment. Regression cases cover inverted delivery phrases, delayed speech introductions, listener exclusion and subject changes. All 280 tests passed with 99.02% line coverage, and KOReader passed light and night integration checks.

| Sample | KOReader pages | Assigned | Active scan | Median highlight |
| --- | ---: | ---: | ---: | ---: |
| H | 468 | 1,615 | 238 ms | 1.635 ms |
| I | 2,203 | 5,120 | 876 ms | 1.263 ms |
| J | 195 | 210 | 97 ms | 0.355 ms |
| K | 945 | 3,014 | 367 ms | 2.060 ms |

In six interleaved runs per build per sample, the sum of median simulated indexing times rose from 2,543 to 2,598 ms (+2.2%). Indexed page processing moved from 162.20 to 163.05 ms (+0.5%) across all eleven books. Separate full KOReader runs for K measured 2.054 ms median highlight time on the baseline and 2.060 ms on the updated build. Both runs completed all 945 pages.

## Refactor verification

The refactor preserved all 40,224 quotation boundaries and speaker decisions across A–G, including 29,949 assigned ranges (74.46%). Repeated scans in both orders agreed. Hidden-tag and pronoun substitution results were unchanged. C had no eligible pronoun substitutions.

| Simulated CPU time across seven books | Before | After | Reduction |
| --- | ---: | ---: | ---: |
| Index construction | 1,792 ms | 1,715 ms | 4.3% |
| Indexed page processing | 113.5 ms | 108.8 ms | 4.2% |

Each total sums the two-run mean per book. Page processing uses the median of five passes per run and excludes device painting and refresh. Follow-up scans with eight runs per version gave median changes of +2.0 ms for A, −0.7 ms for E and −8.6 ms for G. Individual timings varied. KOReader also passed the generated EPUB checks in light and night mode.

## Earlier eleven-sample checks

Repeated scans in both orders preserved all quotation boundaries and previous assignments in H–K. These four samples gained 1,911 assignments across 17,621 ranges (45.79% to 56.64%).

### Additional recovery checks

E, F and H–K use past-tense tags. G uses present tense. Pairs show correct / incorrect guesses. The remainder were unassigned. The small substitution sets limit conclusions about pronoun accuracy.

| Sample | Hidden tags | Previous | Updated | Pronoun substitutions | Previous | Updated |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| E | 11 | 3 / 4 | 3 / 4 | 7 | 7 / 0 | 7 / 0 |
| F | 60 | 13 / 6 | 14 / 6 | 9 | 7 / 1 | 7 / 1 |
| G | 235 | 34 / 62 | 38 / 64 | 24 | 21 / 1 | 21 / 1 |
| H | 4 | 0 / 2 | 0 / 2 | 1 | 0 / 0 | 0 / 0 |
| I | 196 | 39 / 27 | 39 / 27 | 123 | 47 / 21 | 57 / 26 |
| J | 3 | 0 / 1 | 0 / 1 | 1 | 0 / 0 | 0 / 0 |
| K | 7 | 2 / 1 | 2 / 1 | 2 | 2 / 0 | 2 / 0 |

The hidden-tag scores stayed unchanged across H–K. H, J and K each had fewer than ten eligible tags. In I, pronoun substitutions produced ten more correct guesses and five more errors.

G recovered four more names but made two more errors. The hidden-tag test accepts a generic narrator for first-person tags, so it cannot verify identity across viewpoint changes.

### KOReader full renders for E–K

These seven light-mode runs used the preceding build. Native text blocks can differ from the simulated paragraphs used in the chart.

| Sample | Pages | Assigned / ranges | Active scan | Elapsed scan | Median highlight | Median turn |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| E | 444 | 1,225 / 1,772 | 141 ms | 353 ms | 0.813 ms | 16.664 ms |
| F | 705 | 2,102 / 2,616 | 250 ms | 634 ms | 0.934 ms | 16.663 ms |
| G | 979 | 3,722 / 6,081 | 444 ms | 1,121 ms | 1.519 ms | 16.663 ms |
| H | 468 | 1,592 / 2,515 | 187 ms | 470 ms | 1.558 ms | 16.663 ms |
| I | 2,203 | 5,116 / 9,398 | 824 ms | 2,084 ms | 1.247 ms | 16.660 ms |
| J | 195 | 210 / 364 | 80 ms | 201 ms | 0.304 ms | 16.663 ms |
| K | 945 | 2,983 / 5,344 | 340 ms | 855 ms | 1.933 ms | 16.663 ms |

## Local speaker evidence and replies

The scan now checks nearby speakers, colon introductions, recurring titles and dialogue interrupted by actions. A separate pass considers short exchanges between the narrator and one other speaker. A direct address excludes the listener. The scan can also distinguish a locally described speaker such as a guard without knowing their name.

Repeated scans in both orders added **2,694 assignments**, from 20,198 to 22,892 of 29,750 (67.89% to 76.95%). No previously assigned identity or quotation boundary changed. These percentages include local role identities and measure assignment coverage. The books do not have complete speaker labels.

| Sample | Previous | Updated | Added | Target |
| --- | ---: | ---: | ---: | ---: |
| A | 63.38% | 4,829 / 6,597 (73.20%) | 648 | >75% |
| B | 75.44% | 4,586 / 5,510 (83.23%) | 429 | >80% |
| C | 50.96% | 2,848 / 4,366 (65.23%) | 623 | >80% |
| D | 72.57% | 10,629 / 13,277 (80.06%) | 994 | Comparison |

### Recovery checks

Both tests compare against the preceding first-person build. A uses single quotation marks, expanding its hidden-tag test from four to 427 eligible lines. C uses present tense. The other two use the default past tense. Each pair below gives correct and incorrect predictions. The remainder were unassigned.

| Sample | Hidden tags | Before | After | Pronoun substitutions | Before | After |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| A | 427 | 160 / 40 | 160 / 40 | 198 | 55 / 52 | 59 / 52 |
| B | 215 | 88 / 36 | 88 / 36 | 126 | 62 / 25 | 70 / 26 |
| C | 151 | 16 / 16 | 21 / 16 | 0 | — | — |
| D | 510 | 193 / 47 | 193 / 47 | 369 | 208 / 45 | 225 / 48 |

A trial version exceeded 75% on A but produced 100 incorrect pronoun substitutions. The final version requires stronger evidence when candidates compete and rejects a neighboring speaker as the sole basis for a pronoun tag. C still has many untagged replies without a reliable second speaker. Its pronoun test had no eligible names.

### KOReader full renders

All three full light-mode passes completed. The emulator uses native text blocks, which produced five fewer assignments in A than the simulated scan. The generated EPUB also passed light and night mode checks for page turns and unchanged narration.

| Sample | Pages | Assigned | Active scan | Elapsed scan | Median highlight | Median turn |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| A | 1,097 | 4,824 | 532 ms | 1,361 ms | 1.497 ms | 16.659 ms |
| B | 824 | 4,586 | 450 ms | 1,126 ms | 1.507 ms | 16.661 ms |
| C | 890 | 2,848 | 283 ms | 716 ms | 1.508 ms | 16.663 ms |

## First-person dialogue

Sample C gained **689 assignments**. Across all four samples, the share of quotations with a speaker rose from 19,509 to 20,198 out of 29,750 (65.58% to 67.89%). Repeated scans in both orders preserved every quotation boundary and previously assigned identity. A, B and D produced identical output to the preceding six-color build.

| Sample | Previous | Updated | Hidden tags | Correct / assigned before and after |
| --- | ---: | ---: | ---: | ---: |
| A | 63.38% | 4,181 / 6,597 (63.38%) | 4 | 1 / 4 |
| B | 75.44% | 4,157 / 5,510 (75.44%) | 215 | 88 / 124 |
| C | 35.18% | 2,225 / 4,366 (50.96%) | 151 | 16 / 32 |
| D | 72.57% | 9,635 / 13,277 (72.57%) | 510 | 193 / 240 |

The added scan uses repeated pronoun evidence, nearby actions, recurring capitalized titles and split quotations in first-person scenes. It leaves competing pronoun candidates unresolved. A trial rule for alternating bare replies added an incorrect prediction on C and was discarded.

The five-fold hidden-tag test used present tense for C and past tense elsewhere. It measures recovery of deliberately removed tags. It cannot establish the accuracy of the 689 newly attributed lines, which lack reference labels. A has too few eligible tags for a useful estimate.

KOReader also assigned 2,225 ranges in C. A full 890-page light-mode run took 267 ms of active scanning (681 ms elapsed). Median highlighting took 1.569 ms per page, with a 3.731 ms 95th percentile. Median page turns took 16.662 ms. Repeated speakers used their most frequent color on 1,084 of 1,095 speaker-page pairs (99.0%).

## Scene analysis and six colors

Compared with the previous four-sample benchmark, scene analysis added **1,042 assignments**. Running both versions in both orders preserved every previously assigned identity and all quotation boundaries. The baseline is the nearby narration implementation described below. The requested recognition targets remain unmet.

| Sample | Previous | Updated | Added | Goal |
| --- | ---: | ---: | ---: | ---: |
| A | 58.80% | 4,181 / 6,597 (63.38%) | 302 | 70% |
| B | 72.25% | 4,157 / 5,510 (75.44%) | 176 | 80% |
| C | 29.45% | 1,536 / 4,366 (35.18%) | 250 | 55% |
| D | 70.20% | 9,635 / 13,277 (72.57%) | 314 | 80% |

The hidden-tag test recovered 88 of 124 assigned names in B (71.0%, previously 68.5%) and 193 of 240 in D (80.4%, previously 80.6%). Neither reached 85%. Wrong guesses rose from 34 to 36 and 39 to 47 respectively. The test covers artificially removed tags. The private books lack complete reference labels.

### KOReader with the six-color palette

All times are milliseconds for a full light-mode pass. The native text blocks differ slightly from the simulated benchmark. The generated fixture checks the six expected tints and unchanged narration in light and night mode. The software emulator cannot predict physical e-reader refresh times.

| Sample | KOReader assigned | Active scan | Elapsed scan | Median highlight | Median page turn | Color consistency |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| A | 4,180 | 395.58 | 1011.27 | 1.445 | 16.663 | 99.9% |
| B | 4,157 | 321.19 | 825.62 | 1.516 | 16.663 | 99.9% |
| C | 1,536 | 240.02 | 603.15 | 1.496 | 16.663 | 99.6% |
| D | 9,639 | 865.32 | 2198.59 | 1.716 | 16.662 | 99.5% |

The scan scores two-person exchanges in both directions, revisits unresolved pronouns and uses explicit narrator and relationship introductions. Extra context is temporary. A separate color pass counts nearby speakers after inference and revisits color choices only when doing so reduces conflicts. All four samples met the targets of less than 2 ms median highlight time and at least 98% color consistency.

## Nearby narration and alternating replies

Compared with `20e1281`, the new scan added 3,404 assignments across four samples. Both run orders reproduced the same quotation boundaries without losing or changing an existing assignment. Assignment rate measures the share of quotation ranges given a speaker.

| Sample | Previous | Updated | Added | KOReader assigned |
| --- | ---: | ---: | ---: | ---: |
| A | 47.19% | 3,879 / 6,597 (58.80%) | 766 | 3,880 (58.81%) |
| B | 58.02% | 3,981 / 5,510 (72.25%) | 784 | 3,981 (72.25%) |
| C | 24.92% | 1,286 / 4,366 (29.45%) | 198 | 1,286 (29.45%) |
| D | 57.73% | 9,321 / 13,277 (70.20%) | 1,656 | 9,325 (70.23%) |

The first three numeric columns use the simulated paragraph benchmark. KOReader supplies its own text blocks, which can change the nearby evidence. B had 422 unresolved “he said” or “she said” tags before the update. D had 1,772 unresolved standalone quotations. The scan now uses nearby narrative subjects, matching pronouns, short interruptions within a paragraph and the order of turns on either side of a reply. The pass leaves the indexed rendering path unchanged.

### Hidden-tag check

The [hidden-tag benchmark](README.md#hidden-speaker-tags) tests whether the plugin recovers names after removing simple speech tags. Percentages use assigned lines as the denominator.

| Sample | Hidden | Previous matches / assigned | Updated matches / assigned | Wrong assignments before → after |
| --- | ---: | ---: | ---: | ---: |
| B | 215 | 18 / 29 (62.1%) | 74 / 108 (68.5%) | 11 → 34 |
| D | 510 | 31 / 42 (73.8%) | 162 / 201 (80.6%) | 11 → 39 |

The plugin recovered more names and made more incorrect guesses. Explicit tags may occur in harder exchanges than naturally untagged lines. These samples do not provide independent labels for the entire books.

### Full KOReader rendering

One light-mode pass per book under the setup below. Times are milliseconds. All 4,704 pages rendered. Median page turns stayed within 0.002 ms of the preceding run. The generated integration fixture also passed in night mode.

| Sample | Active scan | Elapsed scan | Median highlight before → after | Highlight p95 | Median turn | Color consistency |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| A | 341.08 | 865.86 | 1.431 → 1.433 | 3.463 | 16.663 | 98.9% |
| B | 287.10 | 731.06 | 1.544 → 1.505 | 3.538 | 16.663 | 99.3% |
| C | 196.53 | 499.53 | 1.547 → 1.538 | 3.673 | 16.663 | 98.9% |
| D | 653.88 | 1,662.08 | 1.670 → 1.668 | 3.715 | 16.664 | 98.1% |

## Local roles and additional narrator tags

The scan assigned **440 additional quotations**. Both run orders reproduced the same quotation boundaries with zero lost or changed existing assignments. The samples have no independent labels, so these checks measure coverage and stability. They cannot establish the accuracy of every new attribution.

| Sample | Before | After | Added | Consistent color before → after |
| --- | ---: | ---: | ---: | ---: |
| A | 2,981 (45.19%) | 3,113 (47.19%) | 132 | 99.5% → 98.9% |
| B | 3,108 (56.41%) | 3,197 (58.02%) | 89 | 99.3% → 99.2% |
| C | 1,014 (23.22%) | 1,088 (24.92%) | 74 | 99.5% → 99.1% |
| D | 7,520 (56.64%) | 7,665 (57.73%) | 145 | 98.4% → 98.3% |

Of C’s 3,352 previous misses, 930 occupied a paragraph alone and 975 were later quotations in a paragraph. Only 75 of those later quotations had a recognized immediately preceding speaker. Extending the previous color by default would have limited reach and could hide a change of speaker. The update added 36 narrator assignments and 38 other attributions. It leaves 3,278 unresolved.

All 132 gains in A came from descriptive tags. Repeated descriptions and split lines now establish a local speaker. These identities reset across intervening narration, so graph node counts include multiple local roles and cannot be read as unique character counts. A still has 906 unassigned standalone quotations and 403 unresolved lines followed by a third-person singular pronoun and the verb “said”. A trial that learned pronouns from adjacent gestures lost 18 assignments in B and was discarded.

### KOReader timing

One complete light-mode pass per sample under the setup below. All times are milliseconds. Page turn medians stayed within 0.004 ms of the previous run. Per-page rendering still uses the same index lookup. Small differences between individual timing runs may reflect system load.

| Sample | Active scan | Elapsed scan | Median highlight before → after | Highlight p95 | Median turn |
| --- | ---: | ---: | ---: | ---: | ---: |
| A | 293.24 | 747.13 | 1.477 → 1.431 | 3.462 | 16.663 |
| B | 264.98 | 679.00 | 1.522 → 1.544 | 3.620 | 16.662 |
| C | 158.69 | 400.95 | 1.622 → 1.547 | 3.863 | 16.663 |
| D | 641.41 | 1,639.82 | 1.733 → 1.670 | 3.700 | 16.663 |

## First-person narration and present-tense dialogue

Compared with the initial graph below, the revised scan added 735 speaker assignments, dropped one untagged reply in a crowded exchange and changed no retained identities. Both run orders produced the same assignments and quotation boundaries. These are assignment rates. The private books have no independently labeled speakers.

| Sample | Initial graph | Revised graph | Net gain | Consistent color |
| --- | ---: | ---: | ---: | ---: |
| A | 2,975 (45.10%) | 2,981 (45.19%) | 6 | 99.5% |
| B | 3,074 (55.79%) | 3,108 (56.41%) | 34 | 99.3% |
| C | 353 (8.09%) | 1,014 (23.22%) | 661 | 99.5% |
| D | 7,487 (56.39%) | 7,520 (56.64%) | 33 | 98.4% |

In C, 474 new assignments used the narrator identity. The scan also recognizes present-tense tags and gestures. A short lookahead can supply a missing second speaker when repeated interactions and distinct pronoun cues support the match. The remaining 3,352 unresolved quotations in C include many untagged lines.

### Rendering after the update

The same KOReader setup rendered all 4,704 pages in light mode. Times are milliseconds. Median page turns remained within 0.005 ms of the earlier run. Median plugin time varied by up to 0.065 ms. Each build had one timed pass, so small differences may reflect run-to-run variation.

| Sample | Active scan | Elapsed scan | Median highlight before → after | Highlight p95 | Median turn |
| --- | ---: | ---: | ---: | ---: | ---: |
| A | 314.57 | 799.62 | 1.427 → 1.477 | 3.676 | 16.660 |
| B | 259.71 | 663.37 | 1.551 → 1.522 | 3.551 | 16.664 |
| C | 163.82 | 416.22 | 1.557 → 1.622 | 3.971 | 16.659 |
| D | 627.86 | 1,607.25 | 1.705 → 1.733 | 3.882 | 16.662 |

The generated EPUB fixture checks the narrator color, continuation and unchanged attribution text in both light and night mode.

## Initial book-wide speaker graph

The graph assigned **123 more quotations** across four samples. The largest change was color consistency. Recurring speakers used their most common color on at least 98% of their page appearances in each sample. These books have no independent speaker labels, so assignment rates measure how often the plugin makes a decision. They cannot establish attribution accuracy.

| Sample | Detected | v2.6.0 assigned | Graph assigned | Added | Lost | Labels changed |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| A | 6,597 | 2,955 (44.79%) | 2,975 (45.10%) | 22 | 2 | 337 |
| B | 5,510 | 3,028 (54.95%) | 3,074 (55.79%) | 46 | 0 | 58 |
| C | 4,366 | 353 (8.09%) | 353 (8.09%) | 0 | 0 | 0 |
| D | 13,277 | 7,430 (55.96%) | 7,487 (56.39%) | 57 | 0 | 152 |

The comparison used identical quotation boundaries in both run orders with the simulated pagination described below. Of 547 changes to existing labels, 533 expanded a short name and 14 shortened a longer name. Two untagged turns in long exchanges lost their previous guesses without a confirming named reply.

Sample C had the lowest assignment rate. Of its 4,013 unassigned quotations, 953 occupied a paragraph alone, 318 were immediately followed by “I say”, “I ask” or “I tell”, and 169 were followed by a third-person pronoun and a present-tense form of those verbs. The detector does not assign a narrator identity to “I”. Consistent colors for the recognized speakers cover only a small part of this book’s dialogue.

### KOReader measurements

KOReader v2026.07.1 rendered all four complete EPUBs under Ubuntu WSL with a fresh profile, a 720 × 960 viewport and offscreen SDL software rendering. Each timing run visited every page once in light mode. The baseline used the plugin from `97a776e`. Times are milliseconds.

| Sample | Pages | Speaker identities | Connected pairs | EPUB load | Active scan | Elapsed scan | Scan slice p95 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| A | 1,097 | 36 | 74 | 33.79 | 289.52 | 743.24 | 6.74 |
| B | 824 | 56 | 104 | 38.98 | 261.54 | 665.75 | 7.26 |
| C | 890 | 30 | 37 | 30.25 | 157.71 | 399.99 | 6.79 |
| D | 1,893 | 129 | 283 | 69.41 | 674.71 | 1,726.19 | 6.99 |

EPUB load measures CREngine’s full document load before layout. Active scan sums the time spent in the plugin’s scan callbacks. Elapsed scan includes the waits between callbacks and the test’s polling interval. Reading and local highlighting remain available during that time.

| Sample | Build | Median highlight | Highlight p95 | Median page turn | Turn p95 | Consistent color |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| A | v2.6.0 | 2.390 | 4.719 | 16.663 | 16.667 | 716 / 1,180 (60.7%) |
| A | Graph | 1.427 | 3.453 | 16.664 | 16.666 | 1,175 / 1,181 (99.5%) |
| B | v2.6.0 | 2.500 | 4.881 | 16.662 | 16.670 | 623 / 1,019 (61.1%) |
| B | Graph | 1.551 | 3.683 | 16.660 | 16.666 | 1,016 / 1,023 (99.3%) |
| C | v2.6.0 | 2.177 | 4.410 | 16.664 | 16.666 | 182 / 221 (82.4%) |
| C | Graph | 1.557 | 3.773 | 16.662 | 16.669 | 221 / 221 (100%) |
| D | v2.6.0 | 2.792 | 5.273 | 16.661 | 16.666 | 1,455 / 2,594 (56.1%) |
| D | Graph | 1.705 | 3.778 | 16.660 | 16.664 | 2,551 / 2,592 (98.4%) |

Highlight time covers the plugin’s draw call, including lookup and painting. Median highlight time fell by 40% on A, 38% on B, 28% on C and 39% on D. Page turns include navigation and a forced repaint, with the first page repainted in place. Total times stayed near the emulator’s 16.7 ms frame interval. Hardware e-reader performance remains unmeasured.

Each speaker counts once per page. For each identity appearing on multiple pages, we counted appearances in its most frequent color and divided their sum by all recurring speaker appearances. The denominators vary as assignments and aliases change.

In a separate night-mode run, every indexed highlight rectangle matched the page-local detector on all 4,704 pages. Both modes found highlighted text on 998 pages in A, 649 in B, 746 in C and 1,624 in D. The generated EPUB test independently checks actual pixels against expected colors and untouched narration.

## Previous comparison

Across the two samples, v2.6.0 assigned **65 additional quotation ranges** and retained every existing assignment from v2.5.0. Assignment rate is the share of detected ranges given a speaker. Neither sample has independent speaker labels, so these numbers cannot establish attribution accuracy.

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

## Simulated pagination method

| Private input | Spine entries | Text blocks | Simulated pages |
| --- | ---: | ---: | ---: |
| A | 65 | 8,438 | 683 |
| B | 110 | 6,249 | 546 |
| C | 67 | 4,848 | 465 |
| D | 147 | 16,024 | 1,327 |

Each simulated page benchmark used KOReader’s LuaJIT under WSL with one warm-up and five timed scans. The runner groups complete paragraphs into roughly 1,900-byte pages and retains adjacent-page history. CPU times exclude extraction, layout and painting. Physical reader latency remains unmeasured.

</details>
