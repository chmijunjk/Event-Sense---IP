import sys
import zipfile
from pathlib import Path
from xml.etree import ElementTree as ET

W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
EP = "http://schemas.openxmlformats.org/officeDocument/2006/extended-properties"
NS = {"w": W, "ep": EP}


def inspect(path: Path) -> None:
    with zipfile.ZipFile(path) as archive:
        app = ET.fromstring(archive.read("docProps/app.xml"))
        document = ET.fromstring(archive.read("word/document.xml"))
        pages = app.find("ep:Pages", NS)
        media = [name for name in archive.namelist() if name.startswith("word/media/")]

        print(f"===== {path.name} =====")
        print(f"PagesProp={pages.text if pages is not None else 'unknown'}")
        print(f"lastRendered={len(document.findall('.//w:lastRenderedPageBreak', NS))}")
        print(f"explicitPageBreaks={len(document.findall('.//w:br', NS))}")
        print(f"mediaFiles={len(media)}")
        for name in media:
            info = archive.getinfo(name)
            print(f"MEDIA\t{name}\t{info.file_size}")

        body = document.find("w:body", NS)
        page = 1
        buffers = {page: []}
        for block in list(body):
            if block.tag == f"{{{W}}}sectPr":
                continue
            pieces = []
            for node in block.iter():
                if node.tag == f"{{{W}}}lastRenderedPageBreak":
                    if pieces:
                        buffers.setdefault(page, []).append("".join(pieces).strip())
                        pieces = []
                    page += 1
                    buffers.setdefault(page, [])
                elif node.tag == f"{{{W}}}br" and node.attrib.get(f"{{{W}}}type") == "page":
                    if pieces:
                        buffers.setdefault(page, []).append("".join(pieces).strip())
                        pieces = []
                    page += 1
                    buffers.setdefault(page, [])
                elif node.tag == f"{{{W}}}t" and node.text:
                    pieces.append(node.text)
                elif node.tag == f"{{{W}}}tab":
                    pieces.append("\t")
            text = "".join(pieces).strip()
            if text:
                buffers.setdefault(page, []).append(text)

        for number in sorted(buffers):
            print(f"\n--- PAGE {number} ---")
            for text in buffers[number]:
                print(text)


if __name__ == "__main__":
    for argument in sys.argv[1:]:
        inspect(Path(argument))
