"""PDF export with LibreOffice without its gap between Hangul and Latin text.

LibreOffice spaces Hangul away from digits and Latin letters ("제 27 회",
"3 곱셈") and ignores autoSpaceDE=0 in DOCX.  The file is converted to ODF
first, the default style's text-autospace is set to none, and that is
exported to PDF.  PowerPoint and Word do not add the gap.
"""

from __future__ import annotations

import subprocess
import tempfile
import zipfile
from pathlib import Path

ODF = {".docx": "odt", ".pptx": "odp"}


def to_pdf(src: Path, outdir: Path) -> Path:
    with tempfile.TemporaryDirectory() as tmp:
        tmp = Path(tmp)
        subprocess.run(["soffice", "--headless", "--convert-to", ODF[src.suffix], "--outdir", str(tmp), str(src)],
                       check=True, capture_output=True)
        odf = tmp / f"{src.stem}.{ODF[src.suffix]}"
        fixed = tmp / "fixed" / odf.name
        fixed.parent.mkdir()
        with zipfile.ZipFile(odf) as zin, zipfile.ZipFile(fixed, "w") as zout:
            for item in zin.infolist():
                data = zin.read(item.filename)
                if item.filename in ("styles.xml", "content.xml"):
                    data = data.replace(b'style:text-autospace="ideograph-alpha"', b'style:text-autospace="none"')
                zout.writestr(item, data, zipfile.ZIP_STORED if item.filename == "mimetype" else zipfile.ZIP_DEFLATED)
        outdir.mkdir(parents=True, exist_ok=True)
        subprocess.run(["soffice", "--headless", "--convert-to", "pdf", "--outdir", str(outdir), str(fixed)],
                       check=True, capture_output=True)
    return outdir / f"{src.stem}.pdf"
