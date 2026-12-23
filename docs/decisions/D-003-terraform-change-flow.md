# D-003 Terraform 변경 흐름과 GitHub OIDC

| 상태 | 결정일 | 분류 | 영향 저장소 | 관련 결정 |
| --- | --- | --- | --- | --- |
| 🟢 결정 | 2026-12-22 | 인프라 코드 | 인프라, 백엔드, 프론트 | D-007 |

**한눈에 보기**

| 구분 | 내용 |
| --- | --- |
| **결정** | PR에서 자동 `plan`, `develop` 병합 후 `apply`. CI 인증은 GitHub OIDC 역할 |
| **이유** | 개인 Access Key 저장 없이 저장소·브랜치 단위 임시 권한 사용 |

## 1. 배경

- 현재 인프라 담당자 1명이 로컬에서 apply
- 팀원 참여 시 PR 기반 검토와 CI 실행 필요
- 개인 AWS 계정 사용으로 키 유출 시 피해가 큼

```mermaid
%%{init: {"flowchart": {"curve": "step", "nodeSpacing": 70, "rankSpacing": 90, "padding": 24, "diagramPadding": 24, "htmlLabels": true}, "themeVariables": {"fontSize": "14px"}}}%%
flowchart LR
  A["PR 생성"] --> B["fmt · validate"] --> C["plan<br/>plan 역할"] --> D["PR 코멘트"]
  D --> E["승인"] --> F["develop 병합"] --> G["apply<br/>apply 역할"]
  class A,B,D,E,F ci
  class C,G tf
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

**범례** 파랑 = GitHub Actions · 보라 = Terraform 실행

## 2. 선택지 비교

| 항목 | 개인 Access Key를 Secret에 저장 | ✅ GitHub OIDC 역할 |
| --- | --- | --- |
| 자격 증명 수명 | 만료 없음 | 실행마다 1시간 |
| 권한 범위 | 개인 계정 전체 | 역할별 최소 권한 |
| 사용 조건 | 워크플로 수정 가능자 누구나 | 지정 저장소·브랜치만 |
| 감사 기록 | 모든 작업이 개인 이름 | 역할·실행 단위 구분 |
| 유출 시 | 계정 전체 위험 | 해당 역할, 1시간 |

## 3. 결정 근거

1. 개인 계정 키 유출 시 계정 전체 위험, 비용 사고 가능
2. OIDC는 저장되는 키가 없어 유출 대상 자체가 없음
3. plan·apply 역할 분리로 PR 단계에서는 읽기 권한만 사용

## 4. 영향

- **인프라**
  - [ ] `foundation/github_oidc.tf`에 기존 OIDC 공급자 조회([D-013](D-013-shared-aws-account.md))와 `tf-plan` 역할 (`backend-ci`는 6단계, `tf-apply`는 9단계에서 생성)
  - [x] `frontend/deploy_role.tf`에 `frontend-deploy` 역할
  - [ ] `terraform-plan.yml`, `terraform-apply.yml` 작성 (2단계 전환 시)
  - [ ] 루트 계정 MFA, AWS Budgets 알림(50·80·100%)
- **백엔드**
  - [ ] CI에서 `awsome-prod-backend-ci` 역할 사용, Access Key 저장 금지
- **프론트**
  - [ ] CI에서 `awsome-prod-frontend-deploy` 역할 사용, Access Key 저장 금지

## 5. 전환 조건

- 팀원이 인프라 PR을 올리기 시작하면 2단계(CI apply)로 전환

## 6. 참고

### 6-1. OIDC 역할 목록

| 역할 | 사용 조건 | 권한 | 위치 |
| --- | --- | --- | --- |
| `awsome-prod-tf-plan` | 인프라 저장소 PR | 읽기 전용, 비밀값·데이터 내용 읽기 거부. 잠금 없이 실행(`-lock=false`) | `foundation` |
| `awsome-prod-tf-apply` | 인프라 저장소 `develop` | 리소스 변경 | `foundation` |
| `awsome-prod-backend-ci` | 백엔드 저장소 `develop` | ECR 푸시, RAG Lambda 코드 갱신 | `foundation` |
| `awsome-prod-frontend-deploy` | 프론트 저장소 `develop` | 프론트 버킷 쓰기, CloudFront 무효화 | `frontend` |

### 6-2. 신뢰 조건 형식

- GitHub 토큰의 `sub`에 조직·저장소 이름과 고유 ID를 함께 사용
- 형식 `repo:<조직>@<조직 ID>/<저장소>@<저장소 ID>:<실행 조건>`
- 실행 조건: PR은 `pull_request`, 브랜치는 `ref:refs/heads/develop`
- 같은 이름의 저장소를 다시 만들어도 ID가 달라 역할 사용 불가

### 6-3. 이력

- 최초 결정: `main` 병합 후 `apply`
- 변경: [D-007](D-007-branch-strategy.md)에 따라 `develop` 병합 후 `apply`
- 변경: 역할 이름에 환경 표기 추가(`awsome-prod-*`), apply 역할 생성 시점을 9단계로 이동

