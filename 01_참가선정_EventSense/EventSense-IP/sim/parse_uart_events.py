"""Parse EventSense UART event packets and report the measured compression.

Packet format (see rtl/event_uart_streamer.v): 0xA5, value[15:8], value[7:0]
with value a signed 16-bit corrected sample.

Usage:
  py -3 sim/parse_uart_events.py --file capture.bin --seconds 60
  py -3 sim/parse_uart_events.py --port COM3 --seconds 60   (needs: pip install pyserial)

--seconds is the capture duration; with the 1 kHz on-board sample rate it
sets the total-sample denominator for the compression figure.
"""

from __future__ import annotations

import argparse
import sys
import time
from pathlib import Path

HEADER = 0xA5
SAMPLE_RATE_HZ = 1000


def parse_stream(data: bytes) -> tuple[list[int], int]:
    """Return (event values, resync count). Resyncs on bad header bytes."""
    values: list[int] = []
    resyncs = 0
    i = 0
    while i + 2 < len(data):
        if data[i] != HEADER:
            resyncs += 1
            i += 1
            continue
        raw = (data[i + 1] << 8) | data[i + 2]
        if raw >= 0x8000:
            raw -= 0x10000
        values.append(raw)
        i += 3
    return values, resyncs


def capture_serial(port: str, seconds: float) -> bytes:
    try:
        import serial  # type: ignore
    except ImportError:
        sys.exit("pyserial not installed: py -3 -m pip install pyserial")

    buf = bytearray()
    with serial.Serial(port, 115200, timeout=0.2) as ser:
        print(f"Capturing {port} for {seconds:.0f} s ... press the sensor now")
        end = time.monotonic() + seconds
        while time.monotonic() < end:
            chunk = ser.read(256)
            if chunk:
                buf.extend(chunk)
    return bytes(buf)


def main() -> None:
    ap = argparse.ArgumentParser(description="Parse EventSense UART event packets.")
    src = ap.add_mutually_exclusive_group(required=True)
    src.add_argument("--file", type=Path, help="raw binary capture from a terminal log")
    src.add_argument("--port", help="serial port, e.g. COM3 (live capture)")
    ap.add_argument("--seconds", type=float, required=True, help="capture duration [s]")
    args = ap.parse_args()

    data = capture_serial(args.port, args.seconds) if args.port else args.file.read_bytes()
    values, resyncs = parse_stream(data)

    total_samples = int(args.seconds * SAMPLE_RATE_HZ)
    n = len(values)
    print(f"bytes received      : {len(data)}")
    print(f"event packets       : {n}" + (f"  (resyncs: {resyncs})" if resyncs else ""))
    if values:
        print(f"value range         : {min(values)} .. {max(values)} LSB")
        preview = ", ".join(str(v) for v in values[:20])
        print(f"first events        : {preview}{' ...' if n > 20 else ''}")
    if total_samples > 0:
        comp = 100.0 * (1.0 - n / total_samples)
        print(f"samples in window   : {total_samples} (@{SAMPLE_RATE_HZ} Hz)")
        print(f"measured compression: {comp:.2f} %  ({n}/{total_samples} transmitted)")


if __name__ == "__main__":
    main()
