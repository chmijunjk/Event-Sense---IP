# -*- coding: utf-8 -*-
"""제출 설명서용 그림 1·3·4·5 생성."""
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import matplotlib.font_manager as fm
from matplotlib.patches import FancyBboxPatch, FancyArrowPatch

fm.fontManager.addfont("/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc")
fm.fontManager.addfont("/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc")
plt.rcParams["font.family"] = "Noto Sans CJK JP"  # TTC 첫 face로 등록됨 (한글 포함)
plt.rcParams["axes.unicode_minus"] = False

C_MAIN = "#1F4E79"   # 진한 파랑 (테두리)
C_FILL = "#DCE9F5"   # 옅은 파랑
C_CORE = "#FDEADA"   # 옅은 주황 (코어 IP)
C_OUT  = "#E2EFDA"   # 옅은 초록 (출력)
C_GRAY = "#F2F2F2"
EDGE_W = 1.4

def box(ax, x, y, w, h, title, sub=None, fc=C_FILL, ec=C_MAIN, tfs=11.5, sfs=9.5, tw="bold"):
    ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle="round,pad=0.02,rounding_size=0.06",
                                fc=fc, ec=ec, lw=EDGE_W))
    if sub:
        ax.text(x+w/2, y+h*0.66, title, ha="center", va="center", fontsize=tfs, weight=tw)
        ax.text(x+w/2, y+h*0.30, sub, ha="center", va="center", fontsize=sfs, color="#333333")
    else:
        ax.text(x+w/2, y+h/2, title, ha="center", va="center", fontsize=tfs, weight=tw)

def arrow(ax, x1, y1, x2, y2, label=None, lfs=9.5, color="#404040", ls="-", lox=0, loy=0.16):
    ax.add_patch(FancyArrowPatch((x1, y1), (x2, y2), arrowstyle="-|>", mutation_scale=16,
                                 lw=1.4, color=color, linestyle=ls, shrinkA=1, shrinkB=1))
    if label:
        ax.text((x1+x2)/2+lox, (y1+y2)/2+loy, label, ha="center", va="bottom",
                fontsize=lfs, color="#1F4E79", style="italic")

# ---------------- 그림 1: 알고리즘 블록도 ----------------
fig, ax = plt.subplots(figsize=(10.4, 3.1))
ax.set_xlim(0, 10.4); ax.set_ylim(0, 3.1); ax.axis("off")
bw, bh, y0 = 1.95, 1.30, 1.10
box(ax, 0.10, y0, 1.45, bh, "원시 샘플", "FSR 센서\n12-bit ADC", fc=C_GRAY)
box(ax, 1.95, y0, bw, bh, "① 이동평균 필터", "4-tap, >>2\n순간 잡음 제거")
box(ax, 4.30, y0, bw, bh, "② EMA 기준선 추적", ">>5, 드리프트 보정\n|diff|>60 → freeze")
box(ax, 6.65, y0, bw, bh, "③ 델타 이벤트 검출", "|Δ전송값| ≥ 90\n변화량 부호화")
box(ax, 9.00, y0, 1.30, bh, "출력", "보정값 +\n이벤트 플래그", fc=C_OUT)
arrow(ax, 1.55, y0+bh/2, 1.95, y0+bh/2)
arrow(ax, 3.90, y0+bh/2, 4.30, y0+bh/2)
ax.text(4.10, y0-0.22, "smooth", ha="center", fontsize=8.5, color="#1F4E79", style="italic")
arrow(ax, 6.25, y0+bh/2, 6.65, y0+bh/2)
ax.text(6.45, y0-0.22, "corrected", ha="center", fontsize=8.5, color="#1F4E79", style="italic")
arrow(ax, 8.60, y0+bh/2, 9.00, y0+bh/2)
ax.text(5.27, 0.42, "corrected = smooth − baseline   ·   이벤트 샘플만 전송 (데이터량 97% 이상 절감)",
        ha="center", fontsize=10, color="#555555")
ax.text(5.27, 2.80, "EventSense-IP 3단 스트리밍 파이프라인 (곱셈기·메모리 없음, 시프트·덧셈만 사용)",
        ha="center", fontsize=11, weight="bold", color=C_MAIN)
fig.savefig("fig1_algorithm.png", dpi=220, bbox_inches="tight", facecolor="white")
plt.close(fig)

# ---------------- 그림 3: RTL 계층 블록도 ----------------
fig, ax = plt.subplots(figsize=(10.4, 6.2))
ax.set_xlim(0, 10.4); ax.set_ylim(0, 6.2); ax.axis("off")
# 코어 IP 컨테이너 (상단)
ax.add_patch(FancyBboxPatch((1.7, 4.15), 7.0, 1.75, boxstyle="round,pad=0.02,rounding_size=0.08",
                            fc=C_CORE, ec=C_MAIN, lw=1.8))
ax.text(5.2, 5.62, "eventsense_top  — 공통 코어 IP", ha="center", fontsize=12, weight="bold", color=C_MAIN)
ax.text(5.2, 5.34, "파라미터: SAMPLE_WIDTH=12, BASELINE_SHIFT=5, FREEZE_TH=60, EVENT_TH=90",
        ha="center", fontsize=8.5, color="#555555")
mods = [("moving_average", "4-tap 시프트\n레지스터, >>2"),
        ("baseline_tracker", "EMA 누산기\nfreeze 판단"),
        ("event_detector", "임계값 비교\nevent_flag/value"),
        ("출력 정렬 레지스터", "스테이지 출력\n샘플 기준 정렬")]
for k, (t, s) in enumerate(mods):
    box(ax, 1.90+k*1.70, 4.28, 1.55, 0.92, t, s, tfs=9.3, sfs=7.8, fc="white")
    if k: arrow(ax, 1.90+k*1.70-0.15, 4.74, 1.90+k*1.70, 4.74)
# 래퍼 1: basys3 (좌하)
ax.add_patch(FancyBboxPatch((0.15, 0.45), 4.85, 2.95, boxstyle="round,pad=0.02,rounding_size=0.08",
                            fc="#EFF5FB", ec=C_MAIN, lw=1.8))
ax.text(2.57, 3.12, "eventsense_basys3_top  — 스위치 데모 래퍼", ha="center", fontsize=11, weight="bold", color=C_MAIN)
box(ax, 0.40, 1.75, 2.10, 1.00, "eventsense_top\n인스턴스", fc=C_CORE, tfs=9.5)
box(ax, 2.75, 1.75, 2.05, 1.00, "표시 로직", "LED 상태 표시\n7-seg 16진 표시\n이벤트 LED 홀드", tfs=9.3, sfs=7.8, fc="white")
arrow(ax, 2.50, 2.25, 2.75, 2.25)
box(ax, 0.40, 0.62, 2.10, 0.85, "1 kHz 샘플 enable\n(SAMPLE_DIV=100,000)", fc="white", tfs=8.6, tw="normal")
box(ax, 2.75, 0.62, 2.05, 0.85, "스위치 12-bit 입력\nbtnC 2단 FF 리셋 동기화", fc="white", tfs=8.6, tw="normal")
arrow(ax, 1.45, 1.47, 1.45, 1.75)
# 래퍼 2: ad1 (우하)
ax.add_patch(FancyBboxPatch((5.35, 0.45), 4.90, 2.95, boxstyle="round,pad=0.02,rounding_size=0.08",
                            fc="#EFF5FB", ec=C_MAIN, lw=1.8))
ax.text(7.80, 3.12, "eventsense_ad1_top  — 실센서 데모 래퍼", ha="center", fontsize=11, weight="bold", color=C_MAIN)
box(ax, 5.55, 1.75, 1.40, 1.00, "pmod_ad1_spi", "AD7476A SPI\n10 MHz SCLK", tfs=8.8, sfs=7.8, fc="white")
box(ax, 7.15, 1.75, 1.40, 1.00, "eventsense_top\n인스턴스", fc=C_CORE, tfs=8.8)
box(ax, 8.75, 1.75, 1.30, 1.00, "event_uart\n_streamer\n+ uart_tx", fc="white", tfs=8.6)
arrow(ax, 6.95, 2.25, 7.15, 2.25)
arrow(ax, 8.55, 2.25, 8.75, 2.25)
ax.text(7.80, 1.30, "FSR 전압분배 → SPI 변환완료 = in_valid → 이벤트만 3바이트 패킷 PC 전송",
        ha="center", fontsize=8.3, color="#555555")
ax.text(7.80, 0.85, "LED / 7-seg 표시 로직 동일 포함", ha="center", fontsize=8.3, color="#555555")
# 인스턴스화 화살표 (코어 → 래퍼)
arrow(ax, 3.6, 4.15, 1.45, 2.78, color="#B26B00", ls="--")
arrow(ax, 6.8, 4.15, 7.85, 2.78, color="#B26B00", ls="--")
ax.text(2.05, 3.62, "인스턴스화", fontsize=8.5, color="#B26B00")
ax.text(7.85, 3.62, "인스턴스화", fontsize=8.5, color="#B26B00")
fig.savefig("fig3_rtl_hier.png", dpi=220, bbox_inches="tight", facecolor="white")
