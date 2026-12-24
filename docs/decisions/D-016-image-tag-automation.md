# D-016. 백엔드 병합부터 운영 배포까지 자동화

## 한눈에 보기

| 항목 | 내용 |
| --- | --- |
| 상태 | 🟢 결정 (2026-12-24 구현) |
| 결정일 | 2026-12-24 |
| 결정 | 백엔드 CI가 이미지를 올린 뒤 인프라 저장소의 `image.tag`를 자동 변경. 배포 승인은 백엔드 PR에서 한 번만 진행 |
| 영향 저장소 | 인프라, 백엔드 |
| 관련 결정 | [D-004](D-004-db-migration.md), [D-007](D-007-branch-strategy.md) |

## 1. 배경

### 문제 상황

- 백엔드 PR을 병합해도 이미지만 만들어지고 운영 API는 이전 버전 유지
- 인프라 저장소의 `gitops/apps/api/values.yaml`에서 버전 한 줄을 바꾸는 PR을 따로 올려야 배포
- 2026-12-24 실제 사례: 프론트와 백엔드를 병합했지만 버전 변경 PR이 남아 "최근 사용자 질문" 카드에 조회 실패 안내 표시

### 원인

- 인프라 저장소 `develop`은 PR과 승인 1명이 필수라 CI가 직접 변경할 수 없음
- 예외를 허용하는 방식을 정하지 못해 6단계에서 수동 변경으로 시작 ([기록](../build-log/06-gitops-bootstrap.md))

### 문제가 되는 이유

| 문제 | 영향 |
| --- | --- |
| 같은 변경을 두 번 승인 | 인프라 PR에는 커밋 해시만 보여 코드를 검토할 수 없음 |
| 인프라 담당이 있어야 배포 가능 | 백엔드 담당이 병합해도 배포 완료 불가 |
| 저장소별 배포 시점이 다름 | 프론트가 먼저 배포되면 아직 없는 API 호출 |

## 2. 선택지 비교

| 기준 | ✅ 백엔드 CI가 태그 변경 | Argo CD Image Updater | 자동 PR 생성 | 기존 유지 |
| --- | --- | --- | --- | --- |
| 사람이 할 일 | 백엔드 PR 병합 | 백엔드 PR 병합 | 인프라 PR 병합 추가 | 인프라 PR 작성과 병합 |
| 운영 버전 기록 | Git 커밋 | 설정에 따라 Git에 남지 않음 | Git 커밋 | Git 커밋 |
| 추가 구성 | GitHub App, 룰셋 예외 | 클러스터에 도구 설치, ECR 권한 | GitHub App | 없음 |
| 되돌리기 | 태그 커밋 Revert | 별도 고정 설정 필요 | 태그 PR Revert | 태그 PR Revert |
| 단점 | 앱 키 관리 필요 | 운영할 도구 증가 | 수동 단계 남음 | 배포 지연과 누락 |

## 3. 결정 근거

### 승인 위치

**변경 내용을 검토할 수 있는 저장소에서 승인**

| 변경 | 승인하는 곳 | 이유 |
| --- | --- | --- |
| API 코드 | 백엔드 PR | 코드와 테스트 결과를 볼 수 있음 |
| 서버 수, 포트, 환경 변수, 권한 | 인프라 PR | 운영 구성의 변경 |
| API 버전 번호 | 승인 없이 자동 기록 | 백엔드 PR에서 이미 승인됨 |

### 이전 흐름

```mermaid
%%{init: {"flowchart": {"curve": "basis", "nodeSpacing": 55, "rankSpacing": 65, "padding": 20, "diagramPadding": 24, "htmlLabels": true}, "themeVariables": {"fontSize": "15px"}}}%%
flowchart LR
  A["<b>백엔드 PR</b><br/>검사 · 승인 · 병합"] ==> B["<b>백엔드 CI</b><br/>이미지 빌드 · ECR 업로드"]
  B -.->|"여기서 멈춤"| C["<b>인프라 PR</b><br/>버전 한 줄 변경 · 다시 승인"]
  C ==> D["<b>Argo CD</b><br/>변경 감지"]
  D ==> E["<b>운영 API</b><br/>한 대씩 교체"]

  class A human
  class B ci
  class C manual
  class D,E ops
  classDef human fill:#E6F1FB,stroke:#185FA5,color:#0C447C,stroke-width:1.5px
  classDef ci fill:#EEEDFE,stroke:#534AB7,color:#3C3489,stroke-width:1.5px
  classDef manual fill:#FCEBEB,stroke:#A32D2D,color:#791F1F,stroke-width:1.5px
  classDef ops fill:#E1F5EE,stroke:#0F6E56,color:#085041,stroke-width:1.5px
```

### 개선 흐름

```mermaid
%%{init: {"flowchart": {"curve": "basis", "nodeSpacing": 55, "rankSpacing": 65, "padding": 20, "diagramPadding": 24, "htmlLabels": true}, "themeVariables": {"fontSize": "15px"}}}%%
flowchart LR
  A["<b>백엔드 PR</b><br/>검사 · 승인 · 병합"] ==> B["<b>백엔드 CI</b><br/>이미지 빌드 · ECR 업로드"]
  B ==>|"업로드 성공 시"| C["<b>태그 자동 변경</b><br/>인프라 develop에 커밋"]
  C ==> D["<b>Argo CD</b><br/>변경 감지"]
  D ==> E["<b>운영 API</b><br/>한 대씩 교체"]
  K["<b>GitHub App</b><br/>인프라 저장소 전용 단기 토큰"] -.-> C

  class A human
  class B,C ci
  class D,E ops
  class K key
  classDef human fill:#E6F1FB,stroke:#185FA5,color:#0C447C,stroke-width:1.5px
  classDef ci fill:#EEEDFE,stroke:#534AB7,color:#3C3489,stroke-width:1.5px
  classDef ops fill:#E1F5EE,stroke:#0F6E56,color:#085041,stroke-width:1.5px
  classDef key fill:#FAEEDA,stroke:#854F0B,color:#633806,stroke-width:1.5px
```

**범례** 파랑 = 사람이 하는 일 · 보라 = 백엔드 CI · 빨강 = 없앨 수동 단계 · 초록 = 클러스터 · 주황 = 인증 · 굵은 선: 배포 경로

### 이유

| 결정 | 이유 |
| --- | --- |
| GitHub App 사용 | 조직에서 배포 키 사용이 꺼져 있음. 개인 토큰은 개인 계정에 묶이고 권한 범위가 넓음 |
| 운영 버전은 계속 Git에 기록 | 배포 이력 확인과 되돌리기 유지 |
| 이미지 업로드가 끝난 뒤 태그 변경 | 없는 이미지를 배포하는 상황 방지 |
| 백엔드 룰셋에 `verify`, `image` 통과 필수 추가 | 병합이 곧 운영 배포. 이전에는 검사가 실패해도 병합 가능 |

## 4. 영향

| 저장소 | 변경 |
| --- | --- |
| GitHub 조직 | 인프라 저장소에만 설치하는 GitHub App 생성. 권한은 `Contents` 쓰기 1개 |
| 인프라 | `develop` 룰셋의 예외에 GitHub App 추가 |
| 백엔드 | Deploy 워크플로에 태그 변경 작업 추가, App ID와 비밀키를 Secrets에 등록, 룰셋에 검사 통과 필수 추가 |

**남은 위험**
- 앱 비밀키가 유출되면 인프라 저장소의 파일 전체를 변경 가능. 권한을 파일 단위로 좁힐 수 없음
- 백엔드 병합이 곧 운영 배포가 되므로 리뷰와 검사의 중요도 증가
- 프론트가 새 API를 사용하면 백엔드 배포 완료 후 프론트 병합 필요

## 5. 전환 조건

- 운영 전 확인용 환경이 추가되면 운영 배포에만 별도 승인 단계 추가
- 배포할 서비스가 많아지면 Argo CD Image Updater 재검토

## 6. 참고

### 6-1. 수동 배포 방법

1. 백엔드 Deploy 성공 확인
2. `gitops/apps/api/values.yaml`의 `image.tag`를 백엔드 `develop`의 커밋 해시로 변경
3. 인프라 PR 병합

자동화가 실패했을 때 사용. 운영 API는 이전 버전으로 계속 동작

### 6-2. 첫 실행에서 생긴 문제

| 항목 | 내용 |
| --- | --- |
| 증상 | 이미지 업로드는 성공, `release-api`는 토큰 발급 단계에서 실패 |
| 원인 | 비밀키 파일 경로가 달라 `RELEASE_APP_PRIVATE_KEY`가 빈 값으로 등록됨. 등록 명령은 빈 값도 성공으로 표시 |
| 해결 | 파일 경로를 지정해 다시 등록하고 실패한 작업만 재실행 |
| 영향 | 없음. 실패하는 동안 운영 API는 이전 버전 유지 |

### 6-3. 비밀키 교체

1. GitHub 조직 설정 → GitHub Apps → `awsome-project-release` → Credentials → Key pairs에서 새 키 생성
2. 백엔드 Secrets의 `RELEASE_APP_PRIVATE_KEY` 교체 후 이전 키 삭제
3. PC에 내려받은 키 파일 삭제