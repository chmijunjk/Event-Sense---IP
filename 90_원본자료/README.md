# 원본 자료와 보관 정책

2026-10-07 기준 참가선정·1차·2차 자료를 정리했습니다. 기존 Git 커밋 이력은 유지합니다.

## 팀원 원본 묶음

- [비공개 자료 릴리스](https://github.com/chmijunjk/Event-Sense---IP/releases/tag/materials-2026-10-07)
- [원본 다운로드](https://github.com/chmijunjk/Event-Sense---IP/releases/download/materials-2026-10-07/digital-source-2026-10-07.zip)
- 파일명: `digital-source-2026-10-07.zip`
- 크기: **538,713,470 bytes**
- SHA-256: `61512ff7e202bf3400d5507ede744732623b850f4e862023697c225838019e4c`

받은 `digital.zip`의 구조와 내용을 유지하고 서버 접속 계정 목록 한 파일만 제외했습니다. 나머지 **2,622개 항목의 이름·크기·CRC가 원본과 일치**합니다. 공식 DELTA 데이터 3개·SDK·1차 복사본·2차 작업물·이전 출력물도 보존합니다.

GitHub의 일반 Git 파일 100MiB 제한 때문에 대용량 원본은 릴리스 첨부파일로 보관합니다. [GitHub 공식 안내](https://docs.github.com/en/repositories/working-with-files/managing-large-files/about-large-files-on-github)

## 포함 범위

- 대회 공고·과제 원문·참가 문서·회의 메모
- 참가선정 EventSense 소스·실측 CSV·FPGA 결과·보고서·소개 사이트 소스
- 1차 AER 논문·설계 문서·RTL/TB·스크립트·검증/PPA 증거·제출본
- 2차 설계 초안·검증/물리설계 증거·보고서/PPT·검토 결과

[파일목록.tsv](파일목록.tsv)에 Git 업로드 자료의 상대 경로·크기·SHA-256을 기록했습니다. 목록 자기 자신은 해시 대상에서 제외합니다.

## 로컬 보관

- `99_로컬보관/원본/digital.zip`: 받은 원본 그대로
- `99_로컬보관/접속정보/`: 참가팀 서버 접속 IP·계정 목록
- `99_로컬보관/게시용저장소/`: 게시에 사용한 별도 Git 복사본
- 설치된 의존성·빌드/시뮬레이터 캐시·개인 도구 설정

공통 폴더와 원본 ZIP의 같은 서버 접속 목록은 모두 업로드에서 제외했습니다. 설계·검증 증빙은 임의로 고치지 않았습니다. 저장소와 릴리스는 비공개 접근 권한을 공유합니다.

## 폴더 변경

| 이전 | 정리 후 |
|---|---|
| `02_참가선정_EventSense/` | `01_참가선정_EventSense/` |
| `01_1차과제_AER/` | `02_1차과제_AER/` |
| `2차과제/팀원초안/` | `03_2차과제_WorldMapper/01_팀원초안/` |
| `2차과제/검토자료/`, 검토 문서 | `03_2차과제_WorldMapper/02_검토자료/` |

Markdown 안내의 경로는 갱신했습니다. 과거 PDF·PPT·로그·제출 ZIP 안의 당시 경로는 증빙으로 유지합니다.
