#!/usr/bin/env python3
"""Write the speaker notes of the deck as the narration script (markdown).

  python3 extract_script.py NEXUS_2차_발표.pptx NEXUS_2차_발표대본.md

Each slide gets its title and notes, with a reading-time estimate at
5.2 syllables per second (Hangul syllables, plus two per number or word).
"""

import re
import sys

from pptx import Presentation
from pptx.enum.shapes import PP_PLACEHOLDER

RATE = 5.2


def syllables(text: str) -> int:
    return (len(re.findall(r"[가-힣]", text)) + 2 * len(re.findall(r"[0-9][0-9.,]*", text))
            + 2 * len(re.findall(r"[A-Za-z]+", text)))


def main() -> None:
    deck, out = sys.argv[1], sys.argv[2]
    pres = Presentation(deck)
    lines = ["# NEXUS 2차 발표 대본", "",
             "발표자료 슬라이드 노트를 그대로 옮긴 녹화용 대본입니다. "
             f"시간은 초당 {RATE}음절로 읽었을 때의 추정입니다.", ""]
    total = 0.0
    for number, slide in enumerate(pres.slides, 1):
        titles = [sh for sh in slide.placeholders
                  if sh.placeholder_format.type in (PP_PLACEHOLDER.TITLE, PP_PLACEHOLDER.CENTER_TITLE)]
        title = titles[0].text_frame.text.replace("\n", " ") if titles else ""
        notes = slide.notes_slide.notes_text_frame.text.strip() if slide.has_notes_slide else ""
        seconds = syllables(notes) / RATE
        total += seconds
        lines += [f"## {number}. {title}  (약 {seconds:.0f}초)", "", notes, ""]
    lines.insert(4, f"전체 약 {total / 60:.1f}분, 슬라이드 {len(pres.slides)}장.")
    lines.insert(5, "")
    with open(out, "w", encoding="utf-8") as handle:
        handle.write("\n".join(lines))
    print(f"{len(pres.slides)} slides, about {total / 60:.1f} min")


if __name__ == "__main__":
    main()
