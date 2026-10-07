"""Read-only SDF, numerical, and DELTA input audit. Does not simulate RTL.

Run with Python + numpy. Writes recheck_audit.json beside this script.
DELTA validation uses the draft's field interpretation, not an independent SDK.
"""
from __future__ import annotations

from collections import Counter
import hashlib
import io
import json
import math
from pathlib import Path
import re
import zipfile

import numpy as np

PHASE = Path(__file__).resolve().parents[1]
DRAFT = PHASE / "01_팀원초안"


def sdf_audit():
    path = DRAFT / "reports/innovus/dvs_world_mapper_top_postroute.sdf"
    triplets = re.compile(r"\(\s*([-+0-9.eE]*):([-+0-9.eE]*):([-+0-9.eE]*)\s*\)")
    kinds = Counter()
    result = {}
    for lineno, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        match = re.match(r"\s*\((INTERCONNECT|IOPATH|SETUPHOLD|RECREM|WIDTH)\b", line)
        if not match:
            continue
        kind = match.group(1)
        kinds[kind] += 1
        values = triplets.findall(line)
        stats = result.setdefault(kind, {
            "records": 0, "triplets": 0, "missing_min": 0,
            "missing_typ": 0, "missing_max": 0, "first_line": lineno,
            "example": line.strip(),
        })
        stats["records"] += 1
        stats["triplets"] += len(values)
        for minimum, typical, maximum in values:
            stats["missing_min"] += not bool(minimum)
            stats["missing_typ"] += not bool(typical)
            stats["missing_max"] += not bool(maximum)
    return {
        "mtm_control": re.search(r'MTM_CONTROL\s*=\s*"([^"]+)"',
            (DRAFT / "scripts/postsim.sdf_cmd").read_text()).group(1),
        "kinds": result,
        "total_records": sum(kinds.values()),
        "scope": "Static scan of generated SDF; no Xcelium rerun",
    }


def numeric_audit():
    # Compare an ideal 2D rotation to an integer transform with quantized
    # coefficients. This does not execute SystemVerilog or verify handshakes.
    ys, xs = np.indices((720, 960), dtype=np.int64)
    u, v = xs - 480, ys - 360
    results = []
    for angle in [0, 30, 45, 60, 90, 135, 180, 225, 270, 315, -30]:
        c, s = math.cos(math.radians(angle)), math.sin(math.radians(angle))
        cq, sq = math.floor(c * 16384 + 0.5), math.floor(s * 16384 + 0.5)
        fixed_x = (cq * u - sq * v + 8192) // 16384
        fixed_y = (sq * u + cq * v + 8192) // 16384
        x_error = np.abs(fixed_x - (c * u - s * v))
        y_error = np.abs(fixed_y - (s * u + c * v))
        results.append({
            "angle_deg": angle, "cos_q14": cq, "sin_q14": sq,
            "max_abs_x_error_pixels": float(x_error.max()),
            "max_abs_y_error_pixels": float(y_error.max()),
        })
    return {
        "scope": "Mathematical model only, not RTL simulation",
        "coefficient_policy": "nearest Q1.14, ties toward positive infinity",
        "pixel_rounding_policy": "floor(value + 0.5), matches RTL expression",
        "pixels_per_angle": int(u.size),
        "total_pixel_angle_pairs": int(u.size * len(results)),
        "analytic_per_axis_error_bound_pixels": 0.5 + (480 + 360) / 32768,
        "angles": results,
    }


def trace_audit():
    archive_path = PHASE.parent / "99_로컬보관/원본/digital.zip"
    if not archive_path.exists():
        return {"skipped": "Local original digital.zip is absent"}
    outputs = []
    popcounts = np.array([i.bit_count() for i in range(256)], dtype=np.uint8)
    with zipfile.ZipFile(archive_path) as outer:
        names = sorted(n for n in outer.namelist() if n.endswith("-DELTA.zip"))
        for name in names:
            counts = Counter()
            column, mirror, have_column = 0, 0, False
            first_column_word = None
            prefix_groups = []
            with zipfile.ZipFile(io.BytesIO(outer.read(name))) as inner:
                data_names = [n for n in inner.namelist() if n.lower().endswith(".dvs")]
                if len(data_names) != 1:
                    raise ValueError(f"Expected one DVS member: {name}")
                with inner.open(data_names[0]) as stream:
                    while payload := stream.read(4 * 262144):
                        if len(payload) % 4:
                            raise ValueError("Unaligned DVS data")
                        words = np.frombuffer(payload, dtype=">u4").astype(np.uint32)
                        is_column = (words >> 26) == 1
                        indices = np.maximum.accumulate(np.where(is_column, np.arange(words.size), -1))
                        safe_indices = np.maximum(indices, 0)
                        columns = np.where(indices >= 0, words[safe_indices] & 2047, column)
                        mirrors = np.where(indices >= 0, (words[safe_indices] >> 23) & 1, mirror)
                        contexts = (indices >= 0) | have_column
                        groups = (words >> 31) != 0
                        gw = words[groups]
                        gc = columns[groups]
                        gm = mirrors[groups]
                        ga = ((gw >> 18) & 127).astype(np.int32)
                        offset = ((gw >> 26) & 31).astype(np.int32)
                        gb = ga + np.where(gm != 0, -offset, offset)
                        low, high = gw & 255, (gw >> 8) & 255
                        # SGROUP polarity ordering changes, but both masks use ga.
                        count_a = popcounts[low].astype(np.int64)
                        count_b = popcounts[high].astype(np.int64)
                        before_column = ~contexts[groups]
                        if first_column_word is None and is_column.any():
                            first_column_word = counts["packets"] + int(np.flatnonzero(is_column)[0])
                        for position in np.flatnonzero(groups & ~contexts):
                            word = int(words[position])
                            prefix_groups.append({
                                "word_index": counts["packets"] + int(position),
                                "hex": f"{word:08x}",
                                "mask_events": (word & 255).bit_count() + ((word >> 8) & 255).bit_count(),
                            })
                        packet_types = words >> 26
                        unknown = (~groups) & (~is_column) & (packet_types != 2) & (packet_types != 3)
                        counts["unknown_non_group_words"] += int(unknown.sum())
                        counts["packets"] += int(words.size)
                        counts["columns"] += int(is_column.sum())
                        counts["mirror_1_columns"] += int((is_column & (((words >> 23) & 1) != 0)).sum())
                        counts["invalid_column_packets"] += int((is_column & ((words & 2047) >= 960)).sum())
                        counts["group_packets"] += int(groups.sum())
                        counts["mgroup_packets"] += int((offset != 0).sum())
                        counts["groups_before_first_column"] += int(before_column.sum())
                        counts["events_before_first_column"] += int((count_a + count_b)[before_column].sum())
                        counts["empty_group_packets"] += int(((low | high) == 0).sum())
                        counts["events"] += int((count_a + count_b).sum())
                        counts["events_with_invalid_column"] += int((count_a + count_b)[gc >= 960].sum())
                        # Sensor height 720 is exactly 90 complete row groups.
                        counts["events_with_invalid_row"] += int(count_a[(ga < 0) | (ga >= 90)].sum())
                        counts["events_with_invalid_row"] += int(count_b[(gb < 0) | (gb >= 90)].sum())
                        counts["mgroup_second_address_underflow"] += int(((offset != 0) & (gb < 0) & (high != 0)).sum())
                        counts["sgroup_overlap_pixels"] += int(popcounts[(low & high)[offset == 0]].sum())
                        if is_column.any():
                            last = words[np.flatnonzero(is_column)[-1]]
                            column, mirror, have_column = int(last & 2047), int((last >> 23) & 1), True
            outputs.append({"archive": name, **dict(counts),
                "first_column_word_index": first_column_word,
                "groups_in_prefix": prefix_groups})
    return {
        "scope": "All local DELTA files under draft field interpretation; not SDK verification",
        "traces": outputs,
    }


if __name__ == "__main__":
    results = {"sdf": sdf_audit(), "numeric_model": numeric_audit(), "input_traces": trace_audit()}
    sources = ["rtl/delta_packet_decoder.sv", "rtl/world_coord_mapper_3mul.sv",
        "rtl/dvs_world_mapper_top.sv", "scripts/postsim.sdf_cmd",
        "scripts/generate_real_vectors.py", "reports/innovus/dvs_world_mapper_top_postroute.sdf"]
    results["source_sha256"] = {p: hashlib.sha256((DRAFT / p).read_bytes()).hexdigest() for p in sources}
    destination = Path(__file__).with_name("recheck_audit.json")
    destination.write_text(json.dumps(results, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(results, ensure_ascii=False, indent=2))
