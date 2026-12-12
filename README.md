# Dialogue Highlight for KOReader

[![CI](https://github.com/leskaa/dialoghighlight.koplugin/actions/workflows/dialogue-highlight.yml/badge.svg?branch=main)](https://github.com/leskaa/dialoghighlight.koplugin/actions/workflows/dialogue-highlight.yml) [![Latest release](https://img.shields.io/github/v/release/leskaa/dialoghighlight.koplugin)](https://github.com/leskaa/dialoghighlight.koplugin/releases/latest) [![Line coverage](https://raw.githubusercontent.com/leskaa/dialoghighlight.koplugin/coverage-badge/coverage.svg)](https://github.com/leskaa/dialoghighlight.koplugin/actions/workflows/dialogue-highlight.yml?query=branch%3Amain)

Dialogue Highlight automatically shades quoted speech and lines that begin with a dialogue dash in reflowable books such as EPUBs. The tint follows the words as they wrap and continue onto the next page. It works in light and night mode and keeps your book and saved annotations intact.

![Pastel blue dialogue highlighting in light and night mode](docs/screenshots/koreader-dialogue-preview.png)

The default is pastel blue at 70% opacity. Choose from five pastels and three greys. On monochrome screens, the tints appear in grey. Detection uses punctuation, so results depend on how the book marks dialogue. Fixed-layout PDFs are outside the plugin’s scope.

[Compare all eight presets](docs/screenshots/koreader-preset-preview.png)

## Speaker Distinction (Experimental)

Turn on **Speaker Distinction (Experimental)** under **Tools → More tools → Dialogue highlight**. The option is off by default. Identified speakers keep their colors across adjacent pages. When the speaker is unclear, the plugin uses your **Fallback color**.

These screenshots show the same sample EPUB in KOReader at 70% opacity. Mara speaks in blue, Theo in mint, Nell in lilac, Finn in rose, and Ada in peach. Notice how Ada’s two lines keep the same color on either side of “Ada said.”

| Light mode | Night mode |
| --- | --- |
| ![Five speakers highlighted in pastel colors on a white page](docs/screenshots/speakers-light.png) | ![The same five speakers with subtle tints on a black page](docs/screenshots/speakers-night.png) |

The plugin checks up to 96 characters on each side of a quote. It recognizes tags such as “Dr. Vale whispered” and “asked Mara quietly,” including tags that interrupt a sentence. It matches first or last names to a unique nearby full name. Shared surnames and pronouns can be ambiguous. It guesses up to four untagged turns in a two-person exchange and stops guessing when a third speaker joins.

The detector also recognizes some capitalized titles such as “the Duke” and “the Baron.” It treats each title as a local speaker and may give the same character a different color when the book switches between a title and a personal name.

It can follow a speaker through a short gesture, as in *“Wait,” Jo said. They nodded. “Now.”* It also recognizes compound tags such as *Nell glanced at Ada, said: “Coffee.”* When a single gesture introduces a complete line, the plugin can use that clue for the line itself without using it to guess who speaks next.

### Pronoun resolution

For tags like “he said,” “she asked,” or “they replied,” the plugin requires four points of evidence. A single named subject performing a recognized action in the same paragraph earns four points. For example, in *Theo nodded. “Follow me,” he said*, Theo gets the line. A matching pronoun learned from a named tag and nearby narration, or suggested by a title such as “the Duke,” earns three points. A consistent turn in a two-person exchange or continuation within a paragraph adds one.

Conflicting cues or insufficient evidence leave the line in the fallback color. The plugin clears learned associations after a break in the dialogue. It uses local rules and does not build a book-wide character database.

The detector can also use possessive clues such as *Nell said, her voice low* to distinguish two recently named speakers. It looks back up to four paragraphs for the pair. It can follow short actions between quotes, as in *Jo said, “Yes.” She paused. “Now.”*

## Settings

![KOReader menu with Speaker Distinction enabled, fallback color options, and the opacity control](docs/screenshots/koreader-settings-preview.png)

[Browse screenshots](docs/screenshots/)

## Installation

1. Download [dialoghighlight.koplugin.zip](https://github.com/leskaa/dialoghighlight.koplugin/releases/latest/download/dialoghighlight.koplugin.zip) and extract it. To install from source, use the [plugin folder](dialoghighlight.koplugin/) directly.
2. Copy the extracted `dialoghighlight.koplugin` folder into your KOReader `plugins/` directory. On Kobo, this is usually `.adds/koreader/plugins/`. When updating, replace the earlier `dialoghighlight.koplugin` folder.
3. If you installed the original `2-faint-blue-dialog-highlight.lua` popup patch, disable it in Patch Management or remove it from KOReader’s `patches/` folder.
4. Restart KOReader and open a book. Go to **Tools → More tools → Dialogue highlight** to toggle the effect, choose a preset, or change opacity.

The installed structure should look like this:

```text
plugins/
└── dialoghighlight.koplugin/
    ├── LICENSE
    ├── _meta.lua
    ├── dialoghighlight_speakers.lua
    ├── dialoghighlight_text.lua
    └── main.lua
```

## Tests and benchmarks

GitHub Actions runs unit tests and a KOReader EPUB integration test on every push and pull request. Each plugin source file must reach 80% line coverage. The integration test checks dialogue, narration and speaker colors across page turns in light and night mode.

[Run the tests locally](tests/README.md) · [View benchmark results](tests/RESULTS.md)

## Releases

When a PR merges into `main`, the [release workflow](.github/workflows/dialogue-highlight-release.yml) checks non-merge commits since the highest reachable stable `vMAJOR.MINOR.PATCH` tag. The largest change determines a single version bump.

| Commit example | Bump | From v2.6.0 |
| --- | --- | --- |
| `fix: handle nested quotes` or `perf(reader): cache results` | Patch | v2.6.1 |
| `feat(menu): add a preset` | Minor | v2.7.0 |
| `feat!: replace settings` or a `BREAKING CHANGE:` footer | Major | v3.0.0 |
| `docs:`, `test:`, `chore:` or unrecognized prefixes alone | None | No release |

For squash merges, put the prefix in the final squash commit title. Direct pushes run CI and count toward the next merged PR. The workflow packages the merged commit and stamps the numeric version into the ZIP’s `_meta.lua`. The source file stays unchanged.

Publication waits for the unit and integration jobs to pass on the merged commit. GitHub generates the release notes. Install the attached `dialoghighlight.koplugin.zip` for the versioned build.

## License

Dialogue Highlight and its tests are licensed under the [GNU Affero General Public License, version 3](LICENSE) (AGPL-3.0-only).
