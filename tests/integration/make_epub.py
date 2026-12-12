from pathlib import Path
import sys
from zipfile import ZIP_DEFLATED, ZIP_STORED, ZipFile


def make_epub(destination):
    chapter = Path(__file__).with_name("book.xhtml")
    with ZipFile(destination, "w", ZIP_DEFLATED) as book:
        book.writestr("mimetype", "application/epub+zip", compress_type=ZIP_STORED)
        book.writestr("META-INF/container.xml", """<?xml version="1.0"?>
<container xmlns="urn:oasis:names:tc:opendocument:xmlns:container" version="1.0">
  <rootfiles><rootfile full-path="book.opf" media-type="application/oebps-package+xml"/></rootfiles>
</container>""")
        book.writestr("book.opf", """<?xml version="1.0"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:identifier id="id">urn:uuid:b9ee471f-51af-4644-92ef-75258197bf16</dc:identifier>
    <dc:title>The Last Lantern</dc:title><dc:language>en</dc:language>
    <meta property="dcterms:modified">2026-12-10T00:00:00Z</meta>
  </metadata>
  <manifest>
    <item id="chapter" href="book.xhtml" media-type="application/xhtml+xml"/>
    <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
  </manifest>
  <spine><itemref idref="chapter"/></spine>
</package>""")
        book.writestr("nav.xhtml", """<?xml version="1.0"?>
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
  <head><title>Contents</title></head>
  <body><nav epub:type="toc"><ol><li><a href="book.xhtml">The Last Lantern</a></li></ol></nav></body>
</html>""")
        book.write(chapter, "book.xhtml")


if __name__ == "__main__":
    make_epub(sys.argv[1])
