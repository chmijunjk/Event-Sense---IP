from __future__ import annotations

import argparse
import csv
from pathlib import Path


PROJECT_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_INPUT = PROJECT_ROOT / "data" / "processed_sensor_data.csv"
DEFAULT_OUTPUT = PROJECT_ROOT / "report" / "result_graphs.svg"


def read_rows(path: Path) -> list[dict[str, int]]:
    with path.open("r", newline="", encoding="utf-8") as f:
        reader = csv.DictReader(f)
        return [{key: int(value) for key, value in row.items()} for row in reader]


def scale(value: float, src_min: float, src_max: float, dst_min: float, dst_max: float) -> float:
    if src_max == src_min:
        return (dst_min + dst_max) / 2.0
    ratio = (value - src_min) / (src_max - src_min)
    return dst_min + ratio * (dst_max - dst_min)


def make_path(rows: list[dict[str, int]], key: str, x0: int, y0: int, w: int, h: int, ymin: int, ymax: int) -> str:
    parts = []
    n = max(len(rows) - 1, 1)
    for i, row in enumerate(rows):
        x = scale(i, 0, n, x0, x0 + w)
        y = scale(row[key], ymin, ymax, y0 + h, y0)
        command = "M" if i == 0 else "L"
        parts.append(f"{command}{x:.1f},{y:.1f}")
    return " ".join(parts)


def write_svg(rows: list[dict[str, int]], output: Path) -> None:
    output.parent.mkdir(parents=True, exist_ok=True)

    width = 1200
    height = 720
    plot_x = 80
    plot_w = 1060
    top_y = 70
    top_h = 420
    bottom_y = 560
    bottom_h = 80

    top_values = []
    for row in rows:
        top_values.extend([row["true_pressure"], row["corrected"], row["raw"] - rows[0]["raw"]])

    ymin = min(top_values) - 80
    ymax = max(top_values) + 80

    true_path = make_path(rows, "true_pressure", plot_x, top_y, plot_w, top_h, ymin, ymax)
    corrected_path = make_path(rows, "corrected", plot_x, top_y, plot_w, top_h, ymin, ymax)

    raw_shifted_rows = [dict(row, raw_shifted=row["raw"] - rows[0]["raw"]) for row in rows]
    raw_path = make_path(raw_shifted_rows, "raw_shifted", plot_x, top_y, plot_w, top_h, ymin, ymax)

    event_rects = []
    n = max(len(rows) - 1, 1)
    for i, row in enumerate(rows):
        if row["event_flag"]:
            x = scale(i, 0, n, plot_x, plot_x + plot_w)
            event_rects.append(
                f'<rect x="{x:.1f}" y="{bottom_y}" width="2" height="{bottom_h}" fill="#dc2626" />'
            )

    svg = f"""<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">
  <rect width="100%" height="100%" fill="#ffffff"/>
  <text x="60" y="35" font-family="Arial" font-size="24" font-weight="700" fill="#111827">EventSense-IP Simulation Result</text>
  <rect x="{plot_x}" y="{top_y}" width="{plot_w}" height="{top_h}" fill="#f8fafc" stroke="#cbd5e1"/>
  <line x1="{plot_x}" y1="{top_y + top_h}" x2="{plot_x + plot_w}" y2="{top_y + top_h}" stroke="#64748b"/>
  <line x1="{plot_x}" y1="{top_y}" x2="{plot_x}" y2="{top_y + top_h}" stroke="#64748b"/>
  <path d="{raw_path}" fill="none" stroke="#94a3b8" stroke-width="1.5"/>
  <path d="{true_path}" fill="none" stroke="#16a34a" stroke-width="2.2"/>
  <path d="{corrected_path}" fill="none" stroke="#2563eb" stroke-width="2.2"/>
  <text x="{plot_x}" y="{top_y - 16}" font-family="Arial" font-size="14" fill="#64748b">raw-baseline</text>
  <rect x="{plot_x + 120}" y="{top_y - 28}" width="18" height="4" fill="#16a34a"/>
  <text x="{plot_x + 145}" y="{top_y - 16}" font-family="Arial" font-size="14" fill="#111827">true pressure</text>
  <rect x="{plot_x + 270}" y="{top_y - 28}" width="18" height="4" fill="#2563eb"/>
  <text x="{plot_x + 295}" y="{top_y - 16}" font-family="Arial" font-size="14" fill="#111827">corrected</text>
  <rect x="{plot_x}" y="{bottom_y}" width="{plot_w}" height="{bottom_h}" fill="#f8fafc" stroke="#cbd5e1"/>
  {''.join(event_rects)}
  <text x="{plot_x}" y="{bottom_y - 14}" font-family="Arial" font-size="14" fill="#111827">event output pulses</text>
  <text x="{plot_x}" y="{height - 35}" font-family="Arial" font-size="13" fill="#64748b">Generated from data/processed_sensor_data.csv</text>
</svg>
"""
    output.write_text(svg, encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser(description="Plot EventSense-IP simulation results as SVG.")
    parser.add_argument("--input", type=Path, default=DEFAULT_INPUT)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    args = parser.parse_args()

    rows = read_rows(args.input)
    write_svg(rows, args.output)
    print(f"Wrote SVG plot to {args.output}")


if __name__ == "__main__":
    main()

