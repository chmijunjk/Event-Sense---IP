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

