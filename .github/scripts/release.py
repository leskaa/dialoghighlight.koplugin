"""Calculate a stable release from committed history and package its exact tree."""
import io
import os
import re
import subprocess
import sys
import zipfile

PLUGIN = "dialoghighlight.koplugin"
TAG = re.compile(r"v(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)", re.ASCII)
HEADER = re.compile(r"([a-z][a-z0-9-]*)(?:\([^()\n]+\))?(!)?:[ \t]+\S")


def git(*args):
    return subprocess.check_output(["git", *args])


def bump(message):
    header = HEADER.match(message)
    if re.search(r"^BREAKING[ -]CHANGE:[ \t]+\S", message, re.M):
        return 3
    if not header:
        return 0
    if header[2]:
        return 3
    return {"feat": 2, "fix": 1, "perf": 1}.get(header[1], 0)


def release_tag(sha):
    tags = git("tag", "--merged", sha).decode().splitlines()
    versions = {tuple(map(int, m.groups())): tag for tag in tags if (m := TAG.fullmatch(tag))}
    if not versions:
        raise ValueError("No reachable stable vMAJOR.MINOR.PATCH tag")
    major, minor, patch = max(versions)
    base = versions[max(versions)]
    if git("rev-list", "-1", base).decode().strip() == sha:
        return base
    messages = git("log", "--no-merges", "-z", "--format=%B", f"{base}..{sha}")
    level = max(map(bump, messages.decode(errors="replace").split("\0")))
    if level == 3:
        return f"v{major + 1}.0.0"
    if level == 2:
        return f"v{major}.{minor + 1}.0"
    if level == 1:
        return f"v{major}.{minor}.{patch + 1}"
    return None


def package(sha, tag, path):
    archive = git("archive", "--format=zip", sha, PLUGIN)
    with zipfile.ZipFile(io.BytesIO(archive)) as source, zipfile.ZipFile(path, "w") as out:
        source.getinfo(f"{PLUGIN}/main.lua")
        metadata = f"{PLUGIN}/_meta.lua"
        source.getinfo(metadata)
        for entry in source.infolist():
            data = source.read(entry)
            if entry.filename == metadata:
                data, count = re.subn(rb'(?m)^([ \t]*version\s*=\s*)"[^"]+"',
                                      rb'\g<1>"' + tag[1:].encode() + b'"', data)
                if count != 1:
                    raise ValueError("Expected one plugin version field")
            out.writestr(entry, data)


if __name__ == "__main__":
    sha = os.environ["MERGE_SHA"]
    tag = release_tag(sha)
    if tag:
        package(sha, tag, sys.argv[1])
        with open(os.environ["GITHUB_OUTPUT"], "a") as output:
            print(f"tag={tag}", file=output)
        print(f"Packaged {tag} from {sha}")
    else:
        print("No release-worthy commits since the last stable tag.")
