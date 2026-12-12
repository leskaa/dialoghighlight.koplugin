# Speaker Distinction 2.3.0 comparison

The local Dune EPUB scan covered 65 spine entries, 8,438 text blocks and 6,597 identical quotation ranges. Each build processed the same 683 simulated pages in reading order. The test grouped complete paragraphs into roughly 1,900-byte pages and retained adjacent-page history.

| Measure | 2.2.1 | 2.3.0 |
| --- | ---: | ---: |
| Assigned quotes | 2,696 | 2,741 |
| Unassigned quotes | 3,901 | 3,856 |
| Assignment rate | 40.87% | 41.55% |
| Median CPU time | 619.8 ms | 630.8 ms |
| Observed CPU time range | 611.2–638.9 ms | 619.4–662.4 ms |

The new version added 45 assignments, including continuations and subsequent inferred turns. No existing assignment changed or disappeared. These counts measure coverage. The book has no independently labeled speaker identities for measuring accuracy.

Each build ran one warm-up and five timed scans with KOReader’s LuaJIT under WSL on the same computer. The timing covers text scanning, attribution and color assignment with simulated layout. It excludes EPUB extraction and screen painting. The observed ranges overlap. Physical e-reader timing may differ.

The regression suite uses original passages and the KOReader integration test uses a separate sample EPUB. No Calibre book text is included.
