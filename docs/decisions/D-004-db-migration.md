# D-004 DB 마이그레이션 실행 방식

| 상태 | 결정일 | 분류 | 영향 저장소 | 관련 결정 |
| --- | --- | --- | --- | --- |
| 🟢 결정 | 2026-12-22 | 데이터 | 인프라, 백엔드 | D-007 |

**한눈에 보기**

| 구분 | 내용 |
| --- | --- |
| **결정** | 첫 DB는 로컬 기준 DB의 덤프로 복원. 이후 변경은 Alembic(백엔드 저장소)을 Argo CD 동기화 중 API보다 먼저 실행되는 Hook Job으로 실행 (`alembic upgrade head`) |
| **이유** | 로컬과 같은 구조·데이터로 시작, 이후 변경은 배포 순서 보장과 1회 실행 |

## 1. 배경

- 롤링 배포 중 여러 파드가 동시에 마이그레이션하면 경합 발생
- RDS가 프라이빗 데이터 서브넷에 있어 클러스터 밖에서 접근 어려움
- 강의, 학습 자료 임베딩, 시험 문제, 하네스 규칙이 로컬 기준 DB에 이미 있어 빈 DB로 시작하면 다시 등록 필요

**배포할 때마다 반영되는 흐름**

```mermaid
%%{init: {"flowchart": {"curve": "basis", "nodeSpacing": 60, "rankSpacing": 70, "padding": 20, "diagramPadding": 24, "htmlLabels": true}, "themeVariables": {"fontSize": "15px"}}}%%
flowchart TB
  subgraph BE["백엔드 저장소"]
    A["<b>마이그레이션 파일 추가</b><br/>PR 생성"] --> B["<b>CI 검사</b><br/>빈 DB에 전체 적용"]
    B --> C["<b>develop 병합</b>"]
    C --> D["<b>이미지 빌드</b><br/>마이그레이션 파일 포함"]
  end

  E[("<b>ECR</b><br/>태그: 커밋 해시")]

  F["<b>인프라 저장소</b><br/>이미지 태그 변경"]

  subgraph K8S["EKS 클러스터"]
    G["<b>Argo CD</b><br/>변경 감지"] --> H["<b>마이그레이션 Job</b><br/>alembic upgrade head"]
    H -->|성공| I["<b>새 API 파드 배포</b>"]
    H -->|실패| J["<b>배포 중단</b><br/>기존 파드 유지"]
  end

  R[("<b>RDS PostgreSQL</b><br/>새 리비전만 적용")]

  D --> E
  E --> F
  F --> G
  H ==>|DB 구조 변경| R
  I -.->|데이터 조회·저장| R

  class A,B,C,D ci
  class F tf
  class E,R store
  class G,H,I ops
  class J fail
  classDef ci fill:#E6F1FB,stroke:#185FA5,color:#0C447C,stroke-width:1.5px
  classDef store fill:#FAEEDA,stroke:#854F0B,color:#633806,stroke-width:1.5px
  classDef tf fill:#EEEDFE,stroke:#534AB7,color:#3C3489,stroke-width:1.5px
  classDef ops fill:#E1F5EE,stroke:#0F6E56,color:#085041,stroke-width:1.5px
  classDef fail fill:#FCEBEB,stroke:#A32D2D,color:#791F1F,stroke-width:1.5px
  style BE fill:#F7FAFE,stroke:#B5D0EC,color:#0C447C
  style K8S fill:#F5FBF9,stroke:#A9DCCB,color:#085041
```

**범례** 파랑 = 백엔드 CI · 보라 = 인프라 저장소 · 초록 = 클러스터 실행 · 주황 = 저장소(이미지, DB) · 빨강 = 실패 경로  
굵은 선: DB 구조 변경 · 점선: 서비스의 데이터 사용

**처음 구성할 때의 순서**

```mermaid
%%{init: {"flowchart": {"curve": "basis", "nodeSpacing": 60, "rankSpacing": 70, "padding": 20, "diagramPadding": 24, "htmlLabels": true}, "themeVariables": {"fontSize": "15px"}}}%%
flowchart LR
  S1["<b>1 · RDS 생성</b><br/>빈 DB"] --> S2["<b>2 · 덤프 복원</b><br/>로컬 기준 DB, 0005"]
  S2 --> S3["<b>3 · 앱 전용 계정</b><br/>접속 주소 저장"]
  S3 --> S4["<b>4 · 첫 마이그레이션</b><br/>0006부터 적용"]
  S4 --> S5["<b>5 · API 시작</b>"]
  S4 -.->|덤프보다 먼저 실행하면| X["<b>복원 충돌</b><br/>테이블이 이미 존재"]

  class S1 tf
  class S2,S3 store
  class S4,S5 ops
  class X fail
  classDef ci fill:#E6F1FB,stroke:#185FA5,color:#0C447C,stroke-width:1.5px
  classDef store fill:#FAEEDA,stroke:#854F0B,color:#633806,stroke-width:1.5px
  classDef tf fill:#EEEDFE,stroke:#534AB7,color:#3C3489,stroke-width:1.5px
  classDef ops fill:#E1F5EE,stroke:#0F6E56,color:#085041,stroke-width:1.5px
  classDef fail fill:#FCEBEB,stroke:#A32D2D,color:#791F1F,stroke-width:1.5px
```

**범례** 보라 = Terraform · 주황 = 데이터 준비 · 초록 = 클러스터 실행 · 빨강 = 순서가 바뀐 경우

| 구분 | DB 덤프 | 마이그레이션 |
| --- | --- | --- |
| 실행 시점 | 처음 한 번 | 배포할 때마다 자동 |
| 반영 내용 | 구조와 데이터 | 구조 변경만 |

- GitHub에서 그림 위에 마우스를 올리면 나오는 버튼으로 확대, 축소, 이동, 전체 화면 보기 가능

## 2. 선택지 비교

| 항목 | 앱 시작 시 실행 | CI에서 직접 실행 | ✅ Argo CD Hook Job |
| --- | --- | --- | --- |
| 동시 실행 | 파드 수만큼 경합 | 1회 | 1회 |
| RDS 접근 | 클러스터 내부 | 프라이빗 서브넷 접근 필요 | 클러스터 내부 |
| 실패 시 | 파드 크래시 루프 | 배포와 불일치 가능 | Sync 중단, 기존 파드 유지 |
| 가시성 | 파드 로그 | CI 로그 | Argo CD 화면 |

## 3. 결정 근거

1. 12-Factor XII: 관리 작업은 같은 코드·환경의 일회성 프로세스로 실행
2. 동기화 순서(sync-wave)로 비밀값 준비 → 마이그레이션 → API 순서 보장
3. 실패 시 Sync가 멈춰 기존 서비스 유지
4. 덤프에 `alembic_version`(`0005`)이 포함되어 복원 후 Alembic이 다음 리비전부터 이어서 실행

## 4. 영향

- **인프라**
  - [x] RDS 생성 후 로컬 기준 DB 덤프를 1회 복원, 테이블별 행 수 비교
  - [ ] 덤프 파일은 Git 제외 위치에 보관, 복원 후 계정 비밀번호 변경
  - [x] `gitops/apps/api/templates/migration-job.yaml` 작성 (API와 같은 이미지)
  - [x] `DATABASE_URL`을 External Secrets로 주입
- **백엔드**
  - [x] `alembic.ini`, `migrations/env.py`, 리비전 파일 `0001`~`0007` 커밋
  - [x] 첫 리비전에 `CREATE EXTENSION IF NOT EXISTS vector`
  - [ ] 컬럼 삭제·이름 변경은 두 번의 배포로 분리 (Expand-Contract)
- **프론트**: 해당 없음

## 5. 전환 조건

- 마이그레이션 시간이 배포 시간 제한을 넘는 경우 별도 수동 Job으로 분리 검토

## 6. 참고

### 6-1. 규칙 상세

- Expand-Contract: 새 컬럼 추가 → 코드 전환 → 다음 배포에서 기존 컬럼 삭제
- RAG Lambda가 같은 DB 사용 시 스키마 소유는 백엔드 Alembic 단일
- `checkpoint*` 테이블 4개는 LangGraph가 생성하는 테이블로 Alembic 관리 대상 제외
- 상세 전달 사항: [handoff/backend/rag-lambda-and-ci.md](../handoff/backend/rag-lambda-and-ci.md)

### 6-2. 이력

| 날짜 | 이전 | 변경 | 이유 |
| --- | --- | --- | --- |
| 2026-12-23 | DB 구조를 Alembic으로만 생성 | 첫 DB는 덤프 복원, 이후 변경만 Alembic | 로컬에서 검증한 데이터와 같은 상태로 시작 |
| 2026-12-23 | PreSync Hook | Sync Hook + 순서 지정 | PreSync는 비밀값(ExternalSecret)보다 먼저 실행되어 첫 배포 실패 |
