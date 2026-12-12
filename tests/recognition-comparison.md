# Speaker Distinction v2.4.0

The local Dune scan added **187 speaker assignments** across 6,597 identical quotation ranges. All 2,741 previous assignments retained their speaker identity. Color slots can change when additional voices are recognized.

| Measure | v2.3.0 | v2.4.0 |
| --- | ---: | ---: |
| Assigned ranges | 2,741 | 2,928 |
| Assignment rate | 41.55% | 44.38% |
| Unassigned ranges | 3,856 | 3,669 |
| Median CPU time, old build first | 640.2 ms | 412.6 ms |
| Median CPU time, new build first | 613.3 ms | 409.6 ms |
| Regression corpus, speakers enabled | 2.861 ms | 2.149 ms |
| Regression corpus, speakers disabled | 1.968 ms | 1.265 ms |

## Where the gaps remain

Each original miss appears in one group. The counts describe nearby text. Some quotation ranges contain quoted terms or reported speech without a clear speaker.

| Context in v2.3.0 | Original misses | New assignments | Still unresolved |
| --- | ---: | ---: | ---: |
| Pronoun tags and their continuations | 923 | 6 | 917 |
| Standalone quotes without attribution | 904 | 0 | 904 |
| First quote after prose | 680 | 60 | 620 |
| Later quote in the same paragraph | 579 | 28 | 551 |
| Other nearby common speech verbs | 489 | 61 | 428 |
| Quote followed by other prose | 281 | 32 | 249 |
| **Total** | **3,856** | **187** | **3,669** |

The scan grouped pronoun tags (651) and continuations (272) first, followed by bare quotes. It then checked for common speech verbs in neighboring clauses, such as *said*, *spoke*, *asked* and *called*. The remaining ranges were grouped by paragraph position and surrounding prose.

The largest gains came from named actions followed by speech tags, short gestures, resumed speech, and additional verbs such as *rumbled* and *bellowed*. The plugin still avoids resolving pronouns on turn order alone. A brief interrupted address can signal a third speaker, so it stops automatic alternation.

## Verification and limits

The scan compared paragraph and Unicode character offsets and speaker keys across builds. A manual check of 30 randomly selected additions (Python random seed 245) found 30 consistent with the nearby text. The sample is small and the book has no independently labeled answer key. The assignment rate measures coverage, not accuracy.

Both builds used the same local EPUB, 65 spine entries, 8,438 text blocks and 683 simulated pages of roughly 1,900 bytes each, keeping paragraphs intact. Each batch used KOReader’s LuaJIT under WSL with one warm-up and five timed scans. Reversing the build order gave the same assignments. The scanner now checks neighboring characters for apostrophes only at single quotes. The measurements exclude EPUB extraction, real page layout and painting. Physical e-reader latency remains unmeasured.

The separate regression benchmark uses 132 original passages and 237 quote ranges. Run it with the instructions in [README.txt](README.txt). The KOReader integration test checks that a compound tag selects the speaker’s color while the listener’s name and the action stay unhighlighted in light and night mode. The distributed tests contain no text from the Calibre EPUB.
