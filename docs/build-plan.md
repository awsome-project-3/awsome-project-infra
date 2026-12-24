# AWSome 인프라 구축 작업 목록

인프라 구축과 배포(CI/CD) 작업을 단계별로 정리한 목록. 배포 관련 작업은 인프라 담당이 진행하고, 팀원은 기능 구현만 담당.

## 진행 규칙

- 단계마다 `feature/*` 브랜치에서 작업하고 `develop`으로 PR
- 브랜치는 생성 전 담당자 확인
- 커밋·PR은 인프라 담당이 직접 진행
- 단계에서 수정된 문서는 같은 브랜치·PR에 포함
- 작업 위치 표기: **인프라** = 이 저장소, **프론트** = `awsome-project-frontend`, **백엔드** = `awsome-project-backend`

## 단계 요약

| 단계 | 브랜치 | 내용 | 비용 발생 |
| --- | --- | --- | --- |
| 1 | `feature/bootstrap-state` | Terraform 상태 저장소 | 거의 없음 |
| 2 | `feature/foundation-oidc` | GitHub OIDC, Terraform plan 역할 | 없음 |
| 3 | `feature/frontend-cloudfront` | 프론트 정적 배포, 프론트 CI/CD | 사용량만큼 (소액) |
| 4 | `feature/foundation-network` | 네트워크, ECR, 콘텐츠 S3, Secrets | NAT 고정비 시작 |
| 5 | `feature/runtime-eks-rds` | EKS, RDS, 보안 그룹, 파드 권한 | EKS·RDS 비용 시작 |
| 6 | `feature/gitops-bootstrap` | Argo CD, platform, redis, api, 백엔드 CI/CD | - |
| 7 | `feature/frontend-backend-connect` | 프론트와 백엔드 연결 (CloudFront `/api/*` → ALB) | - |
| 8 | `feature/runtime-rag-lambda` | RAG Lambda, Lambda CI/CD | 사용량만큼 |
| 9 | `feature/gitops-monitoring`, `feature/ci-terraform` | Prometheus·Grafana와 관리자 화면 연동, Terraform 자동 apply | 노드 자원 |

```mermaid
%%{init: {"flowchart": {"curve": "step", "nodeSpacing": 60, "rankSpacing": 70, "padding": 20}, "themeVariables": {"fontSize": "14px"}}}%%
flowchart LR
  S1["1 · bootstrap"] --> S2["2 · OIDC"] --> S3["3 · frontend<br/>+ 프론트 CI/CD"]
  S3 --> S4["4 · network"] --> S5["5 · EKS · RDS"] --> S6["6 · gitops<br/>+ 백엔드 CI/CD"]
  S6 --> S7["7 · 프론트·백엔드<br/>연결"] --> S8["8 · RAG Lambda"] --> S9["9 · 자동화 · 관측"]
  classDef low fill:#E1F5EE,stroke:#0F6E56,color:#085041
  classDef cost fill:#FAEEDA,stroke:#854F0B,color:#633806
  class S1,S2,S3 low
  class S4,S5,S6,S7,S8,S9 cost
```

**범례** 초록 = 비용 거의 없음 · 주황 = 고정비 발생 이후 단계

---

## 1단계. bootstrap: Terraform 상태 저장소

브랜치 `feature/bootstrap-state`

- **목적**: Terraform이 만든 리소스 기록을 안전하게 보관할 곳 준비
- **완료되면**: 이후 모든 단계에서 같은 기록을 사용

**인프라**
- [x] 로컬 준비: AWS CLI 로그인, Terraform 1.10 이상 설치
- [x] AWS Budgets 월 75 USD 예산 알림 코드 (실제 50% · 80% · 100%, 예상 100%)
- [ ] 루트 계정 MFA 확인, 일상 작업용 IAM 사용자·Identity Center 사용
- [x] `terraform/bootstrap`: state 전용 S3 버킷 (버전 관리, 암호화, 퍼블릭 차단, HTTPS 강제, 계정 외 접근 거부, 이전 버전 삭제 거부)
- [x] 로컬에서 `plan` · `apply`, 로컬 state 파일 커밋 금지
- [x] 진행 기록: [build-log/01-bootstrap.md](build-log/01-bootstrap.md)

**문서**
- [x] 구축 작업 목록(이 문서) 추가, `architecture.md` 구축 순서 연결

**완료 확인**
- [x] 버킷 버전 관리·암호화·퍼블릭 차단 확인 (AWS CLI)

## 2단계. foundation (1차): GitHub OIDC

브랜치 `feature/foundation-oidc`

- **목적**: GitHub Actions가 비밀 키 없이 AWS를 사용할 수 있게 함
- **완료되면**: 키를 저장하지 않는 CI 인증

**인프라**
- [x] `foundation/backend.tf`: state 위치 `prod/foundation`, S3 네이티브 잠금(`use_lockfile`)
- [x] `foundation/versions.tf`, `variables.tf`, `outputs.tf`: 공급자 버전, `env`, 공통 태그
- [x] `foundation/github_oidc.tf`: 기존 GitHub OIDC 공급자 조회, 신규 생성 없음 ([D-013](decisions/D-013-shared-aws-account.md))
- [x] `awsome-prod-tf-plan`(PR, 읽기) 역할. `awsome-prod-tf-apply`는 자동 apply를 도입하는 9단계에서 생성
- [x] 진행 기록: [build-log/02-foundation-oidc.md](build-log/02-foundation-oidc.md)

**완료 확인**
- [x] 역할 신뢰 조건(저장소·PR), 허용·거부 권한 확인 (AWS CLI)

## 3단계. frontend: 정적 배포와 프론트 CI/CD

브랜치 `feature/frontend-cloudfront`, `feature/frontend-deploy-docs`(배포 확인 기록)

- **목적**: 프론트 화면을 인터넷에 공개하고 자동 배포 구성
- **완료되면**: 사이트 주소로 화면 접속 가능. API 기능은 7단계 이후 동작

**인프라**
- [x] `frontend/s3.tf`: 비공개 프론트 버킷
- [x] `frontend/cloudfront.tf`: 배포, OAC, 기본 인증서, SPA 라우팅 함수 (`/api/*`는 ALB 생성 전까지 미생성)
- [x] `frontend/deploy_role.tf`: 프론트 저장소 `develop` 전용 배포 역할
- [x] `frontend/outputs.tf`: 버킷 이름, 배포 ID, 역할 ARN, CloudFront 주소
- [x] 진행 기록: [build-log/03-frontend.md](build-log/03-frontend.md)
- [ ] (선택) `.github/workflows/terraform-plan.yml`: PR마다 `fmt` · `validate` · `plan`

**프론트 (CI/CD)**
- [x] 전달 문서 작성: [handoff/frontend/ci-and-deploy.md](handoff/frontend/ci-and-deploy.md)
- [x] GitHub Secrets·Variables 등록 (Settings → Secrets and variables → Actions)
  - Secrets: `AWS_DEPLOY_ROLE_ARN`, `FRONTEND_BUCKET` (계정 ID 포함, 공개 로그 노출 방지)
  - Variables: `CLOUDFRONT_DISTRIBUTION_ID`
  - `terraform output` 값을 `gh secret set`, `gh variable set`의 `--body`로 바로 전달
- [x] `.github/workflows/ci.yml`: PR마다 `npm ci` → lint → 타입 체크 → `vite build` (AWS 권한 없음)
- [x] `.github/workflows/deploy.yml`: `develop` push 시
  - 빌드
  - OIDC로 배포 역할 사용 (`permissions: id-token: write`)
  - 해시 파일 업로드 `Cache-Control: public, max-age=31536000, immutable`
  - `index.html`과 해시 없는 파일(`models/` 등) 업로드 `Cache-Control: no-cache`
  - CloudFront `/index.html` 무효화
  - `concurrency`로 동시 배포 방지
- [x] `.github/dependabot.yml`: 외부 액션 월 1회 업데이트 확인
- [x] `develop`, `main` 룰셋에 `verify` 검사 통과 필수 추가
- [x] 빌드 설정: API는 코드의 상대 경로 `/api` 사용(별도 변수 불필요), `VITE_*`에 비밀값 금지
- [x] 룰셋: `develop` Squash, `main` Merge commit
- [ ] (선택) 룰셋: 조직 관리자 우회(PR 전용)

**완료 확인**
- [x] 테스트용 `index.html` 업로드 후 CloudFront 주소 접속, 하위 주소 새로고침, S3 직접 접근 차단
- [x] `develop` 머지 시 자동 배포, 하위 경로 새로고침 시 404 없음
- `/api/*`는 백엔드 미구축으로 미연결, 7단계에서 연결 예정

## 4단계. foundation (2차): 네트워크와 장수명 리소스

브랜치 `feature/foundation-network`

- **목적**: 서버와 DB를 놓을 네트워크와 이미지·자료·비밀값 보관 장소 준비
- **완료되면**: 클러스터를 종료해도 유지되는 기반 완성

**시작 전 확인**
- [x] 백엔드 이미지 준비 일정 확인 (NAT 고정비 시작, 6단계에서 API 이미지 필요)
- [x] 백엔드 전달 문서 공유: [handoff/backend/](handoff/README.md)

**인프라**
- [x] `network.tf`: VPC, 서브넷 3계층 × AZ 2, IGW, NAT 1개(변수로 끄기 가능), 라우트 테이블
- [x] `vpc_endpoints.tf`: S3 게이트웨이 엔드포인트 (프라이빗 앱 서브넷 라우트 테이블)
- [x] `ecr.tf`: `api`, `rag-lambda` 저장소
- [x] `s3_content.tf`: 콘텐츠 버킷 (`raw/` 이벤트 대상)
- [x] `secrets.tf`: DB, JWT, OpenAI 키, 오리진 헤더 비밀값 그릇
- [x] `github_oidc.tf`: `awsome-prod-backend-ci` 역할 추가 (ECR 푸시)
- [x] 비밀값 실제 값은 사용하는 단계(5~7단계)에서 콘솔·CLI로 입력 (Terraform 코드·state에 평문 저장 금지)
- [x] 코드 작성, `plan` 확인 (생성 39, 변경 0, 삭제 0)
- [x] `apply`, 재실행 `plan` 변경 없음
- [x] 진행 기록: [build-log/04-foundation-network.md](build-log/04-foundation-network.md)

**완료 확인**
- [x] 프라이빗 서브넷 라우트: 앱 → NAT, 데이터 → 인터넷 경로 없음

## 5단계. runtime: 컴퓨팅과 데이터

브랜치 `feature/runtime-eks-rds`

- **목적**: 백엔드를 실행할 서버와 운영 DB 준비
- **완료되면**: 로컬과 같은 데이터를 가진 운영 DB 사용 가능

**인프라**
- [x] `security_groups.tf`: ALB(CloudFront prefix list만), RDS(앱·Lambda만), Lambda
- [x] `eks.tf`: 클러스터, 노드그룹(Prometheus·Grafana 메모리 포함해 크기 결정), 필수 애드온 (vpc-cni, coredns, kube-proxy, pod-identity-agent, ebs-csi)
- [x] `rds.tf`: PostgreSQL + pgvector, Single-AZ, 서브넷 그룹 AZ 2개, 자동 백업
- [x] `pod_identity.tf`: api(Bedrock·S3·지표 조회), ALB 컨트롤러, External Secrets 권한
- [x] `rds.tf`의 종료 설정: 삭제 방지, 최종 스냅샷
- [x] 코드 작성, `plan` 확인 (생성 37, 변경 0, 삭제 0)
- [x] `apply`, 재실행 `plan` 변경 없음
- [x] 진행 기록: [build-log/05-runtime-eks-rds.md](build-log/05-runtime-eks-rds.md)

**완료 확인**
- [x] `kubectl get nodes` 정상, RDS 엔드포인트 확인
- [x] 로컬 기준 DB 덤프 복원, 테이블별 행 수와 내용 일치, 앱 전용 계정 생성

## 6단계. gitops: 클러스터 배포와 백엔드 CI/CD

브랜치 `feature/gitops-bootstrap`

- **목적**: 백엔드 API를 배포하고 이후 변경이 자동 반영되게 함
- **완료되면**: API가 클러스터에서 실행. 외부에서는 아직 접속 불가

**백엔드 (CI/CD)**: 백엔드 저장소에서 별도 진행, [작업 목록](handoff/backend/backend-tasks.md)
- [x] `Dockerfile`, Alembic 파일(`alembic.ini`, `migrations/` `0001`~`0007`) 커밋 확인
- [x] `.github/workflows/ci.yml`: PR마다 테스트, 마이그레이션, 이미지 빌드 확인
- [x] `.github/workflows/deploy.yml`: `develop` push 시 이미지 빌드 → ECR 푸시(커밋 해시 태그)
- [ ] `gitops/apps/api/values.yaml` 이미지 태그 자동 갱신. 그전까지 PR로 직접 변경
- [ ] 인프라 저장소 태그 갱신 권한: GitHub App ([D-016](decisions/D-016-image-tag-automation.md))
- [x] 비밀 헤더 검증과 HTTPS 인정 처리 ([전달 문서](handoff/backend/origin-verify-header.md))
- [x] 룰셋: `develop` Squash
- [ ] 룰셋: `develop` CI(`verify`, `image`) 통과 필수, `main` Merge commit만 허용

**인프라**
- [x] 코드 작성, 차트 렌더링과 모의 적용 확인
- [x] Secrets Manager 보관함 4개에 값 저장
- [x] Argo CD 설치와 루트 앱 등록 (최초 1회 `gitops/argocd/install/install.ps1`)
- [x] 진행 기록: [build-log/06-gitops-bootstrap.md](build-log/06-gitops-bootstrap.md)
- [x] `gitops/platform`: 네임스페이스, StorageClass, ALB 컨트롤러, External Secrets
- [x] `gitops/apps/redis`: StatefulSet 1Gi, 디스크 저장(AOF), 내부 Service
- [x] `gitops/apps/api`: Helm 차트 (Deployment, Service, Ingress, ServiceAccount, ExternalSecret, ConfigMap, 마이그레이션 Job)
  - Ingress 필수 설정: ALB 이름 `awsome-prod-alb`, Terraform이 만든 ALB 보안 그룹. 다른 이름은 권한 부족으로 생성 실패

**완료 확인**
- [x] Argo CD 동기화 정상, 마이그레이션 Job 성공, ALB 생성

## 7단계. 프론트와 백엔드 연결

브랜치 `feature/frontend-backend-connect`

- **목적**: 따로 배포된 프론트와 백엔드를 하나의 사이트 주소로 연결
- **완료되면**: 실제 사이트에서 로그인, 강의, 튜터, 모의시험 사용 가능
- 프론트와 백엔드 코드는 변경 없음. 프론트가 이미 `/api` 경로로 요청하므로 CloudFront 설정만 추가

| 요청 | 연결 전 | 연결 후 |
| --- | --- | --- |
| 사이트 화면 | CloudFront → S3 | 동일 |
| `/api/*` | CloudFront → S3 (API 기능 동작 안 함) | CloudFront → ALB → 백엔드 API |

**인프라**
- [x] 코드 작성, `plan` 확인 (생성 2, 변경 3, 삭제 0)
- [x] `frontend/cloudfront.tf`: `/api/*` 동작 추가 (HTTPS만 허용, 캐시 비활성화, SPA 라우팅 함수 미연결). ALB는 이름으로 조회
- [x] `frontend/api_origin.tf`: 비밀 헤더 함수와 KeyValueStore ([D-014](decisions/D-014-origin-secret-delivery.md))
- [ ] 발표 후 테스트 계정 정리 (비밀번호 변경 또는 비활성화)
- [x] `apply` 후 `sync-origin-secret.ps1`로 비밀 헤더 값 저장
- [x] 진행 기록: [build-log/07-frontend-backend-connect.md](build-log/07-frontend-backend-connect.md)

**완료 확인**
- [x] 브라우저 → CloudFront → ALB → FastAPI 호출 정상
- [x] ALB 주소로 직접 요청 시 차단
- [x] 운영 주소에서 로그인 성공

## 8단계. RAG Lambda

브랜치 `feature/runtime-rag-lambda`

- **목적**: 학습 자료를 S3에 올리면 자동으로 튜터가 검색할 수 있게 처리
- **완료되면**: API 서버와 분리된 자료 처리

**백엔드 (CI/CD)**
- [x] Lambda용 Dockerfile (AWS Lambda Python 베이스, 핸들러 `app.domains.rag.lambda_handler.handler`)
- [x] `deploy.yml`에 Lambda 이미지 빌드 → ECR `rag-lambda` 푸시 추가
- [x] `deploy.yml`에 `aws lambda update-function-code` 추가 (함수 생성 후)

**인프라**
- [x] 코드 작성, `plan` 확인
- [x] `runtime/lambda_rag.tf`: 함수, 프라이빗 앱 서브넷 ENI, S3 `raw/` 트리거, `image_uri` `ignore_changes`
- [x] `awsome-prod-backend-ci` 역할에 `lambda:UpdateFunctionCode` (RAG 함수 1개)
- [x] 새 자료 등록 스크립트: `scripts/rag/upload-material.ps1`
- [x] 진행 기록: [build-log/08-runtime-rag-lambda.md](build-log/08-runtime-rag-lambda.md)

**완료 확인**
- [x] 기존 학습 자료 30개를 S3에 직접 업로드 → Lambda 실행 → RDS 벡터 저장

## 9단계. 자동화와 관측

브랜치 `feature/gitops-monitoring`, `feature/ci-terraform`

- **목적**: 서비스 상태를 실제 값으로 확인하고 인프라 변경 자동화
- **완료되면**: 관리자 시스템 상태 화면에 실제 값 표시

**필수: 모니터링과 관리자 화면 연동**
- [x] `gitops/monitoring`: Prometheus, Grafana
- [x] `runtime/observability.tf`: CloudWatch 알람 6개
- [x] API 파드에 CloudWatch 읽기 전용 권한 (`pod_identity.tf`)
- [x] Grafana 접속 방식 결정: 관리자 로그인 확인 후 백엔드가 읽기 전용으로 중계 ([D-015](decisions/D-015-grafana-access.md))
- [x] Grafana·CloudWatch 그래프를 운영 사이트에서 확인
- [x] 장애 테스트: API 1대 종료, Redis 종료, API 2대 동시 종료
- [ ] 장애 테스트에서 찾은 알람 보완: ALB가 직접 응답한 5xx 포함, 1분보다 짧은 알람 이력 표시
- [x] 백엔드·프론트 연동: [전달 문서](handoff/backend/admin-monitoring.md)
- 시간이 부족하면 8단계보다 먼저 진행. AI 튜터는 Lambda 없이 동작

**자동화**
- [ ] `awsome-prod-tf-apply` 역할: 인프라 저장소 `develop` 전용, AWSome 리소스 범위
- [ ] `.github/workflows/terraform-apply.yml`: `develop` push 시 변경 레이어 apply
- [ ] 룰셋에 "plan 통과 필수" 추가
- [ ] PR 검사에 Terraform 보안 정적 분석 추가 (Checkov 또는 tfsec)

**확장**
- n8n 알림, OTel 추적, `vision_alerts`: [확장 계획](expansion/README.md#알림과-추적)

**완료 확인**
- [x] Grafana 대시보드 표시, 관리자 시스템 상태 화면에 실제 값 표시
- [ ] PR plan 코멘트, develop 병합 시 자동 apply
