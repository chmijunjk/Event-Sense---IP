"""Physics-based FSR-402 signal chain model.

Every constant below is traceable to a datasheet or a stated design choice,
so synthetic test data is no longer arbitrary. Chain:

    force [N] -> FSR resistance [ohm] -> voltage divider [V] -> 12-bit ADC code

References:
- Interlink FSR 402 datasheet (Integration Guide):
  * unloaded resistance > 1 Mohm (modeled as 10 Mohm)
  * ~100 kohm near 0.2 N, few kohm near 10 N, approximately linear
    conductance vs force on log-log (power-law exponent ~ -0.7)
  * force repeatability (single part) ~ +/-2 % -> conductance noise
  * drift under sustained load ~ +5 %/log10(time)  (creep)
- Digilent Pmod AD1 (AD7476A): 12-bit, Vref = VCC = 3.3 V
"""

from __future__ import annotations

import math
import random
from dataclasses import dataclass


# ---- Signal-chain constants (design choices are marked) ----
VCC = 3.3                    # Pmod AD1 supply/reference [V]
ADC_BITS = 12
ADC_CODES = 1 << ADC_BITS    # 4096
LSB = VCC / ADC_CODES        # 0.806 mV

R_DIVIDER = 10_000.0         # measurement resistor [ohm] (design choice: 10 k
                             # puts 0.4-2.4 N into codes ~570-1480, mid-range)
R_UNLOADED = 10_000_000.0    # FSR open-state resistance [ohm]
FSR_BREAK_FORCE = 0.05       # below this force the FSR is effectively open [N]
FSR_EXPONENT = -0.7          # power-law exponent (datasheet log-log slope)
FSR_R_AT_1N = 32_400.0       # ohm at 1 N, fitted so R(0.2 N) = 100 kohm

# Noise model
CONDUCTANCE_NOISE = 0.02     # 2 % multiplicative (datasheet repeatability)
ELECTRICAL_NOISE_LSB = 2.0   # additive electrical/ADC noise, sigma in LSB

# Default mounting preload (insole/grip style applications) [N]
PRELOAD_N = 0.40


def force_to_resistance(force_n: float) -> float:
    if force_n <= FSR_BREAK_FORCE:
        return R_UNLOADED
    return min(R_UNLOADED, FSR_R_AT_1N * force_n ** FSR_EXPONENT)


def resistance_to_voltage(r_fsr: float) -> float:
    return VCC * R_DIVIDER / (R_DIVIDER + r_fsr)


def voltage_to_code(v: float) -> int:
    code = int(v / VCC * ADC_CODES)
    return max(0, min(ADC_CODES - 1, code))


def force_to_code(force_n: float) -> int:
    """Ideal (noise-free) end-to-end conversion."""
    return voltage_to_code(resistance_to_voltage(force_to_resistance(force_n)))


def noisy_code(force_n: float, rng: random.Random, spike_lsb: int = 0) -> int:
    """Full-chain conversion with conductance + electrical noise and quantization."""
    r = force_to_resistance(force_n)
    g = (1.0 / r) * (1.0 + rng.gauss(0.0, CONDUCTANCE_NOISE))
    r_noisy = 1.0 / max(g, 1.0 / R_UNLOADED)
    v = resistance_to_voltage(r_noisy) + rng.gauss(0.0, ELECTRICAL_NOISE_LSB * LSB)
    code = voltage_to_code(v) + spike_lsb
    return max(0, min(ADC_CODES - 1, code))


@dataclass
class DriftParams:
    """Preload drift: creep + slow environmental cycle + mechanical random walk.

    time_scale compresses real drift time constants so short demo traces still
    exercise the tracker; 1.0 means real time. Documented wherever used.
    """

    creep_per_decade: float = 0.05     # +5 % conductance per log10(time) under load
    env_amplitude: float = 0.05        # +/-5 % slow ambient cycle
    env_period_s: float = 120.0        # ambient cycle period [s]
    walk_step: float = 0.0008          # mechanical relaxation random walk step
    time_scale: float = 1.0


def preload_force(t_s: float, rng_walk: float, p: DriftParams) -> float:
    t_eff = max(t_s * p.time_scale, 1e-3)
    creep = 1.0 + p.creep_per_decade * math.log10(1.0 + t_eff)
    env = 1.0 + p.env_amplitude * math.sin(2.0 * math.pi * t_eff / p.env_period_s)
    return PRELOAD_N * creep * env * (1.0 + rng_walk)


def derived_thresholds() -> dict[str, float]:
    """Noise floor at preload and the k-sigma threshold rule.

    sigma_v/V = (dG/G) / (1 + R_M * G) at the preload operating point,
    combined with the additive electrical noise floor.
    """
    r0 = force_to_resistance(PRELOAD_N)
    g0 = 1.0 / r0
    v0 = resistance_to_voltage(r0)
    attenuation = 1.0 / (1.0 + R_DIVIDER * g0)
    sigma_mult_lsb = (CONDUCTANCE_NOISE * attenuation * v0) / LSB
    sigma_lsb = math.sqrt(sigma_mult_lsb**2 + ELECTRICAL_NOISE_LSB**2)
    return {
        "preload_code": force_to_code(PRELOAD_N),
        "noise_sigma_lsb": sigma_lsb,
        "freeze_threshold_6sigma": 6.0 * sigma_lsb,
        "event_threshold_9sigma": 9.0 * sigma_lsb,
    }


if __name__ == "__main__":
    d = derived_thresholds()
    print("FSR-402 chain sanity check")
    for f in (0.0, 0.2, PRELOAD_N, 1.0, 1.4, 2.4, 5.0, 10.0):
        r = force_to_resistance(f)
        print(f"  F={f:5.2f} N  R={r/1000.0:9.1f} k  code={force_to_code(f):4d}")
    print(f"  preload code      : {d['preload_code']}")
    print(f"  noise sigma       : {d['noise_sigma_lsb']:.2f} LSB")
    print(f"  6-sigma freeze TH : {d['freeze_threshold_6sigma']:.1f}  (RTL uses 60)")
    print(f"  9-sigma event TH  : {d['event_threshold_9sigma']:.1f}  (RTL uses 90)")
