"""Capture or parse EventSense characterization packets.

Packet (9 bytes): A5 5A, seq16, adc12, corrected16, flags.
flags bit 0 = legacy delta event, bit 1 = baseline freeze.

Examples:
  py -3 sim/capture_characterization.py --port COM9 --seconds 70
  py -3 sim/capture_characterization.py --file sim/captures/capture.bin
"""

from __future__ import annotations

import argparse
import csv
import sys
import time
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path

HEADER = bytes((0xA5, 0x5A))
PACKET_BYTES = 9
BAUD = 115200
SAMPLE_RATE_HZ = 1000


@dataclass
class Sample:
    seq16: int
    unwrapped_index: int
    adc_lsb: int
    corrected_lsb: int
    event_flag: int
    freeze_flag: int


def parse_packets(data: bytes) -> tuple[list[Sample], int, int]:
    samples: list[Sample] = []
    resyncs = 0
    missing = 0
    i = 0
    prev_seq: int | None = None
    unwrapped = 0

    while i + PACKET_BYTES <= len(data):
        if data[i : i + 2] != HEADER:
            resyncs += 1
            i += 1
            continue

        p = data[i : i + PACKET_BYTES]
        seq = (p[2] << 8) | p[3]
        adc = ((p[4] & 0x0F) << 8) | p[5]
        corrected_u = (p[6] << 8) | p[7]
        corrected = corrected_u - 0x10000 if corrected_u >= 0x8000 else corrected_u
        flags = p[8]

        if p[4] & 0xF0 or flags & 0xFC:
            resyncs += 1
            i += 1
            continue

        if prev_seq is None:
            delta = 0
        else:
            delta = (seq - prev_seq) & 0xFFFF
            # A false header inside payload normally produces an implausible
            # sequence jump. Real UART drops should remain far below this.
            if delta == 0 or delta > 1000:
                resyncs += 1
                i += 1
                continue
            missing += delta - 1
            unwrapped += delta

        samples.append(
            Sample(
                seq16=seq,
                unwrapped_index=unwrapped,
                adc_lsb=adc,
                corrected_lsb=corrected,
                event_flag=flags & 1,
                freeze_flag=(flags >> 1) & 1,
            )
        )
        prev_seq = seq
        i += PACKET_BYTES

    return samples, resyncs, missing


def capture_serial(port: str, seconds: float) -> bytes:
    try:
        import serial  # type: ignore
    except ImportError:
        sys.exit("pyserial is required: py -3 -m pip install pyserial")

    data = bytearray()
    with serial.Serial(port, BAUD, timeout=0.1) as ser:
        ser.reset_input_buffer()
        print(f"CAPTURE_READY port={port} seconds={seconds:g} baud={BAUD}")
        print("Start with the plate unloaded for at least 5 seconds.")
        end = time.monotonic() + seconds
        while time.monotonic() < end:
            chunk = ser.read(4096)
            if chunk:
                data.extend(chunk)
    return bytes(data)


def write_csv(path: Path, samples: list[Sample]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", newline="", encoding="utf-8-sig") as f:
        writer = csv.writer(f)
        writer.writerow(
            (
                "time_s",
                "sample_index",
                "seq16",
                "adc_lsb",
                "corrected_lsb",
                "event_flag",
                "freeze_flag",
            )
        )
        for s in samples:
            writer.writerow(
                (
                    f"{s.unwrapped_index / SAMPLE_RATE_HZ:.3f}",
                    s.unwrapped_index,
                    s.seq16,
                    s.adc_lsb,
                    s.corrected_lsb,
                    s.event_flag,
                    s.freeze_flag,
                )
            )


def main() -> None:
    ap = argparse.ArgumentParser(description="Capture EventSense 1 kHz characterization data")
    src = ap.add_mutually_exclusive_group(required=True)
    src.add_argument("--port", help="serial port, e.g. COM9")
    src.add_argument("--file", type=Path, help="existing binary capture")
    ap.add_argument("--seconds", type=float, default=70.0, help="live capture duration")
    ap.add_argument("--output-prefix", type=Path, help="output path without extension")
    args = ap.parse_args()

    data = capture_serial(args.port, args.seconds) if args.port else args.file.read_bytes()
    samples, resyncs, missing = parse_packets(data)

    if args.output_prefix:
        prefix = args.output_prefix
    else:
        stamp = datetime.now().strftime("%Y%m%d_%H%M%S")
        prefix = Path(__file__).resolve().parent / "captures" / f"characterization_{stamp}"

    raw_path = prefix.with_suffix(".bin")
    csv_path = prefix.with_suffix(".csv")
    raw_path.parent.mkdir(parents=True, exist_ok=True)
    raw_path.write_bytes(data)
    write_csv(csv_path, samples)

    elapsed = samples[-1].unwrapped_index / SAMPLE_RATE_HZ if samples else 0.0
    print(f"CAPTURE_COMPLETE bytes={len(data)} packets={len(samples)}")
    print(f"RESYNCS={resyncs} MISSING_SAMPLES={missing} ELAPSED_DATA_S={elapsed:.3f}")
    print(f"RAW_FILE={raw_path.resolve()}")
    print(f"CSV_FILE={csv_path.resolve()}")
    if missing:
        print("WARNING: missing samples detected; LED15 should also be checked")


if __name__ == "__main__":
    main()
