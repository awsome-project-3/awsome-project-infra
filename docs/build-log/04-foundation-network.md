# 4단계. foundation (2차): 네트워크와 장수명 리소스

| 단계 | 브랜치 | 상태 | 작업일 | 관련 결정 |
| --- | --- | --- | --- | --- |
| 4 | `feature/foundation-network` | 🟢 완료 | 2026-12-23 | [D-006](../decisions/D-006-network.md), [D-012](../decisions/D-012-rag-lambda-deploy.md), [D-013](../decisions/D-013-shared-aws-account.md) |

## 1. 목표

- EKS, RDS, RAG Lambda를 배치할 네트워크 구성
- 클러스터를 종료해도 유지할 이미지 저장소, 콘텐츠 버킷, 비밀값 보관함 생성
- 백엔드 저장소 `develop`에서만 이미지를 올릴 수 있는 역할 생성

## 2. 설계

| 항목 | 설정 | 이유 | 리소스 수 |
| --- | --- | --- | --- |
| 네트워크 | VPC `10.42.0.0/16`, 서브넷 6개, IGW, NAT 1개(변수로 끄기 가능), 기본 보안 그룹 잠금 | D-006 | 22 |
| S3 엔드포인트 | 게이트웨이 방식, 앱 서브넷 연결 | S3 통신의 NAT 비용 제외 | 1 |
| ECR | `api`, `rag-lambda`, 오래된 이미지 자동 정리 | 이미지 누적 비용 제한 | 4 |
| 콘텐츠 버킷 | 비공개, 암호화, 버전 관리, HTTPS 강제 | RAG 원본 보존 | 6 |
| Secrets Manager | DB 접속, JWT 서명 키, OpenAI 키, 오리진 헤더 보관함 | 값은 Terraform 밖에서 입력 | 4 |
| 백엔드 CI 역할 | `develop`에서 ECR 2개에 업로드만 허용 | 최소 권한 | 2 |
| **합계** | | | **39** |

- NAT 생성 시점: 5~8단계를 이어서 진행하므로 4단계에 포함
- 로그 버킷: 사용하는 리소스가 없어 제외, [확장 계획](../expansion/README.md#로그-버킷)으로 이동

### 비용 (서울 리전, 월 730시간 기준)

| 항목 | 월 비용 |
| --- | --- |
| NAT Gateway | 약 43달러 (시간당 0.059달러, 요금표 확인). 데이터 처리 GB당 0.059달러 별도 |
| NAT용 공인 IP | 약 3.7달러 |
| Secrets Manager 보관함 4개 | 약 1.6달러 |
| ECR, S3 | 사용량만큼 소액 |

### 사전 확인 (2026-12-23)

| 항목 | 결과 |
| --- | --- |
| VPC 대역 중복 | 없음 |
| VPC 개수 | 리전 한도 5개 중 4개 사용, 생성 후 한도 도달 |
| 같은 이름의 ECR, 버킷, 보관함, 역할 | 없음 |
| Titan 임베딩 호출 | 서울 리전에서 1024차원 응답 확인 |
| RDS PostgreSQL 17.12 | 서울 리전 제공 확인 |

## 3. 구현

| 파일 | 내용 |
| --- | --- |
| `network.tf` | VPC, 서브넷 6개, IGW, NAT, 라우트 테이블 3개, 기본 보안 그룹 규칙 제거 |
| `vpc_endpoints.tf` | 앱 서브넷 라우트 테이블에 S3 게이트웨이 엔드포인트 연결 |
| `ecr.tf` | 저장소 2개, 태그 덮어쓰기 금지, 업로드 시 취약점 검사, 최근 20개 유지 |
| `s3_content.tf` | 콘텐츠 버킷과 보안 설정 |
| `secrets.tf` | 보관함 4개. 값 없이 생성, 삭제 후 7일 복구 가능 |
| `github_oidc.tf` | 백엔드 CI 역할과 권한 추가 |
| `variables.tf`, `outputs.tf` | 대역·NAT 변수, `runtime`에서 참조할 출력값 추가 |

### 비밀값 보관함

| 이름 | 용도 | 입력 시점 |
| --- | --- | --- |
| `awsome-prod-db-url` | API·Lambda의 DB 접속 주소 | 5단계 RDS 생성 후 |
| `awsome-prod-jwt-key` | 로그인 토큰 서명 | 6단계 API 배포 전 |
| `awsome-prod-openai-key` | AI 튜터 답변 | 6단계 API 배포 전 |
| `awsome-prod-origin-verify-key` | CloudFront 비밀 헤더 | 7단계 API 연결 시 |

## 4. 보안

| 항목 | 적용 내용 |
| --- | --- |
| DB용 서브넷 | 인터넷 경로 없음 |
| 기본 보안 그룹 | 규칙 전체 제거, 실수로 사용해도 통신 불가 |
| 콘텐츠 버킷 | 퍼블릭 차단, ACL 비활성화, 암호화, HTTPS 강제, 버전 관리 |
| 비밀값 | Terraform 코드·state에 저장하지 않음 |
| 백엔드 CI 역할 | 백엔드 저장소 `develop`에서만 사용, 저장소 2개 업로드만 허용, 삭제 권한 없음 |

## 5. 실행 절차

```powershell
# terraform/foundation 폴더에서 실행
$bucket = terraform "-chdir=../bootstrap" output -raw state_bucket_name
terraform init "-backend-config=bucket=$bucket"
terraform validate
terraform plan "-out=tfplan"
terraform apply tfplan
terraform plan
```

NAT만 끌 때 (`runtime` 종료 후): `variables.tf`의 `enable_nat_gateway`를 `false`로 변경 후 plan, apply. 실제 전환은 미실행

## 6. 결과

| 확인 | 결과 |
| --- | --- |
| `fmt`, `validate` | 통과 |
| `plan` | 생성 39, 변경 0, 삭제 0. 설계와 일치 |
| `plan` (`enable_nat_gateway = false`) | 생성 36. NAT, 공인 IP, 앱 서브넷 기본 경로 제외 |
| `plan` (`single_nat_gateway = false`) | 생성 43. AZ마다 NAT와 라우트 테이블 |
| `apply` | 생성 39, 변경 0, 삭제 0. NAT 생성에 1분 44초 |
| 재실행 `plan` | 변경 없음 |

### 동작·권한 테스트

| 구분 | 확인 | 기대 | 결과 |
| --- | --- | --- | --- |
| 퍼블릭 서브넷 | 기본 경로 | 인터넷 게이트웨이 | 일치 |
| 앱 서브넷 | 기본 경로, S3 경로 | NAT, S3 엔드포인트 | 일치 |
| 데이터 서브넷 | 기본 경로 | 없음 | 없음 |
| NAT Gateway | 상태 | 사용 가능 | `available` |
| 기본 보안 그룹 | 규칙 수 | 0 | 0 |
| 콘텐츠 버킷 | 로그인 없이 접근 | 거부 | 403 |
| 콘텐츠 버킷 | 관리자 권한으로 HTTP 접근 | 거부 | `AccessDenied` |
| 콘텐츠 버킷 | 관리자 권한으로 HTTPS 접근 | 허용 | 성공 |
| 비밀값 보관함 | 저장된 값 | 없음 | 4개 모두 없음 |
| 백엔드 CI 역할 | ECR 2개 업로드 | 허용 | `allowed` |
| 백엔드 CI 역할 | 이미지 삭제, 다른 저장소 업로드, 비밀값 읽기 | 거부 | `implicitDeny` |

- 역할 권한은 IAM 정책 시뮬레이터로 확인. 실제 이미지 업로드는 6단계에서 확인
- 앱 서브넷에서 외부로 나가는 실제 통신은 5단계 노드 생성 후 확인

## 7. 이슈와 해결

| 이슈 | 원인 | 해결 |
| --- | --- | --- |
| 상태 버킷 이름 조회 실패 | PowerShell이 `-chdir=../bootstrap`을 둘로 나눔 | `"-chdir=../bootstrap"`처럼 따옴표로 감쌈 |

### 설계 문서 변경

| 문서 | 변경 |
| --- | --- |
| D-004 | 첫 DB는 덤프 복원, 이후 변경은 Alembic |
| D-006 | NAT 사용 여부 변수 추가 |
| D-008 | 로그 버킷 제외 |
| D-009 | 모의시험 답안 저장 반영, 디스크 저장(AOF) |
| D-011 | 비밀 헤더 일치 시 HTTPS로 인정 |
| D-012 | S3 직접 업로드와 `ingest` 명령 추가 |
| build-plan 9단계 | Prometheus·Grafana와 관리자 화면 연동 필수, n8n·OTel 확장 |

## 8. 다음 단계

- 5단계: EKS, RDS, 보안 그룹, 파드 권한
- 백엔드 배포 준비: [전달 문서](../handoff/backend/deploy-readiness.md)
