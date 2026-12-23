# AWSome 인프라 구조

## 요약

- 리전 서울(`ap-northeast-2`), 환경 `prod` 1개
- 클러스터 밖(AWS 리소스)은 Terraform, 클러스터 안(Kubernetes 리소스)은 Argo CD GitOps
- Terraform은 수명 기준 4개 레이어로 분리, 레이어마다 원격 상태 분리
- CI 인증은 GitHub OIDC 역할 사용. 장기 Access Key 미사용
- `develop` 병합 시 운영 반영

## 트래픽 경로

```mermaid
%%{init: {"flowchart": {"curve": "step", "nodeSpacing": 70, "rankSpacing": 90, "padding": 24, "diagramPadding": 24, "htmlLabels": true}, "themeVariables": {"fontSize": "14px"}}}%%
flowchart TB
  USER["사용자 브라우저<br/>학습자 · 강사 · 관리자"]

  subgraph EDGE["글로벌 엣지"]
    CF["CloudFront<br/>기본 인증서<br/>비밀 헤더 추가"]
  end

  subgraph SEOUL["서울 리전 ap-northeast-2"]
    direction TB
    S3F["S3 프론트 버킷<br/>비공개 · OAC"]
    SM["Secrets Manager<br/>DB · JWT · API 키"]
    S3C["S3 콘텐츠 버킷<br/>raw/ 업로드"]

    subgraph VPC["VPC 10.42.0.0/16"]
      direction TB
      subgraph PUB["퍼블릭 서브넷 · AZ-a / AZ-b"]
        ALB["ALB<br/>CloudFront IP만 허용"]
        NAT["NAT Gateway<br/>AZ-a · 두 AZ 공용"]
      end
      subgraph APP["프라이빗 앱 서브넷"]
        API["FastAPI 파드 ×2<br/>MCP · LiteLLM 내장<br/>헤더 검증"]
        REDIS["Redis 파드<br/>StatefulSet 1Gi"]
        MIG["마이그레이션 Job<br/>배포 시 1회"]
        LAM["RAG Lambda<br/>컨테이너 이미지<br/>ENI로 VPC 연결"]
      end
      subgraph DATA["프라이빗 데이터 서브넷"]
        RDS["RDS PostgreSQL<br/>pgvector · Single-AZ"]
      end
      VPCE["S3 게이트웨이 엔드포인트<br/>NAT 없이 S3 · 무료"]
    end
  end

  subgraph EXT["외부 · 관리형 AI"]
    BED["Amazon Bedrock"]
    OAI["OpenAI API"]
  end

  USER -->|HTTPS| CF
  CF -->|"/*"| S3F
  CF -->|"/api/*"| ALB
  ALB --> API
  API --> REDIS
  API --> RDS
  MIG --> RDS
  S3C -->|이벤트| LAM
  LAM --> RDS
  API -.->|업로드 raw/| VPCE
  LAM -.-> VPCE
  VPCE -.-> S3C
  API --> NAT
  LAM --> NAT
  NAT --> BED
  NAT --> OAI
  SM -.-> API

  class USER,CF edge
  class ALB,NAT,VPCE net
  class API,REDIS,MIG,LAM comp
  class S3F,S3C,RDS data
  class SM sec
  class BED,OAI ext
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

**범례** 파랑 = 사용자·엣지 · 초록 = 네트워크 · 보라 = 컴퓨팅 · 주황 = 데이터 · 분홍 = 보안·권한 · 회색 = 외부·관리형 AI  
실선: 요청·데이터 흐름 · 점선: S3 게이트웨이 엔드포인트 경유(업로드·Lambda 읽기), 비밀값 주입

| 구간 | 설계 |
| --- | --- |
| 브라우저 → CloudFront | HTTPS 443, CloudFront 기본 인증서(`*.cloudfront.net`). 도메인 미사용 |
| CloudFront → S3 | OAC로 비공개 버킷 접근 |
| CloudFront → ALB | `/api/*` 전달, 캐시 비활성화. HTTP + 보안 그룹 + 비밀 헤더 ([D-011](decisions/D-011-domain-and-origin-protection.md)) |
| ALB → FastAPI | HTTP 8000. ALB는 Ingress로 생성 |
| FastAPI → MCP·LiteLLM | 같은 파드 안 인프로세스 호출 ([D-010](decisions/D-010-llm-mcp-in-process.md)) |
| FastAPI → Redis | 클러스터 내부 Service ([D-009](decisions/D-009-redis.md)) |
| FastAPI → S3 콘텐츠 버킷 | 학습 자료 업로드(`raw/`). S3 게이트웨이 엔드포인트 경유, NAT 미사용 |
| S3 콘텐츠 버킷 → Lambda | `raw/` 업로드 이벤트로 호출 |
| Lambda → VPC | 프라이빗 앱 서브넷의 ENI로 연결. 네트워크 출입과 보안 그룹은 ENI 기준 ([D-012](decisions/D-012-rag-lambda-deploy.md)) |
| FastAPI·Lambda → RDS | TCP 5432, 프라이빗 데이터 서브넷 |
| EKS·Lambda → 외부 | NAT Gateway 1개 → IGW. Bedrock·OpenAI 호출 포함 (Bedrock용 VPC 엔드포인트 미사용) |
| EKS·Lambda → S3 | S3 게이트웨이 엔드포인트. 라우트 테이블에 S3 전용 경로 추가, NAT 데이터 처리 요금 없음 |

## 네트워크

VPC `10.42.0.0/16`, AZ 2개. CIDR은 할당 전 예시.

| 서브넷 | AZ-a | AZ-b | 기본 경로 |
| --- | --- | --- | --- |
| 퍼블릭 | `10.42.0.0/24` | `10.42.1.0/24` | Internet Gateway |
| 프라이빗 앱 | `10.42.16.0/20` | `10.42.32.0/20` | NAT Gateway (AZ-a, 두 AZ 공용) |
| 프라이빗 데이터 | `10.42.64.0/24` | `10.42.65.0/24` | 없음 |

- AZ(가용 영역)는 AWS의 물리 데이터센터 묶음. 서브넷은 AZ 하나에 속한 IP 범위
- RAG Lambda는 AWS 관리 영역에서 실행되고, 프라이빗 앱 서브넷에 만든 ENI로 VPC에 연결. 데이터 서브넷은 인터넷 경로가 없어 Bedrock 호출이 불가하므로 앱 서브넷 사용
- S3 게이트웨이 엔드포인트는 프라이빗 앱 서브넷 라우트 테이블에 연결
- ALB·EKS·RDS 서브넷 그룹은 생성 규칙상 AZ 2개 이상 서브넷 필요. 실제 개수는 1개(ALB, EKS) 또는 1대(RDS Single-AZ)
- 상세 근거 [D-006](decisions/D-006-network.md)

## 레이어별 책임

| 위치 | 관리 대상 |
| --- | --- |
| `terraform/bootstrap` | 원격 상태 S3 버킷 |
| `terraform/foundation` | VPC·서브넷·IGW·NAT, S3 게이트웨이 엔드포인트, ECR(api, rag-lambda), S3 콘텐츠·로그 버킷, Secrets Manager, GitHub OIDC 공급자와 CI 역할 |
| `terraform/runtime` | EKS·노드그룹·필수 애드온, RDS, RAG Lambda, 보안 그룹, Pod Identity 권한, CloudWatch, 종료 설정 |
| `terraform/frontend` | 프론트 S3, CloudFront·OAC·SPA 함수, 프론트 배포 역할 |
| `gitops/argocd` | Argo CD 설치값, 루트 앱, Application 정의 |
| `gitops/platform` | 네임스페이스, StorageClass, AWS Load Balancer Controller, External Secrets |
| `gitops/apps/api` | FastAPI Deployment·Service·Ingress·ServiceAccount·ExternalSecret·ConfigMap·마이그레이션 Job |
| `gitops/apps/redis` | Redis StatefulSet·Service |
| `gitops/monitoring` | OTel Collector, Prometheus, Grafana, n8n |
| 백엔드 저장소 | 테스트, API·Lambda 이미지 빌드, ECR 푸시, 인프라 저장소 이미지 태그 갱신, Lambda 코드 갱신 |
| 프론트 저장소 | 검증, Vite 빌드, S3 업로드, CloudFront 무효화 |

## 배포 흐름

| 대상 | 흐름 |
| --- | --- |
| 인프라 | `feature/*` PR → plan → `develop` 병합 → apply |
| 백엔드 API | `develop` 병합 → 테스트 → 이미지 빌드 → ECR 푸시 → 인프라 저장소 `image.tag` 갱신 → Argo CD → PreSync 마이그레이션 Job → 롤링 업데이트 |
| RAG Lambda | `develop` 병합 → Lambda 이미지 빌드 → ECR 푸시 → `aws lambda update-function-code` |
| 프론트 | `develop` 병합 → 빌드 → S3 sync → `/index.html` 무효화 |

```mermaid
%%{init: {"flowchart": {"curve": "step", "nodeSpacing": 70, "rankSpacing": 90, "padding": 24, "diagramPadding": 24, "htmlLabels": true}, "themeVariables": {"fontSize": "14px"}}}%%
flowchart LR
  subgraph INFRA["인프라 저장소"]
    direction LR
    I1["feature PR"] --> I2["plan"] --> I3["develop 병합"] --> I4["terraform apply"]
  end
  subgraph BE["백엔드 API"]
    direction LR
    B1["develop 병합"] --> B2["테스트 · 빌드"] --> B3["ECR 푸시"] --> B4["image.tag 갱신"] --> B5["Argo CD"] --> B6["마이그레이션 Job"] --> B7["롤링 업데이트"]
  end
  subgraph LM["RAG Lambda"]
    direction LR
    L1["develop 병합"] --> L2["이미지 빌드"] --> L3["ECR 푸시"] --> L4["update-function-code"]
  end
  subgraph FE["프론트"]
    direction LR
    F1["develop 병합"] --> F2["빌드"] --> F3["S3 sync"] --> F4["index.html 무효화"]
  end
  class I1,B1,L1,F1,B2,L2,F2,B3,L3,B4 ci
  class I2,I3,I4 tf
  class B5,B6,B7,L4,F3,F4 ops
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

## 구축 순서

1. `terraform/bootstrap`: 원격 상태 버킷
2. `terraform/foundation`: 네트워크, ECR, 콘텐츠 S3, Secrets Manager, OIDC
3. `terraform/runtime`: EKS, RDS, 보안 그룹, 파드 권한
4. Argo CD 설치(최초 1회 `helm install`) → `root-app.yaml` 적용
5. `gitops/platform`: ALB 컨트롤러, External Secrets
6. `gitops/apps`: redis → api (Ingress로 ALB 생성)
7. `terraform/frontend`: ALB 주소 입력 후 CloudFront 구성
8. `terraform/runtime`: RAG Lambda (백엔드 Lambda 이미지 준비 후)
9. `gitops/monitoring`

```mermaid
%%{init: {"flowchart": {"curve": "step", "nodeSpacing": 70, "rankSpacing": 90, "padding": 24, "diagramPadding": 24, "htmlLabels": true}, "themeVariables": {"fontSize": "14px"}}}%%
flowchart TB
  S1["1 · bootstrap<br/>원격 상태 버킷"]
  S2["2 · foundation<br/>네트워크 · ECR · S3 · Secrets · OIDC"]
  S3["3 · runtime<br/>EKS · RDS · 보안 그룹 · 파드 권한"]
  S4["4 · Argo CD 설치<br/>root-app 적용"]
  S5["5 · gitops/platform<br/>ALB 컨트롤러 · External Secrets"]
  S6["6 · gitops/apps<br/>redis → api · ALB 생성"]
  S7["7 · frontend<br/>CloudFront · ALB 오리진 연결"]
  S8["8 · runtime<br/>RAG Lambda"]
  S9["9 · gitops/monitoring"]
  S1 --> S2 --> S3 --> S4 --> S5 --> S6 --> S7 --> S8 --> S9
  class S1,S2,S3,S7,S8 tf
  class S4,S5,S6,S9 ops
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

**범례** 보라 = Terraform · 초록 = GitOps(Argo CD)

## 설계 원칙

| 원칙 | 내용 | 적용 |
| --- | --- | --- |
| YAGNI | 지금 필요한 것만 구현 | `modules/` 보류, 단일 환경, 모니터링은 후순위 |
| One-way / Two-way door | 되돌리기 어려운 결정만 신중히 | CIDR·상태 위치·이름 규칙은 사전 확정, 노드 크기·NAT 개수는 변수로 조정 |
| 책임 분리 | 인프라는 자리와 권한, 배포 행위는 앱 저장소 | ECR·버킷·역할은 인프라, 빌드·업로드는 앱 저장소 |
| 단일 소유 | 리소스 하나에 관리 도구 하나 | ALB는 Ingress, 함수 설정은 Terraform·코드는 CI |
| 데이터·컴퓨팅 수명 분리 | 데이터 리소스는 장수명 레이어 | S3 콘텐츠·Secrets Manager·ECR은 `foundation` |
| 확장은 문서로 | 미구현 확장은 기록하고 변수로 열어둠 | [expansion/](expansion/README.md) |

## 개념 풀이

| 개념 | 무엇 | 언제 | AWSome 적용 |
| --- | --- | --- | --- |
| IaC | 인프라를 코드로 선언하고 재현 | 두 번 이상 만들거나 리뷰가 필요한 인프라 | `terraform/` |
| Terraform state | Terraform이 만든 리소스 기록 장부 | 모든 Terraform 실행 | 레이어별 S3 원격 상태 |
| State 잠금 | 동시 실행 방지용 "사용 중" 표시 | 2명 이상 또는 CI 실행 | S3 네이티브 잠금(`.tflock` 파일) |
| Bootstrap | 상태 버킷 자체를 만드는 단계 | 최초 1회 | `terraform/bootstrap` |
| Blast Radius | 실수 한 번의 영향 범위 | 레이어 분리 판단 | `runtime` 삭제 시 `foundation` 보존 |
| GitOps | Git 상태를 클러스터에 지속 동기화 | Kubernetes 배포 | Argo CD, `develop` 기준 |
| App of Apps | 루트 앱 하나가 나머지 앱 생성 | 클러스터 재구축 | `gitops/argocd/root-app.yaml` |
| OIDC | CI가 장기 키 없이 임시 자격 증명 발급 | GitHub Actions의 AWS 접근 | 저장소·브랜치 조건부 역할 |
| Pod Identity | 파드별 AWS 권한 부여 | 파드의 AWS API 호출 | api, ALB 컨트롤러, External Secrets |
| Expand-Contract | 스키마 변경을 확장 → 전환 → 축소로 분리 | 롤링 배포 중 DB 변경 | Alembic 마이그레이션 규칙 |
| ENI | 서브넷에 붙는 가상 네트워크 카드 | 관리형 서비스를 VPC에 연결할 때 | RAG Lambda → 프라이빗 앱 서브넷 |
| VPC 게이트웨이 엔드포인트 | 라우트 테이블에 추가하는 AWS 서비스 전용 경로 (S3, DynamoDB) | 프라이빗 서브넷에서 NAT 없이 S3 접근 | 파드·Lambda → S3 콘텐츠 버킷, 무료 |
| 사이드카 | 한 파드 안의 보조 컨테이너 | 같은 수명, 별도 자원 한도가 필요할 때 | MCP 확장 방안 ④ |

### DNS · 로드 밸런서 · 리버스 프록시

| 구분 | Route 53 | ALB | nginx |
| --- | --- | --- | --- |
| 분류 | DNS | 관리형 로드 밸런서 | 직접 운영 리버스 프록시 |
| 역할 | 도메인 이름 → IP 주소 변환 | 요청을 여러 파드로 분배 | 요청 분배, 캐시, 정적 파일 제공 |
| 트래픽 경유 | 없음. 주소만 응답 | 모든 요청 경유 | 모든 요청 경유 |
| AWSome 사용 | 미사용 (도메인 없음) | 사용 | 미사용 (ALB가 대체) |
