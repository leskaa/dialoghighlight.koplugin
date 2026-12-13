# Dialogue Highlight for KOReader

[![CI](https://github.com/leskaa/dialoghighlight.koplugin/actions/workflows/dialogue-highlight.yml/badge.svg?branch=main)](https://github.com/leskaa/dialoghighlight.koplugin/actions/workflows/dialogue-highlight.yml) [![Latest release](https://img.shields.io/github/v/release/leskaa/dialoghighlight.koplugin)](https://github.com/leskaa/dialoghighlight.koplugin/releases/latest) [![Line coverage](https://raw.githubusercontent.com/leskaa/dialoghighlight.koplugin/coverage-badge/coverage.svg)](https://github.com/leskaa/dialoghighlight.koplugin/actions/workflows/dialogue-highlight.yml?query=branch%3Amain)

Dialogue Highlight automatically shades quoted speech and lines that begin with a dialogue dash in reflowable books such as EPUBs. The tint follows the words as they wrap and continue onto the next page. It works in light and night mode and keeps your book and saved annotations intact.

![Pastel blue dialogue highlighting in light and night mode](docs/screenshots/koreader-dialogue-preview.png)

The default is pastel blue at 70% opacity. Choose from six pastels and three greys. On monochrome screens, the tints appear in grey. Detection uses punctuation, so results depend on how the book marks dialogue. Fixed-layout PDFs are outside the plugin’s scope.

[Compare the original eight presets](docs/screenshots/koreader-preset-preview.png)

## Speaker Distinction (Experimental)

Turn on **Speaker Distinction (Experimental)** under **Tools → Dialogue highlight**. The option is off by default. The plugin assigns each recognized speaker a preferred pastel for the whole book. When the speaker is unclear, the plugin uses your **Fallback color**.

When you open a book with this option enabled, KOReader scans the text in short steps while you read. Highlighting starts immediately using nearby dialogue. Once the scan finishes, the page refreshes with the book’s speaker colors. The index stays in memory until you close the book or turn off the feature. It contains text positions and speaker information. No book text is sent anywhere.

The plugin gives different colors to speakers who often talk to each other. Speakers in separate scenes can share a color. When two speakers with the same color appear together, the plugin can temporarily move one to a free pastel. With more than six speakers on a page, some colors must repeat.

These KOReader screenshots show an unabridged passage from the Plaza Hotel scene in [Chapter VII of F. Scott Fitzgerald’s *The Great Gatsby*](https://www.gutenberg.org/ebooks/64317) at 70% opacity.

Jordan appears in blue, Daisy in mint, Tom in lilac, Gatsby in rose and Nick in peach. The plugin assigned a speaker to nine of the ten quotations. Jordan’s “Excuse me” uses the fallback color.

| Light mode | Night mode |
| --- | --- |
| ![Five speakers highlighted in the Plaza Hotel scene in light mode](docs/screenshots/gatsby-light.png) | ![The same passage with five speaker colors in night mode](docs/screenshots/gatsby-night.png) |

The plugin checks up to 96 characters on each side of a quote. It recognizes tags such as “Dr. Vale whispered” and “asked Mara quietly,” including tags that interrupt a sentence. It can connect a short name to a unique full name across chapters. Shared surnames and pronouns can be ambiguous. During the scan, the plugin checks up to eight paragraphs in each direction for alternating replies between familiar speakers. A nearby conflicting turn or a direct address to the proposed speaker can block the guess. This works best when two people reliably take turns.

The full scan recognizes first-person speech tags such as *“Ready?” I ask* and present-tense actions such as *Jo nods. “Yes.”* Repeated first-person actions help the scan identify the viewpoint. A narrator who introduces themselves by name in the narration can receive that character’s color. Unnamed narrators share a fallback identity. The word “I” inside a quotation alone does not identify the narrator.

The detector also recognizes some capitalized titles such as “the Duke” and “the Baron.” It treats each title as a separate identity and may give the same character a different color when the book switches between a title and a personal name.

It can follow a speaker through a short gesture, as in *“Wait,” Jo said. They nodded. “Now.”* It also recognizes compound tags such as *Nell glanced at Ada, said: “Coffee.”* When a single gesture introduces a complete line, the plugin can use that clue for the line itself without using it to guess who speaks next.

The scan can also follow a descriptive tag such as *the guard said* or *his mother asked* when it repeats within an exchange or connects two parts of a line. A paragraph without dialogue resets those labels. They do not teach the detector who a pronoun refers to. Two people described the same way in a single exchange may still share a color.

### Pronoun resolution

For tags like “he said,” “she asked,” or “they replied,” one local rule requires four points of evidence. A single named subject performing a recognized action in the same paragraph earns four points. For example, in *Theo nodded. “Follow me,” he said*, Theo gets the line. A matching pronoun learned from a named tag and nearby narration, or suggested by a title such as “the Duke,” earns three points. A consistent turn in a two-person exchange or continuation within a paragraph adds one.

After the scan, the plugin can use evidence from other chapters to resolve an unclear pronoun. It needs at least two observations for a speaker with 90% agreement. To choose between two recently named speakers, it looks for repeated interactions and distinct pronoun cues. When only one speaker was named recently, the scan can look ahead up to three paragraphs for a familiar conversation partner. A break in the exchange, a third recent voice or weak evidence blocks that guess. A later pass scores matching names in dialogue and narration up to ten paragraphs away. It requires a clear lead over competing candidates and skips visible scene separators. The fallback color remains available for unresolved lines. These rules can still misidentify a speaker, especially when several characters share a pronoun or a speaker takes two turns in a row.

The detector can also use possessive clues such as *Nell said, her voice low* to distinguish two recently named speakers. It looks back up to four paragraphs for the pair. It can follow short actions between quotes, as in *Jo said, “Yes.” She paused. “Now.”*

### Scene context

The scan uses chapter headings and scene separators to limit which characters it considers. It can connect descriptions such as *Nell, the captain,* to a known speaker or identify a relative from an explicit introduction. Conflicting introductions disable that association. Unmarked scene changes and ambiguous family references can still cause errors.

For a two-person conversation, the scan scores possible sequences of replies in both directions. A split quotation counts as one turn. The scan can leave a line unresolved when two interpretations score equally. These calculations run during indexing. Turning pages uses the resulting speaker assignments.

## Settings

![KOReader menu with Speaker Distinction enabled, fallback color options, and the opacity control](docs/screenshots/koreader-settings-preview.png)

[Browse screenshots](docs/screenshots/)

## Installation

1. Download [dialoghighlight.koplugin.zip](https://github.com/leskaa/dialoghighlight.koplugin/releases/latest/download/dialoghighlight.koplugin.zip) and extract it. To install from source, use the [plugin folder](dialoghighlight.koplugin/) directly.
2. Copy the extracted `dialoghighlight.koplugin` folder into your KOReader `plugins/` directory. On Kobo, this is usually `.adds/koreader/plugins/`. When updating, replace the earlier `dialoghighlight.koplugin` folder.
3. If you installed the original `2-faint-blue-dialog-highlight.lua` popup patch, disable it in Patch Management or remove it from KOReader’s `patches/` folder.
4. Restart KOReader and open a book. Go to **Tools → Dialogue highlight** to toggle the effect, choose a preset, or change opacity.

The installed structure should look like this:

```text
plugins/
└── dialoghighlight.koplugin/
    ├── LICENSE
    ├── _meta.lua
    ├── dialoghighlight_graph.lua
    ├── dialoghighlight_scenes.lua
    ├── dialoghighlight_speakers.lua
    ├── dialoghighlight_text.lua
    └── main.lua
```

## Tests and benchmarks

GitHub Actions runs unit tests and a Docker-based KOReader EPUB integration test on every push and pull request. Each plugin source file must reach 80% line coverage. The integration test checks the book scan, speaker colors and unchanged narration across page turns and jumps in light and night mode. Run it on macOS, Windows or Linux with `python3 tests/integration/run.py` (`py -3 tests/integration/run.py` on Windows).

[Run the tests locally](tests/README.md) · [View benchmark results](tests/RESULTS.md)

## Releases

When **@leskaa** merges a PR into `main`, the [release workflow](.github/workflows/dialogue-highlight-release.yml) checks non-merge commits since the highest reachable stable `vMAJOR.MINOR.PATCH` tag. The largest change determines a single version bump.

| Commit example | Bump | From v2.6.0 |
| --- | --- | --- |
| `fix: handle nested quotes` or `perf(reader): cache results` | Patch | v2.6.1 |
| `feat(menu): add a preset` | Minor | v2.7.0 |
| `feat!: replace settings` or a `BREAKING CHANGE:` footer | Major | v3.0.0 |
| `docs:`, `test:`, `chore:` or unrecognized prefixes alone | None | No release |

For squash merges, put the prefix in the final squash commit title. Unmerged closures and merges by other accounts skip release jobs. Direct pushes run CI and count toward the next merged PR. The workflow packages the merged commit and stamps the numeric version into the ZIP’s `_meta.lua`. The source file stays unchanged.

Publication waits for the unit and integration jobs to pass on the merged commit. GitHub generates the release notes. Install the attached `dialoghighlight.koplugin.zip` for the versioned build.

## License

Dialogue Highlight and its tests are licensed under the [GNU Affero General Public License, version 3](LICENSE) (AGPL-3.0-only).
