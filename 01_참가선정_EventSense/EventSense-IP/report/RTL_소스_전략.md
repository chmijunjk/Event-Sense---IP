# RTL 소스 전략 — HDL Coder와 수동 RTL의 관계

> 목적: "왜 HDL Coder 결과랑 직접 짠 Verilog가 둘 다 있냐?"는 질문에 대한 **방어용 정리 문서**.
> 발표 때 이 논리만 일관되게 말하면 된다.

작성 기준일: 2026-06-30

---

## 핵심 한 줄 (이것만 외워도 됨)

> **HDL Coder는 Simulink → HDL 변환 "가능성"을 검증하기 위한 것이고,
> 최종 FPGA bitstream은 검증된 수동 작성(hand-written) RTL을 사용한다.**

---

## 왜 두 가지가 다 있나

이 프로젝트에는 Verilog 소스가 두 갈래로 존재한다.

| 구분 | 위치 | 역할 |
| --- | --- | --- |
| **HDL Coder 생성본** | `hdl_codegen/hdlsrc/EventSense_Simulink/` | Simulink 모델을 자동으로 Verilog로 바꿀 수 있음을 보여주는 **증거** |
| **수동 RTL (최종)** | `rtl/*.v` | 실제 Vivado 합성·구현·bitstream에 들어간 **최종 소스** |

이건 실수나 중복이 아니라 **의도된 2-트랙 전략**이다.

```text
                 [ 알고리즘 ]
                 Python golden model (정답)
                       │
          ┌────────────┴────────────┐
          ▼                         ▼
  ① 모델 기반 트랙            ② 직접 구현 트랙
  MATLAB → Simulink           rtl/*.v (수동 Verilog)
       → HDL Coder                  │
       (Verilog 자동생성)            │
          │                         │
          └─ "변환 가능성 증명"      └─ 셀프체크 PASS
                                     │
                                     ▼
                          Vivado 합성/구현/Bitstream
                          (최종 = 수동 RTL)
```

---

## 각 트랙이 증명하는 것

### ① 모델 기반 트랙 (MATLAB / Simulink / HDL Coder)

- 알고리즘을 **하드웨어 친화적 fixed-point 구조**로 정리했음을 보여준다.
- HDL Coder가 **0 errors / 0 warnings**로 Verilog를 생성 → "이 알고리즘은 자동 HDL 합성이 가능한 구조"임을 증명.
- 즉, 설계가 즉흥적인 게 아니라 **모델 기반 설계(Model-Based Design) 방법론**을 따랐다는 근거.

### ② 직접 구현 트랙 (수동 RTL)

- `rtl/`의 Verilog는 사람이 직접 작성 → **파이프라인, valid 신호, 자원 사용을 세밀하게 제어**.
- `tb/tb_eventsense_selfcheck.v`로 **Python 정답과 2000샘플 전부 일치(PASS)** 확인.
- 이 검증된 RTL이 Vivado 합성 → 구현 → **bitstream까지** 들어간다.

---

## 왜 최종은 수동 RTL인가 (질문 대비)

자동 생성 코드 대신 수동 RTL을 최종으로 택한 이유:

1. **제어 가능성**: HDL Coder 자동 코드는 계층/신호 이름이 복잡하고 디버깅·발표 설명이 어렵다. 수동 RTL은 구조가 명확해 발표에서 한 줄씩 설명할 수 있다.
2. **자원 효율**: 직접 작성으로 나눗셈을 시프트로 대체하는 등 자원을 최소화(LUT ~250, DSP 0)했다.
3. **검증 일관성**: 같은 Python golden model을 기준으로 RTL을 한 샘플씩 비교해 신뢰도를 확보했다.
4. **보드 호환**: Basys 3는 HDL Workflow Advisor 기본 보드 목록에 없을 수 있어, 어차피 Vivado에서 직접 프로젝트를 구성하는 편이 깔끔하다.

> 정리: **HDL Coder = "할 수 있다"는 방법론적 증거 / 수동 RTL = "실제로 했다"는 구현 결과.**

---

## 발표용 멘트 (그대로 읽어도 됨)

> "저희는 모델 기반 설계와 직접 RTL 구현을 함께 진행했습니다.
> MATLAB·Simulink로 알고리즘을 검증하고 HDL Coder로 Verilog 자동변환이 가능함을 확인했습니다.
> 다만 자원 효율과 검증 일관성, 발표 설명의 명확성을 위해 **최종 FPGA 비트스트림에는 직접 작성하고 골든 모델로 검증한 수동 RTL을 사용**했습니다.
> 두 결과 모두 동일한 Python 기준 모델을 정답으로 삼아 일관되게 검증했습니다."

---

## 한 줄 방어 논리 모음

- "둘 다 있는 이유?" → **"하나는 가능성 증명(HDL Coder), 하나는 최종 구현(수동 RTL)입니다."**
- "그럼 HDL Coder는 왜 했나요?" → **"모델 기반 설계로 자동 HDL 합성이 가능한 구조임을 보이기 위해서입니다."**
- "최종 소스가 뭔가요?" → **"`rtl/` 폴더의 수동 RTL이고, 셀프체크 PASS 후 bitstream까지 들어갔습니다."**
- "두 코드가 다르면 신뢰성은?" → **"둘 다 같은 Python 골든 모델을 정답으로 검증했습니다."**
