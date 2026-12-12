"""Compare speaker assignments on a local unencrypted EPUB without saving book text."""
import argparse
import os
import posixpath
import subprocess
import zipfile
from pathlib import Path
from urllib.parse import unquote
from xml.etree import ElementTree as ET

HERE = Path(__file__).resolve().parent
BLOCKS = {"p", "h1", "h2", "h3", "li", "blockquote", "div"}


def paragraphs(book):
    container = ET.fromstring(book.read("META-INF/container.xml"))
    path = container.find(".//{*}rootfile").get("full-path")
    root = ET.fromstring(book.read(path))
    files = {e.get("id"): posixpath.normpath(posixpath.join(
        posixpath.dirname(path), unquote(e.get("href")))) for e in root.findall(".//{*}item")}
    spine = root.findall(".//{*}itemref")
    print(f"{len(spine)} spine entries")
    for item in spine:
        doc = ET.fromstring(book.read(files[item.get("idref")]))
        for node in doc.iter():
            if node.tag.split("}")[-1] in BLOCKS and not any(
                child is not node and child.tag.split("}")[-1] in BLOCKS for child in node.iter()
            ):
                yield " ".join("".join(node.itertext()).split())


def scan(plugin, data):
    run = subprocess.run([os.environ.get("LUAJIT", "luajit"), HERE / "scan.lua", plugin],
                         input=data, stdout=subprocess.PIPE, check=True)
    rows = [row.split(b"\t") for row in run.stdout.splitlines()]
    if not rows:
        raise ValueError("No quotation ranges found")
    print(f"{plugin}: {sum(row[-1] != b'?' for row in rows)/len(rows):.2%} assigned")
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("epub", type=Path)
    parser.add_argument("--baseline", type=Path, help="Older .koplugin folder")
    args = parser.parse_args()
    with zipfile.ZipFile(args.epub) as book:
        data = ("\n".join(paragraphs(book)) + "\n").encode()
    current = HERE.parent / "dialoghighlight.koplugin"
    if not args.baseline:
        scan(current, data)
        return
    old = scan(args.baseline, data)
    new = scan(current, data)
    if new != scan(current, data) or old != scan(args.baseline, data):
        raise ValueError("Repeat scans produced different results")
    if len(old) != len(new) or any(a[:3] != b[:3] for a, b in zip(old, new)):
        raise ValueError("Quote boundaries differ between versions")
    changes = [(a[-1], b[-1]) for a, b in zip(old, new) if a[-1] != b[-1]]
    added = sum(a == b"?" for a, b in changes)
    lost = sum(b == b"?" for a, b in changes)
    print(f"Added {added}, lost {lost}, reassigned {len(changes)-added-lost}")


if __name__ == "__main__":
    main()
