# 7단계. 프론트와 백엔드 연결

| 단계 | 브랜치 | 상태 | 작업일 | 관련 결정 |
| --- | --- | --- | --- | --- |
| 7 | `feature/frontend-backend-connect` | 🟢 완료 | 2026-12-23 | [D-011](../decisions/D-011-domain-and-origin-protection.md), [D-014](../decisions/D-014-origin-secret-delivery.md) |

## 1. 목표

- 따로 배포된 프론트와 백엔드를 하나의 사이트 주소로 연결
- 실제 사이트에서 로그인, 강의, 튜터, 모의시험 사용
- 프론트와 백엔드 코드는 변경하지 않고 CloudFront 설정만 추가

## 2. 설계

```mermaid
%%{init: {"flowchart": {"curve": "basis", "nodeSpacing": 60, "rankSpacing": 80, "padding": 20, "diagramPadding": 24, "htmlLabels": true}, "themeVariables": {"fontSize": "15px"}}}%%
flowchart LR
  U["<b>사용자</b><br/>사이트 주소 접속"] --> CF["<b>CloudFront</b><br/>경로로 구분"]
  CF -->|"화면 · 그 외 경로"| S3[("<b>S3</b><br/>프론트 빌드 파일")]
  CF ==>|"/api/* · 이번에 추가"| ALB["<b>ALB</b><br/>CloudFront만 허용"]
  ALB ==> API["<b>백엔드 API</b><br/>파드 2대"]
  API --> DB[("<b>RDS · Redis</b>")]
  API --> AI["<b>Bedrock · OpenAI</b>"]

  class U,CF edge
  class ALB net
  class API comp
  class S3,DB data
  class AI ext
  classDef edge fill:#E6F1FB,stroke:#185FA5,color:#0C447C,stroke-width:1.5px
  classDef net fill:#E1F5EE,stroke:#0F6E56,color:#085041,stroke-width:1.5px
  classDef comp fill:#EEEDFE,stroke:#534AB7,color:#3C3489,stroke-width:1.5px
  classDef data fill:#FAEEDA,stroke:#854F0B,color:#633806,stroke-width:1.5px
  classDef ext fill:#EFEFEF,stroke:#5E5E5E,color:#2C2C2C,stroke-width:1.5px
```

**범례** 파랑 = 사용자·CloudFront · 초록 = 네트워크 · 보라 = 백엔드 · 주황 = 데이터 · 회색 = 외부 AI · 굵은 선: 이번 단계에서 연결

### 결정과 이유

| 항목 | 결정 | 이유 |
| --- | --- | --- |
| 화면과 API 주소 | 같은 사이트 주소 사용 | 주소가 다를 때 생기는 브라우저 차단(CORS) 설정 불필요. 프론트가 이미 `/api` 경로 사용 |
| 접속 방식 | `/api/*`는 HTTPS만 허용 | 로그인 정보 보호. HTTP 요청은 이동시키지 않고 거부 |
| 캐시 | 사용 안 함 | 다른 사용자의 응답이 표시되는 상황 방지 |
| 응답 대기 | 60초 | 튜터는 자료 검색과 AI 호출을 이어서 실행 |
| 비밀 헤더 전달 | KeyValueStore와 함수 | Terraform에 비밀값 미저장 ([D-014](../decisions/D-014-origin-secret-delivery.md)) |
| ALB 주소 | 이름으로 조회 | ALB를 다시 만들어 주소가 바뀌어도 코드 변경 불필요 |
| 연결 변수 | `enable_api_origin` | 클러스터를 종료하면 ALB가 없어져 조회 실패. 종료 전에 연결 해제 필요 |
| SPA 라우팅 함수 | `/api/*`에 연결하지 않음 | API 요청이 `index.html`로 바뀌는 문제 방지 |

### 비용

- 고정비 없음. CloudFront 요청과 KeyValueStore 읽기 사용량만큼 소액

### 설계와 달라진 점

| 항목 | 설계 | plan | 이유 |
| --- | --- | --- | --- |
| 변경 개수 | 1 | 3 | CloudFront를 참조하는 버킷 정책과 배포 역할 정책을 Terraform이 다시 계산. 규칙 내용은 동일. 실제 apply는 변경 1 |

## 3. 구현

| 파일 | 내용 |
| --- | --- |
| `frontend/cloudfront.tf` | ALB 오리진, `/api/*` 동작 추가 |
| `frontend/api_origin.tf` | ALB 조회, KeyValueStore, 비밀 헤더 함수 |
| `frontend/functions/api-origin.js` | 요청에 비밀 헤더 추가 |
| `frontend/sync-origin-secret.ps1` | 비밀 헤더 값을 KeyValueStore로 복사 |

## 4. 보안

- 사용자가 비밀 헤더를 직접 보내도 함수가 덮어씀
- 값을 읽지 못하면 요청이 백엔드로 전달되지 않음
- 테스트 계정 비밀번호는 발표 테스트를 위해 유지, 발표 후 정리. 비밀번호가 공개 코드에 없는 것을 확인
- 남은 위험: 회원가입이 공개되어 누구나 튜터를 사용할 수 있음. OpenAI 사용 한도 설정 필요

## 5. 실행 절차

```powershell
# terraform/frontend 폴더에서 실행
terraform plan "-out=tfplan"
terraform apply tfplan
./sync-origin-secret.ps1
terraform plan
```

**연결 해제**: 클러스터 종료 전 또는 문제 발생 시. 화면은 유지되고 API만 중단. 실제 전환은 미실행

```powershell
terraform apply "-var=enable_api_origin=false"
```

## 6. 결과

| 확인 | 결과 |
| --- | --- |
| `fmt`, `validate` | 통과 |
| `plan` | 생성 2, 변경 3, 삭제 0 |
| `plan` (`enable_api_origin = false`) | CloudFront 변경 없음 |
| `apply` | 생성 2, 변경 1, 삭제 0. CloudFront 반영 33초 |
| 비밀 헤더 값 저장 | KeyValueStore와 Secrets Manager 값 일치 |
| 재실행 `plan` | 변경 없음 |

### 동작 테스트 (2026-12-23)

사이트 주소로 인터넷에서 확인

| 구분 | 확인 | 기대 | 결과 |
| --- | --- | --- | --- |
| 화면 | 첫 화면, `/login` 새로고침 | 200 | 200 |
| API 연결 | 로그인하지 않은 요청 | 백엔드의 401 | 401 `AUTH_REQUIRED` |
| 로그인 | 틀린 비밀번호 | 401 | 401 `AUTH_FAILED`. DB·Redis 조회 정상 |
| 없는 API 주소 | 응답 | 백엔드의 404 | 404 |
| 비밀 헤더 위조 | 가짜 값을 넣은 요청 | 덮어쓰기 | 정상 처리 |
| HTTP 접속 | `/api/*` | 거부 | 403 |
| 우회 접속 | ALB 주소로 직접 접속 | 차단 | 차단 |
| 접속자 IP | 로그인 제한 기준 | 실제 접속자 IP | 일치 |
| 보안 헤더 | API 응답 | 적용 | 적용 |
| 실제 계정 | 학생 로그인, 강의 본문, 튜터 답변과 출처 표시 | 성공 | 성공 |
| 실제 계정 | 관리자 로그인, 하네스 화면 | 성공 | 성공 |
| 실제 계정 | 튜터 차단 질문 → 관리자 화면의 차단 기록 | 기록됨 | 기록됨 |
| 실제 계정 | 모의시험 | 성공 | 성공 |

## 7. 이슈와 해결

- 없음

## 8. 다음 단계

- 8단계: RAG Lambda, 9단계: Prometheus·Grafana와 관리자 화면 연동
