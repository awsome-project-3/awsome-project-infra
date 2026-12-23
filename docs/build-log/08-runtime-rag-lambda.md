# 8단계. RAG Lambda

| 단계 | 브랜치 | 상태 | 작업일 | 관련 결정 |
| --- | --- | --- | --- | --- |
| 8 | `feature/runtime-rag-lambda` | 🟢 완료 | 2026-12-24 | [D-012](../decisions/D-012-rag-lambda-deploy.md) |

## 1. 목표

- 학습 자료를 S3에 올리면 청크·임베딩·저장까지 자동 처리
- 저장된 벡터를 튜터가 바로 검색

## 2. 설계

```mermaid
%%{init: {"flowchart": {"curve": "basis", "nodeSpacing": 55, "rankSpacing": 70, "padding": 20, "diagramPadding": 24, "htmlLabels": true}, "themeVariables": {"fontSize": "15px"}}}%%
flowchart LR
  subgraph UP["자료 올리기"]
    N["<b>새 자료</b><br/>upload-material.ps1"] --> REG["<b>DB 등록</b><br/>경로 · 체크섬"]
    O["<b>기존 자료 30개</b><br/>DB에 이미 등록"]
  end

  S3[("<b>S3 콘텐츠 버킷</b><br/>raw/")]

  subgraph LM["RAG Lambda"]
    E["<b>추출 · 청크</b><br/>HTML · PDF"] --> T["<b>Titan 임베딩</b><br/>1024차원"]
  end

  R[("<b>RDS pgvector</b><br/>청크 · 벡터 · 처리 기록")]
  Q["<b>AI 튜터</b><br/>자료 검색"]
  SM["<b>Secrets Manager</b><br/>DB 접속 주소"]

  REG --> S3
  O --> S3
  S3 ==>|"업로드 이벤트"| E
  T ==>|"저장 후 검색 대상 전환"| R
  R --> Q
  SM -.->|"시작할 때 1회 읽기"| LM

  class N,O,REG edge
  class S3,R data
  class E,T comp
  class Q ops
  class SM sec
  classDef edge fill:#E6F1FB,stroke:#185FA5,color:#0C447C,stroke-width:1.5px
  classDef data fill:#FAEEDA,stroke:#854F0B,color:#633806,stroke-width:1.5px
  classDef comp fill:#EEEDFE,stroke:#534AB7,color:#3C3489,stroke-width:1.5px
  classDef ops fill:#E1F5EE,stroke:#0F6E56,color:#085041,stroke-width:1.5px
  classDef sec fill:#FBEAF0,stroke:#993556,color:#72243E,stroke-width:1.5px
  style UP fill:#F7FAFE,stroke:#B5D0EC,color:#0C447C
  style LM fill:#F9F8FF,stroke:#CECBF6,color:#3C3489
```

**범례** 파랑 = 자료 올리기 · 주황 = 저장소 · 보라 = Lambda 처리 · 초록 = 사용 · 분홍 = 비밀값 · 굵은 선: 자동 실행 구간

### 결정과 이유

| 항목 | 결정 | 이유 |
| --- | --- | --- |
| 버킷 | 4단계 콘텐츠 버킷 사용 | 학습 자료용으로 이미 생성, 공개 차단·버전 관리 적용 |
| DB 접속 주소 | 함수가 시작할 때 Secrets Manager에서 읽기 | 환경 변수에 넣으면 Terraform 상태와 Lambda 콘솔에 비밀번호가 평문으로 남음 |
| 함수 코드 | 백엔드 CI가 갱신, Terraform은 `image_uri` 변경 무시 | 코드 배포와 인프라 변경 분리 (D-012) |
| 메모리, 제한 시간 | 1GB, 900초 | PDF 처리 여유, Lambda 최대 시간 |
| 재시도 | 2회 | 자료 오류는 DB에 기록하고 종료, DB 연결 실패 같은 예외만 재시도 |
| 로그 보관 | 14일 | 처리 과정 확인, 비용 제한 |
| 새 자료 업로드 | 등록 스크립트 사용 | S3에만 올리면 DB에 없는 자료라 처리하지 않음 |

### 기존 자료를 다시 처리해도 안전한 이유

- 검색 중인 자료는 처리하는 동안에도 검색 대상 유지
- 처리에 실패하면 기존 청크와 벡터 유지, 처리 기록에만 실패 표시
- 같은 파일의 이벤트가 다시 와도 1회만 처리

### 비용

- 고정비 없음. 실행 시간과 Titan 호출만큼 소액

### 설계와 달라진 점

| 항목 | 설계 | 변경 | 이유 |
| --- | --- | --- | --- |
| 생성 개수 | 8 | 9 | `rag-lambda` 이미지를 이 함수만 내려받도록 하는 저장소 정책 추가 |
| 변경 개수 | 1 | 2 | 작업 장소가 바뀌어 EKS 관리 접속 허용 IP 1개 추가 |

## 3. 구현

| 파일 | 내용 |
| --- | --- |
| `runtime/lambda_rag.tf` | 함수, 역할, 로그, S3 업로드 연결 |
| `foundation/github_oidc.tf` | 백엔드 CI에 이 함수의 코드 갱신 권한 추가 |
| `foundation/ecr.tf` | 이미지 저장소 정책 |
| `scripts/rag/upload-material.ps1` | 새 자료 등록과 업로드 |
| `gitops/apps/api/values.yaml` | `RAG_PROCESSING_MODE`를 `event`로 변경. API와 Lambda의 중복 처리 방지 |
| 백엔드 `lambda_handler.py`, `deploy.yml` | 비밀값 읽기, 이미지 업로드 후 함수 갱신 |

## 4. 보안

- Lambda 권한: `raw/` 읽기, Titan 호출, DB 접속 주소 1개 읽기만 허용
- 네트워크: RDS와 HTTPS로만 나감. 외부에서 들어오는 통신 없음
- 백엔드 CI: 코드 갱신과 상태 조회만 가능. 설정 변경, 실행, 삭제 불가

## 5. 실행 절차

1. `terraform/foundation`, `terraform/runtime` 순서로 apply
2. 백엔드 PR 병합 → CI가 새 이미지로 Lambda 갱신
3. 원본 폴더를 DB에 등록된 경로 그대로 업로드

```powershell
$bucket = terraform "-chdir=terraform/foundation" output -raw content_bucket_name
aws s3 cp <원본 폴더> "s3://$bucket/raw/" --recursive
```

4. 처리 과정 확인

```powershell
aws logs tail /aws/lambda/awsome-prod-rag-ingest --since 10m
```

## 6. 결과

| 확인 | 결과 |
| --- | --- |
| `fmt`, `validate` | 통과 |
| `plan` (foundation) | 생성 1, 변경 1, 삭제 0 |
| `plan` (runtime) | 생성 8, 변경 1, 삭제 0 |
| 백엔드 테스트 | RAG 테스트와 비밀값 읽기 테스트 41개 통과 |
| `apply` | 생성 9, 변경 2, 삭제 0 |
| 재실행 `plan` | 두 레이어 모두 변경 없음 |
| 백엔드 병합 후 함수 갱신 | 새 이미지로 자동 교체 확인 |

### 자료 처리 테스트 (2026-12-24)

| 확인 | 결과 |
| --- | --- |
| 자료 1개 업로드 | 추출, 청크, 임베딩, 저장까지 성공 |
| 나머지 29개 업로드 | 21초 안에 모두 성공, 오류 0건 |
| 처리 기록 | 30건 모두 `SUCCEEDED` |
| 처리 중 검색 | 자료 30개 모두 검색 대상 유지 |

### 청크와 벡터 검증

운영 DB에 저장된 결과를 원본 파일, 로컬 기준 DB와 대조

| 확인 | 결과 |
| --- | --- |
| 원본을 다시 나눈 결과와 비교 | 30개 자료, 청크 243개의 순서·제목·본문·토큰 수 모두 일치 |
| 빈 청크, 중복 벡터 | 0개 |
| 학습 자료 청크 크기 | 51~478토큰, 평균 182. 상한 500 초과 없음 |
| 벡터 | 모두 Titan 1024차원, 정규화됨 |
| 로컬에서 만든 벡터와 유사도 | 전부 1.0 |
| 질문 5개의 검색 1위 자료 | 모두 질문 주제와 일치. 유사도 0.40~0.83 |

- 새 자료 추가는 RAG 담당의 문서 설계에 맞춰 진행. 등록 스크립트는 준비 완료, 운영에서는 미실행

## 7. 이슈와 해결

| 이슈 | 원인 | 해결 |
| --- | --- | --- |
| `kubectl` 접속 시간 초과 | 인터넷이 바뀌어 관리자 공인 IP 변경 | `terraform.tfvars`에 현재 IP를 추가 후 apply. 기존 작업 장소의 IP는 유지 |
| 첫 실행이 20초가량 지연 | 이미지를 처음 불러오며 시작 준비 시간 10초 초과. Lambda가 준비를 다시 하고 정상 처리 | 조치 불필요. 시연 전 1회 실행 권장 |

## 8. 다음 단계

- 9단계: Prometheus·Grafana, 관리자 화면 연동
