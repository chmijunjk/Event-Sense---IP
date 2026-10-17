#!/usr/bin/env python3
"""Write the one-page submission guide (ID, team, result folder layout).

  python3 make_guide.py          # NEXUS_2차_제출안내.docx and .pdf (LibreOffice, lo_pdf.py)

The numbers in RESULTS come from the final server run
(04_RTL보완/server/results) and the official-recording logs
(04_RTL보완/results/official).  Edit them here, not in the DOCX.
"""

from __future__ import annotations

import subprocess
from pathlib import Path

from docx import Document
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Mm, Pt, RGBColor

from lo_pdf import to_pdf

HERE = Path(__file__).resolve().parent
OUT = HERE / "NEXUS_2차_제출안내.docx"
FONT = "맑은 고딕"
NAVY = RGBColor(0x1F, 0x3A, 0x5F)
GREY = RGBColor(0x5A, 0x64, 0x73)

INFO = [
    ("ID", "aiasic26410 (대회 서버 계정)"),
    ("팀명", "NEXUS"),
    ("과제", "디지털 2차 과제: DVS 이벤트를 world memory 주소로 매핑하는 회로 (DELTA AER World Mapper)"),
    ("제출 파일", "NEXUS_2차_결과물.zip (발표자료와 발표 영상 포함, 구성은 아래 표)"),
]

FOLDERS = [
    ("00_제출안내_NEXUS.pdf", "이 안내문", "—"),
    ("01_발표자료", "발표자료(PPT 18쪽), 발표 대본, 발표 영상(10분)", "최종 발표자료"),
    ("02_회로도", "최종 RTL(SystemVerilog 4개: 패킷 디코더, 프레임 동기 방향 레지스터, 3곱셈 좌표 변환기, top), "
                 "블록도 4장, 합성 gate-level 넷리스트", "회로도"),
    ("03_기능점검", "테스트벤치 2개와 Xcelium RTL 로그, 공식 녹화 3개 전체(이벤트 2억 5,019만 개)를 비트 모델과 "
                   "비교한 로그, world map 결과 그림", "기능 점검 결과"),
    ("04_합성", "Genus 보고서(QoR, 면적, 블록별 면적, 타이밍, 전력, 게이트 구성), SDC, 로그", "자체 면적, 전력소모"),
    ("05_Layout", "GDS, DEF, 배치배선 그림(layout.png), post-route 넷리스트·SDF, "
                 "Innovus 보고서(setup·hold 타이밍, DRC, 연결 검사, 면적, 전력)", "Layout, 자체 면적, 전력소모"),
    ("06_PostSim", "배선 후 넷리스트+SDF 시뮬레이션: slow 코너(MTM MAXIMUM)와 fast 코너(MINIMUM) 로그, "
                  "기대 출력과의 비트 비교 결과", "Po-Sim 결과"),
    ("07_설계분석", "서버 실행 결과 요약(summary.txt), 설계 설명(방향값 프레임 동기, 면적 축소, 검증), "
                   "서버 흐름, world map 처리 과정", "설계 결과 분석 자료"),
    ("08_재현스크립트", "서버에서 그대로 실행하는 묶음(RTL, 테스트벤치, Genus·Innovus·Xcelium 스크립트, 입력 벡터), "
                     "비트 모델과 world map 스크립트", "재현용"),
    ("MANIFEST.txt", "모든 파일의 크기와 SHA-256", "—"),
]

RESULTS = [
    ("동작 주파수", "200 MHz (setup: slow_vdd1v0 코너, hold: fast_vdd1v0·slow 코너)"),
    ("셀 면적", "합성 10,352.7 µm² (셀 3,976개, 플립플롭 558개) · 배치배선 11,572.3 µm² (인스턴스 4,482개, 밀도 69.3%)"),
    ("타이밍", "setup WNS +0.028 ns · hold WNS +0.009 ns · 위반 경로 0 (배치배선 후)"),
    ("물리 검증", "DRC 0 · 연결 검사 0"),
    ("전력", "0.981 mW (Innovus, vectorless, 200 MHz)"),
    ("처리율", "디코더 포함 150.4~152.4 MEvents/s (200 MHz, 공식 녹화 3개, 평균 입력의 약 2.8배)"),
    ("기능", "공식 녹화 3개, 이벤트 2억 5,019만 개의 출력이 비트 모델과 일치"),
    ("Post-sim", "공식 롤 녹화 12프레임(이벤트 979,607개): slow·fast 코너 모두 출력 비트 일치, 타이밍 위반 0, "
                 "SDF 타이밍 체크 89.1% 적용 (나머지 361개는 리셋 해제 hold 체크로, 모델 기본값으로 검사)"),
]

RERUN = [
    ("서버", "08_재현스크립트/04_RTL보완 폴더를 2차 프로젝트 폴더(pdk 폴더가 있는 곳) 아래에 복사하고 "
            "csh server/run_flow.csh all rtl_area 를 실행합니다. RTL 시뮬레이션, Genus, Innovus, "
            "post-sim(slow·fast), 요약이 차례로 돌고 결과는 reports/rtl_area/summary.txt에 모입니다. "
            "제출한 결과의 서버 원본: /home/data/aiasic26410/nexus_aer_2026_phase2/fs_rev2/reports/rtl_area"),
    ("PC", "08_재현스크립트/03_월드맵/scripts에서 python3 run_rtl.py <공식 녹화.zip> --design frame_sync_area "
           "--cfg ../results/<녹화>/<녹화>_cfg.csv 를 실행하면 Verilator로 RTL을 돌려 비트 모델과 비교합니다."),
]


def set_font(run, size: float, bold: bool = False, color: RGBColor | None = None) -> None:
    run.font.name = FONT
    run.font.size = Pt(size)
    run.font.bold = bold
    if color is not None:
        run.font.color.rgb = color
    rpr = run._element.get_or_add_rPr()
    rpr.get_or_add_rFonts().set(qn("w:eastAsia"), FONT)


def para(container, text: str = "", size: float = 9, bold: bool = False, color=None,
         before: float = 0, after: float = 0, align=None):
    p = container.add_paragraph()
    p.paragraph_format.space_before = Pt(before)
    p.paragraph_format.space_after = Pt(after)
    p.paragraph_format.line_spacing = 1.08
    if align is not None:
        p.alignment = align
    if text:
        set_font(p.add_run(text), size, bold, color)
    return p


def shade(cell, fill: str) -> None:
    tc_pr = cell._element.get_or_add_tcPr()
    shd = OxmlElement("w:shd")
    shd.set(qn("w:val"), "clear")
    shd.set(qn("w:color"), "auto")
    shd.set(qn("w:fill"), fill)
    tc_pr.append(shd)


def borders(table, color: str = "B8C4D2") -> None:
    tbl_pr = table._element.tblPr
    b = OxmlElement("w:tblBorders")
    for edge in ["top", "left", "bottom", "right", "insideH", "insideV"]:
        e = OxmlElement(f"w:{edge}")
        e.set(qn("w:val"), "single")
        e.set(qn("w:sz"), "4")
        e.set(qn("w:color"), color)
        b.append(e)
    tbl_pr.append(b)


def table(doc, rows, widths_mm, header=None, size: float = 9.2, first_bold: bool = True):
    all_rows = ([header] if header else []) + rows
    t = doc.add_table(rows=len(all_rows), cols=len(widths_mm))
    t.alignment = WD_TABLE_ALIGNMENT.CENTER
    t.autofit = False
    borders(t)
    # LibreOffice sizes columns from the grid, Word from the cells: set both.
    layout = OxmlElement("w:tblLayout")
    layout.set(qn("w:type"), "fixed")
    t._element.tblPr.append(layout)
    for col, w in zip(t.columns, widths_mm):
        col.width = Mm(w)
    for r, values in enumerate(all_rows):
        is_header = header is not None and r == 0
        for c, value in enumerate(values):
            cell = t.cell(r, c)
            cell.width = Mm(widths_mm[c])
            cell.text = ""
            p = cell.paragraphs[0]
            p.paragraph_format.space_before = Pt(1.2)
            p.paragraph_format.space_after = Pt(1.2)
            p.paragraph_format.line_spacing = 1.05
            if is_header:
                set_font(p.add_run(value), size, True, RGBColor(0xFF, 0xFF, 0xFF))
                shade(cell, "1F3A5F")
            else:
                set_font(p.add_run(value), size, first_bold and c == 0, NAVY if c == 0 else None)
                if c == 0:
                    shade(cell, "EEF2F7")
    return t


def main() -> None:
    doc = Document()
    sec = doc.sections[0]
    sec.page_width, sec.page_height = Mm(210), Mm(297)
    sec.left_margin = sec.right_margin = Mm(16)
    sec.top_margin, sec.bottom_margin = Mm(13), Mm(11)
    normal = doc.styles["Normal"]
    normal.font.name = FONT
    normal.font.size = Pt(9.2)
    normal.element.get_or_add_rPr().get_or_add_rFonts().set(qn("w:eastAsia"), FONT)
    # No automatic gap between Hangul and Latin letters or digits ("제 27 회").
    ppr = normal.element.get_or_add_pPr()
    for tag in ["w:autoSpaceDE", "w:autoSpaceDN"]:
        e = OxmlElement(tag)
        e.set(qn("w:val"), "0")
        ppr.append(e)

    para(doc, "제27회 대한민국 반도체설계대전 · 디지털 부문", 9, color=GREY)
    para(doc, "2차 결과물 제출 안내", 18, True, NAVY, after=5)
    table(doc, INFO, [24, 154])

    para(doc, "결과물 폴더 구성: NEXUS_2차_결과물/", 11, True, NAVY, before=9, after=3)
    table(doc, FOLDERS, [41, 102, 35], header=("폴더·파일", "내용", "제출 항목"))

    para(doc, "주요 결과: 최종 RTL(rtl_area), 대회 서버 gsclib045 45 nm", 11, True, NAVY, before=9, after=3)
    table(doc, RESULTS, [24, 154])

    para(doc, "다시 실행하는 방법", 11, True, NAVY, before=9, after=3)
    table(doc, RERUN, [24, 154])

    para(doc, "각 폴더의 파일 목록과 SHA-256은 MANIFEST.txt에 있습니다. 문의: NEXUS 팀", 8, color=GREY,
         before=6, align=WD_ALIGN_PARAGRAPH.RIGHT)
    doc.save(OUT)
    pdf = to_pdf(OUT, HERE)
    pages = subprocess.run(["pdfinfo", str(pdf)], capture_output=True, text=True).stdout
    print(f"GUIDE {OUT.name} {pdf.name}", [l for l in pages.splitlines() if l.startswith("Pages")])


if __name__ == "__main__":
    main()
