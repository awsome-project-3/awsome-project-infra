# D-014 CloudFront 비밀 헤더 전달 방식

| 상태 | 결정일 | 분류 | 영향 저장소 | 관련 결정 |
| --- | --- | --- | --- | --- |
| 🟢 결정 | 2026-12-23 | 네트워크·보안 | 인프라 | D-002, D-011 |

**한눈에 보기**

| 구분 | 내용 |
| --- | --- |
| **결정** | 비밀 헤더 값을 CloudFront KeyValueStore에 두고, CloudFront 함수가 `/api/*` 요청에 헤더로 추가 |
| **이유** | Terraform 코드와 상태에 비밀값이 남지 않고, 값 교체 시 apply가 필요 없음 |

## 1. 배경

- 백엔드는 `X-Origin-Verify` 값이 맞는 요청만 허용 ([D-011](D-011-domain-and-origin-protection.md)). CloudFront와 백엔드가 같은 값을 알아야 함
- 원본은 Secrets Manager에 있고 백엔드는 External Secrets로 이미 사용 중. CloudFront는 요청마다 Secrets Manager를 읽을 수 없음
- 프로젝트 규칙: 비밀값은 Terraform으로 관리하지 않음. 상태 파일에 평문으로 저장되기 때문

### 용어

| 용어 | 설명 |
| --- | --- |
| CloudFront KeyValueStore | CloudFront 안의 작은 저장 공간. 이름과 값을 한 쌍씩 저장. GitHub 저장소나 S3와 다름 |
| CloudFront 함수 | 요청이 지나갈 때 실행되는 짧은 코드. KeyValueStore를 읽을 수 있음 |

## 2. 선택지 비교

| 항목 | Terraform에서 직접 설정 | ✅ KeyValueStore + 함수 | Lambda@Edge에서 조회 |
| --- | --- | --- | --- |
| 비밀값 위치 | Terraform 상태 파일에 평문 저장 | Secrets Manager, KeyValueStore | Secrets Manager |
| 규칙 준수 | 예외 필요 | 준수 | 준수 |
| 값 교체 | 코드 변경 없이도 apply 필요 | 스크립트 1회 실행, 수 초 내 반영 | 캐시 시간 후 반영 |
| 구성 요소 | 추가 없음 | 저장 공간 1개, 함수 1개 | 함수 1개, 미국 리전 역할과 배포 |
| 값을 읽지 못할 때 | 해당 없음 | 요청 실패. 보안은 유지 | 구현에 따라 다름 |
| PR plan 권한 | 비밀값 읽기 권한 필요 | 불필요 | 불필요 |

## 3. 결정 근거

1. 비밀값을 Terraform에 두지 않는 규칙을 예외 없이 유지
2. CI의 plan 역할에 비밀값 읽기 권한을 주지 않아도 됨
3. 값이 없거나 읽지 못하면 요청이 거부되는 안전한 방향으로 실패
4. Lambda@Edge보다 구성이 단순하고 응답 지연이 작음

### 값이 전달되는 경로

```mermaid
%%{init: {"flowchart": {"curve": "basis", "nodeSpacing": 60, "rankSpacing": 80, "padding": 20, "diagramPadding": 24, "htmlLabels": true}, "themeVariables": {"fontSize": "15px"}}}%%
flowchart LR
  SM["<b>Secrets Manager</b><br/>원본 값"]

  subgraph CF["CloudFront"]
    KV[("<b>KeyValueStore</b><br/>복사한 값")] -->|읽기| FN["<b>함수</b><br/>요청에 헤더 추가"]
  end

  subgraph EKS["EKS 클러스터"]
    ES["<b>External Secrets</b><br/>1시간마다 확인"] --> API["<b>백엔드 API</b><br/>두 값을 비교"]
  end

  SM -->|"스크립트로 복사"| KV
  SM -->|"자동 전달"| ES
  FN ==>|"/api/* + 비밀 헤더"| API

  class SM sec
  class KV,FN edge
  class ES,API ops
  classDef sec fill:#FBEAF0,stroke:#993556,color:#72243E,stroke-width:1.5px
  classDef edge fill:#E6F1FB,stroke:#185FA5,color:#0C447C,stroke-width:1.5px
  classDef ops fill:#E1F5EE,stroke:#0F6E56,color:#085041,stroke-width:1.5px
  style CF fill:#F7FAFE,stroke:#B5D0EC,color:#0C447C
  style EKS fill:#F5FBF9,stroke:#A9DCCB,color:#085041
```

**범례** 분홍 = 비밀값 원본 · 파랑 = CloudFront · 초록 = 클러스터 · 굵은 선: 사용자 요청 · 얇은 선: 값 전달

### 요청이 허용되거나 거부되는 경우

```mermaid
%%{init: {"flowchart": {"curve": "basis", "nodeSpacing": 50, "rankSpacing": 70, "padding": 20, "diagramPadding": 24, "htmlLabels": true}, "themeVariables": {"fontSize": "15px"}}}%%
flowchart LR
  U["<b>사용자</b><br/>사이트 접속"] --> C1["<b>우리 CloudFront</b><br/>비밀 헤더 추가"]
  O["<b>다른 CloudFront</b><br/>비밀 헤더 없음"]
  D["<b>직접 접속</b><br/>ALB 주소 호출"]

  C1 --> SG{"<b>ALB 보안 그룹</b><br/>CloudFront IP인가"}
  O --> SG
  D --> SG
  SG -->|아니요| X1["<b>연결 차단</b>"]
  SG -->|예| H{"<b>백엔드 API</b><br/>헤더 값이 맞는가"}
  H -->|아니요| X2["<b>403 거부</b>"]
  H -->|예| OK["<b>요청 처리</b><br/>HTTPS 접속으로 인정"]

  class U,C1 edge
  class O,D ext
  class SG,H net
  class OK ops
  class X1,X2 fail
  classDef edge fill:#E6F1FB,stroke:#185FA5,color:#0C447C,stroke-width:1.5px
  classDef ext fill:#EFEFEF,stroke:#5E5E5E,color:#2C2C2C,stroke-width:1.5px
  classDef net fill:#EEEDFE,stroke:#534AB7,color:#3C3489,stroke-width:1.5px
  classDef ops fill:#E1F5EE,stroke:#0F6E56,color:#085041,stroke-width:1.5px
  classDef fail fill:#FCEBEB,stroke:#A32D2D,color:#791F1F,stroke-width:1.5px
```

**범례** 파랑 = 정상 경로 · 회색 = 우회 시도 · 보라 = 확인 단계 · 초록 = 허용 · 빨강 = 거부

- GitHub에서 그림 위에 마우스를 올리면 나오는 버튼으로 확대, 축소, 이동, 전체 화면 보기 가능

## 4. 영향

- **인프라**
  - [x] `frontend/api_origin.tf`: KeyValueStore, 함수, ALB 조회
  - [x] `frontend/functions/api-origin.js`: 헤더 추가. 사용자가 보낸 같은 이름의 헤더는 덮어씀
  - [x] `frontend/sync-origin-secret.ps1`: Secrets Manager 값을 KeyValueStore로 복사
  - [x] 적용 후 값 저장, 허용·거부 동작 확인
- **백엔드**: 해당 없음
- **프론트**: 해당 없음

## 5. 전환 조건

- 도메인 구매로 CloudFront → ALB가 HTTPS가 되어도 비밀 헤더는 유지
- ALB를 비공개로 바꾸고 CloudFront VPC 오리진을 사용하면 비밀 헤더 필요 여부 재검토

## 6. 참고

### 6-1. 값 교체 순서

1. Secrets Manager `awsome-prod-origin-verify-key` 값 변경
2. External Secrets 동기화 후 API 파드 재시작
3. `sync-origin-secret.ps1` 실행

- 2번과 3번 사이에는 두 값이 달라 API 요청이 403으로 거부됨. 사용자가 적은 시간에 진행
