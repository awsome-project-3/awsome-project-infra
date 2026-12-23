# 6단계. gitops: Argo CD와 API 첫 배포

| 단계 | 브랜치 | 상태 | 작업일 | 관련 결정 |
| --- | --- | --- | --- | --- |
| 6 | `feature/gitops-bootstrap` | 🟢 완료 | 2026-12-23 | [D-004](../decisions/D-004-db-migration.md), [D-008](../decisions/D-008-repository-structure.md), [D-009](../decisions/D-009-redis.md), [D-011](../decisions/D-011-domain-and-origin-protection.md) |

## 1. 목표

- `develop`에 병합한 내용이 클러스터에 자동으로 반영되는 구조 구성
- 비밀값 전달, 로드밸런서, Redis 구성
- 마이그레이션 `0006`, `0007` 적용 후 API 첫 배포

## 2. 설계

| 항목 | 설정 | 이유 |
| --- | --- | --- |
| Argo CD | 차트 10.20.13 (v3.6.7), 외부 미공개 | `develop` 기준 자동 동기화 |
| External Secrets | 차트 3.0.0, 보관함 4개만 읽기 | Secrets Manager 값을 API에 전달 |
| ALB 컨트롤러 | 차트 3.8.0 | Ingress를 보고 ALB 생성 |
| Redis | 7.4.12, 1대, gp3 1Gi, AOF | 로컬과 같은 버전, 재시작 시 답안 유지 |
| API | 2대, 두 노드에 분산 | 한 대가 멈춰도 서비스 유지 |
| 마이그레이션 | API보다 먼저 실행 | 실패 시 새 API 미배포 |

### 배포 순서

```mermaid
%%{init: {"flowchart": {"curve": "basis", "nodeSpacing": 50, "rankSpacing": 60, "padding": 18, "diagramPadding": 24, "htmlLabels": true}, "themeVariables": {"fontSize": "15px"}}}%%
flowchart LR
  I["<b>install.ps1</b><br/>최초 1회"] --> R["<b>루트 앱</b><br/>develop 감시"]
  R --> P["<b>1 · 공통 도구</b><br/>External Secrets<br/>ALB 컨트롤러"]
  P --> C["<b>2 · 공통 설정</b><br/>디스크 종류<br/>비밀값 저장소"]
  C --> D["<b>3 · Redis</b>"]
  D --> S["<b>4-1 · API 준비</b><br/>계정 · 설정 · 비밀값"]
  S --> M["<b>4-2 · 마이그레이션</b><br/>alembic upgrade head"]
  M -->|성공| A["<b>4-3 · API 2대</b><br/>ALB 연결"]
  M -->|실패| F["<b>배포 중단</b><br/>기존 파드 유지"]
  class I tf
  class R,P,C ops
  class D,S store
  class M,A ops
  class F fail
  classDef store fill:#FAEEDA,stroke:#854F0B,color:#633806,stroke-width:1.5px
  classDef tf fill:#EEEDFE,stroke:#534AB7,color:#3C3489,stroke-width:1.5px
  classDef ops fill:#E1F5EE,stroke:#0F6E56,color:#085041,stroke-width:1.5px
  classDef fail fill:#FCEBEB,stroke:#A32D2D,color:#791F1F,stroke-width:1.5px
```

**범례** 보라 = 수동 설치 · 초록 = 실행 · 주황 = 데이터와 설정 · 빨강 = 실패 경로

### 공개 저장소에 쓰지 않는 값

| 값 | 전달 방법 |
| --- | --- |
| 계정 ID(이미지 주소), 콘텐츠 버킷 이름, VPC ID, ALB 보안 그룹 ID | `install.ps1`이 `terraform output`에서 읽어 클러스터의 루트 앱에만 저장 |
| DB 주소, 서명 키, OpenAI 키, 비밀 헤더 | Secrets Manager → External Secrets |

### 설계·계획과 달라진 점

| 항목 | 이전 | 변경 | 이유 | 영향 |
| --- | --- | --- | --- | --- |
| 마이그레이션 실행 시점 | PreSync | 동기화 중 API보다 앞 순서 | PreSync는 비밀값 준비보다 먼저 실행되어 첫 배포 실패 | API보다 먼저 실행하는 원칙은 동일 |
| 비밀 헤더 검증 | 처음에는 생략, CloudFront 연결 때 적용 | 첫 배포부터 적용 | CloudFront 연결 전 직접 접근 차단 | 7단계 전 테스트는 헤더를 직접 넣어 확인 |
| 루트 앱 파일 | `root-app.yaml` | `root-app.json` | 설치 스크립트에서 값을 넣어 등록 | 없음 |
| 이미지 태그 갱신 | 백엔드 CI가 자동 갱신 | 당분간 PR로 직접 변경 | 자동화하려면 `develop` PR 필수 규칙의 예외 필요 | 배포마다 인프라 PR 1개 |

### 비용

- ALB: 하루 약 0.8달러 (공인 IP 포함 대략치)
- Redis 디스크 1Gi: 소액

## 3. 구현

| 위치 | 내용 |
| --- | --- |
| `gitops/argocd/install/` | 설치값, 최초 설치 스크립트 |
| `gitops/argocd/root-app.json` | 루트 앱 |
| `gitops/argocd/apps/` | 하위 앱 5개와 배포 순서 |
| `gitops/platform/` | External Secrets, ALB 컨트롤러 설치값, 디스크 종류, 비밀값 저장소 |
| `gitops/apps/redis/` | StatefulSet, 내부 Service |
| `gitops/apps/api/` | API Helm 차트: 설정, 비밀값, 마이그레이션, 파드, Ingress |

- 새 버전 배포: `gitops/apps/api/values.yaml`의 `image.tag`를 백엔드 커밋 해시로 바꿔 `develop`에 병합

## 4. 보안

| 항목 | 적용 내용 |
| --- | --- |
| Argo CD | 외부 미공개. `kubectl port-forward`로만 접속 |
| 비밀값 | Git에 저장하지 않음. `awsome` 네임스페이스에서만 비밀값 저장소 사용 가능 |
| 파드 | 관리자 권한 없는 사용자, 권한 상승 차단, 불필요한 시스템 권한 제거 |
| ALB | CloudFront IP만 허용, API가 비밀 헤더 추가 검증 |

- 남은 위험: Redis는 비밀번호 없이 클러스터 내부에서만 접속. 다른 파드의 접근을 막는 네트워크 정책 미적용

## 5. 실행 절차

1. Secrets Manager 보관함 4개에 값 저장. 서명 키와 비밀 헤더는 무작위 48자로 생성, 화면 미출력
2. 6단계 코드를 `develop`에 병합
3. 최초 1회 설치

```powershell
./gitops/argocd/install/install.ps1
```

4. 배포 상태 확인

```powershell
aws eks update-kubeconfig --name awsome-prod-eks --region ap-northeast-2
kubectl get applications -n argocd
kubectl get pods -n awsome
```

**Argo CD 화면 접속** (관리 접속이 허용된 PC에서만 가능)

```powershell
kubectl port-forward -n argocd svc/argocd-server 8080:443
```

- 주소 `https://localhost:8080`, 사용자 `admin`
- 초기 비밀번호는 `argocd` 네임스페이스의 `argocd-initial-admin-secret`에 저장

## 6. 결과

| 확인 | 결과 |
| --- | --- |
| 차트 렌더링 (Argo CD, External Secrets, ALB 컨트롤러, 앱 목록, API) | 성공 |
| 클러스터 모의 적용 (디스크 종류, Redis, API) | 성공 |
| ExternalSecret, Application 규격 검사 | 8개 통과 |
| 저장소의 계정 ID, 리소스 ID 포함 여부 | 없음 |
| 설치 | Argo CD와 하위 앱 5개 모두 `Synced`, `Healthy` |
| 배포 순서 | 공통 도구 → 공통 설정 → Redis → 마이그레이션 → API 순서대로 진행 |

### 동작 테스트 (2026-12-23)

운영 데이터에 기록을 남기지 않도록 읽기 위주로 확인

| 구분 | 확인 | 기대 | 결과 |
| --- | --- | --- | --- |
| 마이그레이션 | `0006`, `0007` 적용 | 성공 | `0007`, 검색 인덱스 2개 생성 |
| API | 2대를 서로 다른 노드에 배치 | 정상 | 정상, 재시작 0회 |
| 비밀 헤더 | 없음·틀림 | 거부 | 403 `ORIGIN_FORBIDDEN` |
| HTTPS 인정 | 헤더가 맞는 로그인 요청 | HTTPS 오류 없음 | 틀린 비밀번호에 401 `AUTH_FAILED` |
| 로그인 필수 | 토큰 없는 요청 | 거부 | 401 `AUTH_REQUIRED` |
| DB | 이전한 데이터 조회 | 일치 | 계정 4, 강의 8, 임베딩 243 |
| RAG 검색 | 질문을 Titan으로 임베딩 후 검색 | 관련 자료 | 1위 자료가 질문 주제와 일치 (유사도 0.787) |
| OpenAI | 튜터·답변 검사 모델 호출 | 응답 | 정상. 튜터 3.6초 |
| AWS 문서 검색 | MCP 호출 | 결과 반환 | 3건, 4.3초 |
| Redis | 파드 삭제 후 데이터 확인 | 유지 | 유지 |
| ALB | 관리자 PC에서 직접 접속 | 차단 | 차단 |

- 실제 계정으로 로그인해 질문하는 전체 흐름은 CloudFront를 연결하는 7단계에서 확인

## 7. 이슈와 해결

| 이슈 | 원인 | 해결 |
| --- | --- | --- |
| External Secrets 렌더링 실패 | `processPushSecret`만 끄면 설정 충돌 | `processClusterPushSecret`도 함께 끔 |
| Helm 차트 조회 실패 | PC의 Helm 설정에 오래된 저장소 기록 존재 | 임시 설정 폴더로 조회, 기존 설정은 유지. `install.ps1`에도 반영 |
| OpenAI 키 인증 실패(401) | 값 앞에 `OPENAI_API_KEY=`까지 함께 저장 | 설치 전 확인에서 발견, 키만 다시 저장 |

## 8. 다음 단계

- 7단계: CloudFront `/api/*` → ALB 연결, 비밀 헤더 추가, 테스트 계정 비밀번호 변경
