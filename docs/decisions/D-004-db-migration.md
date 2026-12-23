# D-004 DB 마이그레이션 실행 방식

| 상태 | 결정일 | 분류 | 영향 저장소 | 관련 결정 |
| --- | --- | --- | --- | --- |
| 🟢 결정 | 2026-12-22 | 데이터 | 인프라, 백엔드 | D-007 |

**한눈에 보기**

| 구분 | 내용 |
| --- | --- |
| **결정** | 첫 DB는 로컬 기준 DB의 덤프로 복원. 이후 변경은 Alembic(백엔드 저장소)을 Argo CD PreSync Hook Job으로 실행 (`alembic upgrade head`) |
| **이유** | 로컬과 같은 구조·데이터로 시작, 이후 변경은 배포 순서 보장과 1회 실행 |

## 1. 배경

- 롤링 배포 중 여러 파드가 동시에 마이그레이션하면 경합 발생
- RDS가 프라이빗 데이터 서브넷에 있어 클러스터 밖에서 접근 어려움
- 강의, 학습 자료 임베딩, 시험 문제, 하네스 규칙이 로컬 기준 DB에 이미 있어 빈 DB로 시작하면 다시 등록 필요

```mermaid
%%{init: {"flowchart": {"curve": "step", "nodeSpacing": 70, "rankSpacing": 90, "padding": 24, "diagramPadding": 24, "htmlLabels": true}, "themeVariables": {"fontSize": "14px"}}}%%
flowchart TB
  A["백엔드 CI<br/>빌드 · ECR 푸시"] --> B["인프라 저장소<br/>image.tag 갱신"]
  B --> C["Argo CD<br/>변경 감지"]
  C --> D["PreSync Job<br/>alembic upgrade head"]
  D -->|성공| E["Deployment<br/>롤링 업데이트"]
  D -->|실패| F["Sync 중단<br/>기존 파드 유지"]
  class A,B ci
  class C,D,E ops
  class F fail
  classDef edge fill:#E6F1FB,stroke:#185FA5,color:#0C447C
  classDef net fill:#E1F5EE,stroke:#0F6E56,color:#085041
  classDef comp fill:#EEEDFE,stroke:#534AB7,color:#3C3489
  classDef data fill:#FAEEDA,stroke:#854F0B,color:#633806
  classDef sec fill:#FBEAF0,stroke:#993556,color:#72243E
  classDef ext fill:#EFEFEF,stroke:#5E5E5E,color:#2C2C2C
  classDef ci fill:#E6F1FB,stroke:#185FA5,color:#0C447C
  classDef tf fill:#EEEDFE,stroke:#534AB7,color:#3C3489
  classDef ops fill:#E1F5EE,stroke:#0F6E56,color:#085041
  classDef fail fill:#FCEBEB,stroke:#A32D2D,color:#791F1F
```

**범례** 파랑 = CI(GitHub Actions) · 보라 = Terraform · 초록 = 운영·실행 · 빨강 = 실패 경로

## 2. 선택지 비교

| 항목 | 앱 시작 시 실행 | CI에서 직접 실행 | ✅ PreSync Job |
| --- | --- | --- | --- |
| 동시 실행 | 파드 수만큼 경합 | 1회 | 1회 |
| RDS 접근 | 클러스터 내부 | 프라이빗 서브넷 접근 필요 | 클러스터 내부 |
| 실패 시 | 파드 크래시 루프 | 배포와 불일치 가능 | Sync 중단, 기존 파드 유지 |
| 가시성 | 파드 로그 | CI 로그 | Argo CD 화면 |

## 3. 결정 근거

1. 12-Factor XII: 관리 작업은 같은 코드·환경의 일회성 프로세스로 실행
2. PreSync로 새 파드 배포 전에 스키마 반영 보장
3. 실패 시 Sync가 멈춰 기존 서비스 유지
4. 덤프에 `alembic_version`(`0005`)이 포함되어 복원 후 Alembic이 다음 리비전부터 이어서 실행

## 4. 영향

- **인프라**
  - [ ] RDS 생성 후 로컬 기준 DB 덤프를 1회 복원, 테이블별 행 수 비교
  - [ ] 덤프 파일은 Git 제외 위치에 보관, 복원 후 계정 비밀번호 변경
  - [ ] `gitops/apps/api/templates/migration-job.yaml` 작성 (API와 같은 이미지)
  - [ ] `DATABASE_URL`을 External Secrets로 주입
- **백엔드**
  - [ ] `alembic.ini`, `migrations/env.py`, 리비전 파일 `0001`~`0005` 커밋 (파일 확보, 저장소 미반영)
  - [ ] 첫 리비전에 `CREATE EXTENSION IF NOT EXISTS vector`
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
