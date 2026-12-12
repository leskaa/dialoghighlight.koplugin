# Speaker Distinction v2.6.0

| Local Calibre EPUB | v2.5.0 | v2.6.0 | Added | Median CPU time, baseline first | Median CPU time, update first |
| --- | ---: | ---: | ---: | ---: | ---: |
| The Lost Metal, 5,510 ranges | 2,979 (54.07%) | 3,028 (54.95%) | 49 | 311.9 → 286.7 ms | 308.2 → 286.8 ms |
| Dune, 6,597 ranges | 2,939 (44.55%) | 2,955 (44.79%) | 16 | 413.2 → 398.4 ms | 453.0 → 392.4 ms |

Both timing columns show v2.5.0 → v2.6.0. Each build ran one warm-up and five timed passes per order under WSL with KOReader’s LuaJIT. The runner simulated 546 and 683 pages respectively. It excludes EPUB extraction, real layout and painting. Physical e-reader timings remain unknown. Follow the [benchmark instructions](lost-metal.md#reproduce-the-benchmark) with a v2.5.0 baseline folder.

All quote boundaries and preexisting speaker identities matched across builds in both orders. These are assignment rates. Neither book has independently verified speaker labels. New assignments may still be wrong.

## The Lost Metal

| Context of v2.5.0 misses | Original | Added | Remaining |
| --- | ---: | ---: | ---: |
| Pronoun tags | 615 | 14 | 601 |
| Continuations of pronoun tags | 374 | 12 | 362 |
| Later quote in a paragraph | 487 | 23 | 464 |
| Standalone quote | 445 | 0 | 445 |
| First quote after prose | 265 | 0 | 265 |
| Other common speech verbs | 239 | 0 | 239 |
| Quote followed by other prose | 106 | 0 | 106 |

Of the 615 unresolved pronoun tags, 524 had no preceding prose between the paragraph start or previous quotation and the current quote. The detector can use a nearby possessive clue, two coordinated actions by one subject, or a brief gesture between lines. It avoids treating a preceding paragraph’s subject as the speaker. New action-based matches cannot start chains of guessed turns. Dune gained one pronoun tag and 15 later quotations.

The regression suite adds 16 original passages, including conflicting pronouns, multiple speakers, intervening narration and scene breaks. Its 172 passages contain 330 quotation ranges. No Calibre text is distributed.
