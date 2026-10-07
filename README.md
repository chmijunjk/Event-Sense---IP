# 공식 DELTA 녹화 데이터

비공개 저장소의 `data/delta-raw` 브랜치에 공식 녹화 ZIP 3개를 보관합니다.
각 ZIP은 제공받은 `digital.zip` 안의 파일을 수정 없이 추출한 것입니다.
코드 작업 브랜치와 별도로 사용할 수 있으며 `main`에 병합할 필요는 없습니다.

| 녹화 ZIP | 파일 크기 (bytes) |
|---|---:|
| `2026-09-15-14-27-41-DELTA.zip` | 86,038,657 |
| `2026-09-22-16-42-32-DELTA.zip` | 79,530,251 |
| `2026-09-22-16-42-44-DELTA.zip` | 89,626,023 |

각 ZIP에는 같은 이름의 `.dvs` 파일이 하나씩 있습니다.
파일별 SHA-256, ZIP 크기, 내부 DVS 크기는 [manifest.json](manifest.json)에 있습니다.

## 다운로드

이 비공개 저장소를 읽을 수 있는 GitHub 인증과 Git LFS가 필요합니다.
기존 코드 작업 폴더의 브랜치를 바꾸지 않으려면 별도 폴더에 받습니다.

```sh
git clone --branch data/delta-raw --single-branch https://github.com/chmijunjk/Event-Sense---IP.git delta-raw
git -C delta-raw lfs install --local
git -C delta-raw lfs pull origin data/delta-raw
git -C delta-raw lfs fsck
```

다운로드 후 ZIP의 실제 크기와 SHA-256을 manifest와 비교합니다.
파일 내용이 `version https://git-lfs.github.com/spec/v1`로 시작하는 짧은 텍스트라면
LFS 포인터만 받은 상태이므로 데이터 다운로드를 완료해야 합니다.
웹의 소스 ZIP 다운로드나 Git 파일 내용 API만으로 실제 데이터가 전달됐다고 판단하지 않습니다.

## 입력 처리 참고

원본 DVS 파일을 그대로 보존했습니다. 파일 앞부분의 비이벤트 word와 첫 COLUMN 이전
그룹은 입력 디코더/어댑터의 동기화 정책에 따라 처리해야 합니다.
이번 업로드에서는 header 제거, 패킷 재정렬, 이벤트 필터링을 하지 않았습니다.
