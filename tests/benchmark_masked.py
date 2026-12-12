"""Hide simple speaker tags in rotating folds and measure name recovery."""
import argparse
from collections import Counter, defaultdict
import re
import zipfile
from pathlib import Path

from benchmark_epub import HERE, paragraphs, scan

TAG = re.compile(r'(“[^“”]+”) ([A-Z][a-z]+) (?:said|asked|whispered|replied)\.')
PRESENT = re.compile(r'(“[^“”]+”) ([A-Z][a-z]+|I) (?:says|asks|whispers|replies|say|ask|whisper|reply)\.')
SINGLE = re.compile(r'(‘[^‘]+’) ([A-Z][a-z]+) (?:said|asked|whispered|replied)\.')


POSSESSIVE = re.compile(
    r"([A-Z][a-z]+) [a-z]+ (his|her) "
    r"(?:head|hand|arm|eye|face|shoulder|mouth|ear|lip|hair|brow|finger|chin|nose|foot|neck|cheek|leg)"
)


def pronoun_probe(lines, plugin, pattern):
    """Replace all eligible names at once while preserving the speech verbs."""
    counts = defaultdict(Counter)
    for line in lines:
        if match := POSSESSIVE.match(line):
            counts[match[1]][match[2]] += 1
    masked = lines.copy()
    expected = {}
    for i, line in enumerate(lines):
        tag = pattern.fullmatch(line)
        if not tag or tag[2] in {"He", "She", "They", "I", "Someone", "Nobody"}:
            continue
        votes = counts[tag[2]]
        if len(votes) != 1 or sum(votes.values()) < 2:
            continue
        pronoun = "he" if votes["his"] else "she"
        masked[i] = tag[1] + " " + pronoun + line[tag.end(2):]
        expected[i + 1] = tag[2].lower().encode()
    if not expected:
        print("No eligible pronoun substitutions")
        return
    correct = assigned = 0
    for index, start, _, name in scan(plugin, "\n".join(masked).encode()):
        target = expected.get(int(index))
        if target and start == b"0" and name != b"?":
            assigned += 1
            correct += target in name.split()
    print(f"{len(expected)} substitutions, {correct} correct, {assigned - correct} wrong")


def evaluate(lines, plugin, pattern=TAG):
    named = [(i, m) for i, line in enumerate(lines) if (m := pattern.fullmatch(line))
             and m[2] not in {"He", "She", "They", "Someone", "Nobody"}]
    correct = assigned = 0
    for fold in range(5):
        masked = lines.copy()
        expected = {}
        for i, match in named[fold::5]:
            masked[i] = match[1]
            expected[i + 1] = b"@narrator" if match[2] == "I" else match[2].lower().encode()
        for index, start, _, name in scan(plugin, "\n".join(masked).encode()):
            target = expected.get(int(index))
            if target and start == b"0" and name != b"?":
                assigned += 1
                correct += target in name.split()
    print(f"{len(named)} hidden tags, {assigned} assigned, {correct} matching names")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("epub", type=Path)
    parser.add_argument("--baseline", type=Path)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--single", action="store_true", help="Test single-quoted past-tense dialogue")
    mode.add_argument("--present", action="store_true", help="Test present-tense tags including I")
    parser.add_argument("--pronouns", action="store_true", help="Replace names with inferred pronouns")
    args = parser.parse_args()
    with zipfile.ZipFile(args.epub) as book:
        lines = list(paragraphs(book))
    pattern = PRESENT if args.present else SINGLE if args.single else TAG
    run = pronoun_probe if args.pronouns else evaluate
    if args.baseline:
        run(lines, args.baseline, pattern)
    run(lines, HERE.parent / "dialoghighlight.koplugin", pattern)
