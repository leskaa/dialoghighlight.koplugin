"""Exercise release selection and packaging without contacting GitHub."""
import os
from pathlib import Path
import sys
import tempfile
import unittest
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / ".github/scripts"))
from release import PLUGIN, bump, git, package, release_tag


class Releases(unittest.TestCase):
    def test_prefixes(self):
        for level, subjects in enumerate([
            ["docs: guide", "test: cases", "chore: deps", "prefix fix: bug", "feature: no"],
            ["fix: crash", "perf(reader): cache"],
            ["feat: new", "feat(menu): setting"],
            ["feat!: incompatible", "fix(api)!: remove", "refactor: change\n\nBREAKING CHANGE: old API"],
        ]):
            for subject in subjects:
                with self.subTest(subject=subject):
                    self.assertEqual(bump(subject), level)

    def test_history(self):
        with tempfile.TemporaryDirectory() as tmp:
            previous = os.getcwd()
            try:
                os.chdir(tmp)
                self.check_repository()
            finally:
                os.chdir(previous)

    def check_repository(self):
        git("init", "-q", "-b", "main")
        git("config", "user.name", "Test")
        git("config", "user.email", "test@example.invalid")
        git("config", "commit.gpgsign", "false")
        folder = Path(PLUGIN)
        folder.mkdir()
        (folder / "_meta.lua").write_text('    version = "2.6.0",\n')
        (folder / "main.lua").write_text("original")
        git("add", ".")
        git("commit", "-qm", "initial")
        with self.assertRaises(ValueError):
            release_tag("HEAD")
        for tag in ["v2.9.1", "v2.10.1", "v3.0.0-beta", "dialogue-highlight-pr-1"]:
            git("tag", tag)
        git("commit", "--allow-empty", "-qm", "docs: usage")
        self.assertIsNone(release_tag("HEAD"))
        git("switch", "-qc", "feature")
        git("commit", "--allow-empty", "-qm", "fix: typo")
        self.assertEqual(release_tag("HEAD"), "v2.10.2")
        git("commit", "--allow-empty", "-qm", "feat(reader): option")
        git("switch", "-q", "main")
        git("merge", "-q", "--no-ff", "feature", "-m", "Merge pull request #1")
        sha = git("rev-parse", "HEAD").decode().strip()
        tag = release_tag(sha)
        self.assertEqual(tag, "v2.11.0")
        git("tag", tag)
        self.assertEqual(release_tag(sha), tag)
        (folder / "main.lua").write_text("later")
        git("commit", "-qam", "feat!: new API")
        self.assertEqual(release_tag("HEAD"), "v3.0.0")
        package(sha, tag, "release.zip")
        with zipfile.ZipFile("release.zip") as archive:
            self.assertEqual(archive.read(f"{PLUGIN}/main.lua"), b"original")
            self.assertIn(b'"2.11.0"', archive.read(f"{PLUGIN}/_meta.lua"))
        self.assertIn("2.6.0", (folder / "_meta.lua").read_text())


if __name__ == "__main__":
    unittest.main()
