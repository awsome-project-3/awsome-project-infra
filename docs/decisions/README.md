# 의사결정 기록

- 상태: 🟢 결정 · 🟡 제안 · ⚪ 대체됨
- 문서 구성: 한눈에 보기 → 배경 → 선택지 비교(✅ 선택) → 결정 근거 → 영향 → 전환 조건 → 참고

## 주제별 목록

### 운영 방식

| 번호 | 제목 | 한 줄 요약 | 상태 | 영향 저장소 |
| --- | --- | --- | --- | --- |
| [D-001](D-001-single-environment.md) | 단일 환경으로 시작 | `prod` 1개, 개발 환경은 필요 시 추가 | 🟢 | 전체 |
| [D-007](D-007-branch-strategy.md) | 브랜치 전략과 배포 트리거 | `develop` 병합 = 운영 반영, `main` = 단계 기록 | 🟢 | 전체 |
| [D-013](D-013-shared-aws-account.md) | 같은 계정의 타 프로젝트와 공존 기준 | OIDC 공급자·예산만 공유, 나머지 분리 | 🟢 | 인프라 |

### 인프라 코드

| 번호 | 제목 | 한 줄 요약 | 상태 | 영향 저장소 |
| --- | --- | --- | --- | --- |
| [D-002](D-002-terraform-state-layers.md) | Terraform 상태 레이어 분리와 잠금 | 4개 레이어, S3 네이티브 잠금 | 🟢 | 인프라 |
| [D-003](D-003-terraform-change-flow.md) | Terraform 변경 흐름과 GitHub OIDC | PR plan → `develop` apply, 키 대신 OIDC | 🟢 | 전체 |
| [D-008](D-008-repository-structure.md) | 인프라 저장소 디렉터리 구조 | 데이터·컴퓨팅 수명 분리, 클러스터 안팎 도구 분리 | 🟢 | 인프라 |

### 네트워크·보안

| 번호 | 제목 | 한 줄 요약 | 상태 | 영향 저장소 |
| --- | --- | --- | --- | --- |
| [D-006](D-006-network.md) | 네트워크 구성 | AZ 2개 × 3계층, NAT 1개(변수로 끄기 가능), RDS Single-AZ | 🟢 | 인프라 |
| [D-011](D-011-domain-and-origin-protection.md) | 도메인 미사용과 오리진 보호 | 기본 인증서, ALB 보호 2종, 비밀 헤더로 HTTPS 확인 | 🟢 | 인프라, 백엔드 |
| [D-014](D-014-origin-secret-delivery.md) | CloudFront 비밀 헤더 전달 방식 | KeyValueStore와 함수 사용, Terraform에 비밀값 미저장 | 🟢 | 인프라 |
| [D-015](D-015-grafana-access.md) | 운영 사이트에서 Grafana·CloudWatch 보기 | 관리자 로그인 확인 후 백엔드가 읽기 전용으로 중계 | 🟢 | 전체 |

### 데이터

| 번호 | 제목 | 한 줄 요약 | 상태 | 영향 저장소 |
| --- | --- | --- | --- | --- |
| [D-004](D-004-db-migration.md) | DB 마이그레이션 실행 방식 | 첫 DB는 덤프 복원, 이후 배포 때 Alembic 자동 실행 | 🟢 | 인프라, 백엔드 |
| [D-009](D-009-redis.md) | Redis 운영 방식 | ElastiCache 대신 클러스터 내부 StatefulSet, 디스크 저장 | 🟢 | 인프라, 백엔드 |

### 배포

| 번호 | 제목 | 한 줄 요약 | 상태 | 영향 저장소 |
| --- | --- | --- | --- | --- |
| [D-005](D-005-frontend-static-deploy.md) | 프론트 정적 배포 | 비공개 S3 + CloudFront, CI 직접 배포 | 🟢 | 인프라, 프론트 |
| [D-012](D-012-rag-lambda-deploy.md) | RAG Lambda 배포 방식 | 컨테이너 이미지, 설정은 Terraform·코드는 CI | 🟢 | 인프라, 백엔드 |
| [D-016](D-016-image-tag-automation.md) | 백엔드 병합부터 운영 배포까지 자동화 | 승인은 백엔드 PR에서 1번, 운영 버전은 CI가 자동 기록 | 🟡 | 인프라, 백엔드 |

### 애플리케이션 연동

| 번호 | 제목 | 한 줄 요약 | 상태 | 영향 저장소 |
| --- | --- | --- | --- | --- |
| [D-010](D-010-llm-mcp-in-process.md) | LLM·MCP 호출 구조 | 별도 파드 없이 API 파드 내부 실행 | 🟡 | 인프라, 백엔드 |

## 결정 관계도

```mermaid
%%{init: {"flowchart": {"curve": "step", "nodeSpacing": 60, "rankSpacing": 80, "padding": 20}, "themeVariables": {"fontSize": "14px"}}}%%
flowchart LR
  D001["D-001<br/>단일 환경"]
  D007["D-007<br/>브랜치 전략"]
  D003["D-003<br/>변경 흐름·OIDC"]
  D002["D-002<br/>상태 레이어"]
  D008["D-008<br/>저장소 구조"]
  D006["D-006<br/>네트워크"]
  D009["D-009<br/>Redis"]
  D004["D-004<br/>마이그레이션"]
  D005["D-005<br/>프론트 배포"]
  D011["D-011<br/>도메인·오리진 보호"]
  D010["D-010<br/>LLM·MCP"]
  D012["D-012<br/>RAG Lambda"]
  D013["D-013<br/>계정 공유 기준"]
  D014["D-014<br/>비밀 헤더 전달"]
  D015["D-015<br/>Grafana 보기"]
  D016["D-016<br/>배포 자동화"]
  D001 --> D007 --> D003
  D001 --> D006
  D001 --> D013
  D001 --> D009
  D002 --> D008
  D008 --> D009
  D008 --> D010
  D008 --> D012
  D005 --> D011
  D011 --> D014
  D011 --> D015
  D007 --> D004
  D007 --> D016
  classDef ops fill:#E6F1FB,stroke:#185FA5,color:#0C447C
  classDef code fill:#EEEDFE,stroke:#534AB7,color:#3C3489
  classDef net fill:#E1F5EE,stroke:#0F6E56,color:#085041
  classDef data fill:#FAEEDA,stroke:#854F0B,color:#633806
  classDef deploy fill:#FBEAF0,stroke:#993556,color:#72243E
  classDef app fill:#EFEFEF,stroke:#5E5E5E,color:#2C2C2C
  class D001,D007,D013 ops
  class D002,D003,D008 code
  class D006,D011,D014,D015 net
  class D004,D009 data
  class D005,D012,D016 deploy
  class D010 app
```

**범례** 화살표: 앞 결정을 바탕으로 정한 결정 · 색: 주제 분류 (파랑 = 운영 방식 · 보라 = 인프라 코드 · 초록 = 네트워크·보안 · 주황 = 데이터 · 분홍 = 배포 · 회색 = 애플리케이션 연동)

## 협의 필요

| 번호 | 협의 대상 | 내용 | 전달 문서 |
| --- | --- | --- | --- |
| D-010 | 백엔드 | MCP·LiteLLM 인프로세스 구조 확정, 성능 개선 | [mcp-performance.md](../handoff/backend/mcp-performance.md) |
| D-011 | 백엔드 | 비밀 헤더 검증 미들웨어, HTTPS 인정 처리 | [origin-verify-header.md](../handoff/backend/origin-verify-header.md) |
| D-012 | 백엔드 | Lambda Dockerfile, CI 코드 갱신 | [rag-lambda-and-ci.md](../handoff/backend/rag-lambda-and-ci.md) |
| D-004 | 백엔드 | Alembic 파일 커밋 | [rag-lambda-and-ci.md](../handoff/backend/rag-lambda-and-ci.md) |

## 미결정 사항
- D-016: GitHub App 생성과 룰셋 예외 적용 후 결정으로 변경

## 작성 규칙
- 파일명 `D-<번호>-<영문-이름>.md`, 결정 1건 = 파일 1개
- 섹션 순서 고정: 한눈에 보기 → 1. 배경 → 2. 선택지 비교 → 3. 결정 근거 → 4. 영향 → 5. 전환 조건 → 6. 참고
- 해당 내용이 없으면 "해당 없음" 기재
- 선택한 안은 비교표 열 제목에 ✅
- 긴 세부 내용과 이력은 `6. 참고` 아래 소제목(`### 6-1.`)으로 정리
- 결정 변경 시 기존 문서 유지, 상태 ⚪ 대체됨 + 새 문서 링크 또는 `이력`에 기록
