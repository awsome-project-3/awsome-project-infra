# D-012 RAG Lambda 배포 방식

| 상태 | 결정일 | 분류 | 영향 저장소 | 관련 결정 |
| --- | --- | --- | --- | --- |
| 🟢 결정 | 2026-12-22 | 배포 | 인프라, 백엔드 | D-008 |

**한눈에 보기**

| 구분 | 내용 |
| --- | --- |
| **결정** | 컨테이너 이미지 방식. 함수 설정은 Terraform, 코드(이미지)는 백엔드 CI |
| **이유** | 의존성이 많아 zip 용량 제한 위험, 코드 변경마다 인프라 apply가 필요 없도록 소유권 분리 |

## 1. 배경

- 학습 자료 업로드 → S3 `raw/` → 이벤트 → Lambda → 추출·청킹 → Bedrock 임베딩 → RDS(pgvector)
- 업로드 방법: 서비스 API, S3 직접 업로드, 관리 명령 `ingest` ([6-3](#6-3-학습-자료-업로드-방법))
- 진입점: 백엔드 `app.domains.rag.lambda_handler.handler`
- VPC 연결 필요: RDS가 프라이빗 데이터 서브넷에 있음. 프라이빗 앱 서브넷에 ENI를 만들어 연결
- 권한: S3 읽기, Bedrock 호출, Secrets Manager 읽기
- 네트워크: S3는 게이트웨이 엔드포인트, Bedrock은 ENI → NAT 경유

```mermaid
%%{init: {"flowchart": {"curve": "step", "nodeSpacing": 70, "rankSpacing": 90, "padding": 24, "diagramPadding": 24, "htmlLabels": true}, "themeVariables": {"fontSize": "14px"}}}%%
flowchart TB
  subgraph S1["① 최초 1회 · 인프라 저장소"]
    direction LR
    T1["terraform apply"] --> T2["Lambda 함수 생성<br/>메모리 · VPC · IAM · 트리거"] --> T3["image_uri<br/>ignore_changes"]
  end
  subgraph S2["② 코드 변경 · 백엔드 저장소"]
    direction LR
    C1["develop 병합"] --> C2["테스트"] --> C3["Lambda 이미지 빌드"] --> C4["ECR 푸시"] --> C5["update-function-code"]
  end
  subgraph S3["③ 실행"]
    direction LR
    R1["학습 자료 업로드"] --> R2["S3 raw/"] --> R3["RAG Lambda"] --> R4["Bedrock 임베딩"] --> R5["RDS pgvector"]
  end
  S1 ~~~ S2 ~~~ S3
  class T1,T2,T3 tf
  class C1,C2,C3,C4,C5 ci
  class R1,R2,R3,R4,R5 ops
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

**범례** 보라 = Terraform(설정) · 파랑 = 백엔드 CI(코드) · 초록 = 실행 흐름

## 2. 선택지 비교

| 항목 | ✅ 컨테이너 이미지 | zip | Lambda 미사용 (inline) |
| --- | --- | --- | --- |
| 방식 | ECR에 Lambda 이미지 | S3에 zip | 업로드 직후 API 파드가 처리 |
| 용량 제한 | 10GB | 압축 해제 250MB | 없음 |
| 의존성 | API와 동일 구성 | 제한 위험 | API와 동일 |
| 추가 작업 | Lambda용 Dockerfile | 패키징 스크립트 | 없음 |
| 단점 | Dockerfile 1개 추가 | 의존성 증가 시 한계 | API 파드 부하 |

## 3. 결정 근거

1. 백엔드 의존성이 많아 zip 용량 제한 위험
2. API와 같은 코드·의존성을 같은 방식(이미지)으로 관리
3. Terraform은 그릇(설정), CI는 내용(코드) → GitOps의 Terraform·Argo CD 경계와 같은 원리

## 4. 영향

- **인프라**
  - [x] `foundation/ecr.tf`에 `rag-lambda` 저장소
  - [x] `foundation/vpc_endpoints.tf`에 S3 게이트웨이 엔드포인트
  - [x] `runtime/lambda_rag.tf` (`image_uri`는 `ignore_changes`, `vpc_config`는 프라이빗 앱 서브넷 2개 + Lambda 보안 그룹)
  - [x] `runtime/security_groups.tf`에 Lambda → RDS 허용
  - [x] `awsome-prod-backend-ci` 역할에 `lambda:UpdateFunctionCode` (RAG 함수 1개)
- **백엔드**
  - [x] Lambda용 Dockerfile, CI 이미지 빌드·푸시·`update-function-code` → [handoff/backend/rag-lambda-and-ci.md](../handoff/backend/rag-lambda-and-ci.md)
- **프론트**: 해당 없음

## 5. 전환 조건

- 처리 시간이 Lambda 최대 실행 시간(15분)을 넘는 문서가 생기면 비동기 작업 큐 또는 컨테이너 Job으로 전환 검토

## 6. 참고

### 6-1. 역할 분리 상세

| 담당 | 관리 대상 |
| --- | --- |
| Terraform | 함수, 메모리, 타임아웃, VPC, IAM, S3 트리거 |
| 백엔드 CI | 이미지 빌드, ECR 푸시, `update-function-code` |

### 6-2. VPC 연결 방식

| 항목 | VPC 연결 안 함 | 선택: VPC 연결 |
| --- | --- | --- |
| 실행 위치 | AWS 관리 영역 | AWS 관리 영역 (동일) |
| 네트워크 출입 | AWS 네트워크에서 바로 인터넷 | 프라이빗 앱 서브넷의 ENI |
| RDS 접근 | 불가 | 가능 |
| S3 접근 | 인터넷 경유 | S3 게이트웨이 엔드포인트 |
| Bedrock 접근 | 인터넷 경유 | ENI → NAT Gateway → IGW |
| 보안 그룹 | 없음 | Lambda 보안 그룹 (RDS 인바운드 허용 대상) |

- ENI(Elastic Network Interface): 서브넷에 붙는 가상 네트워크 카드. Lambda는 실행 위치와 무관하게 ENI를 통해 VPC 안 리소스처럼 통신
- 앱 서브넷 선택 이유: 데이터 서브넷은 인터넷 경로가 없어 Bedrock 호출 불가. 데이터 서브넷은 DB 전용으로 유지 (D-006)

### 6-3. 학습 자료 업로드 방법

Lambda는 DB(`document_versions`)에 등록된 경로의 파일만 처리. 등록되지 않은 파일은 `UNREGISTERED`로 종료

| 자료 | 방법 | 처리 |
| --- | --- | --- |
| DB에 등록된 자료 | DB의 `s3_key`와 같은 경로로 S3에 직접 업로드. 파일 내용(SHA-256)이 DB와 같아야 함 | Lambda 자동 처리 |
| 새 자료 | `python -m app.domains.rag.cli ingest` (DB 등록 후 S3 업로드) | Lambda 자동 처리 |
| 서비스 화면 업로드 | 백엔드 API가 DB 등록 후 S3 업로드 | Lambda 자동 처리 |

- 직접 업로드는 DB 복원과 Lambda 트리거 연결 후 진행. 먼저 올리면 이벤트가 발생하지 않음
- 같은 버전의 업로드 이벤트는 1회만 처리, 이후 `SKIPPED`

### 6-4. 이력

| 날짜 | 이전 | 변경 | 이유 |
| --- | --- | --- | --- |
| 2026-12-23 | 서비스 API 업로드만 기록 | S3 직접 업로드, `ingest` 명령 추가 | 운영자가 학습 자료를 직접 올리는 방식으로 결정 |
| 2026-12-24 | DB 비밀번호 전달 방식 미정 | 함수 시작 시 Secrets Manager에서 읽기 | 환경 변수에 넣으면 Terraform 상태에 평문 저장 |
| 2026-12-24 | 새 자료는 `ingest` 명령 | `scripts/rag/upload-material.ps1` 추가 | `ingest`는 목록 파일과 이미지 안의 원본이 필요해 파일 1개 추가에 불편 |
