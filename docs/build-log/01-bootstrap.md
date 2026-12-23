# 1단계. bootstrap: Terraform 상태 저장소

| 단계 | 브랜치 | 상태 | 작업일 | 관련 결정 |
| --- | --- | --- | --- | --- |
| 1 | `feature/bootstrap-state` | 🟢 완료 | 2026-12-23 | [D-002](../decisions/D-002-terraform-state-layers.md), [D-003](../decisions/D-003-terraform-change-flow.md) |

## 1. 목표

- 모든 레이어(foundation, runtime, frontend)의 Terraform state를 저장할 S3 버킷 생성
- 월 비용 예산 알림 설정

## 2. 설계

### bootstrap 레이어 특성

| 항목 | 내용 |
| --- | --- |
| 역할 | 상태 버킷 자체를 만드는 레이어 (닭과 달걀 문제 해결) |
| 자체 state | 로컬 `terraform.tfstate` (커밋 금지) |
| 실행 빈도 | 최초 1회, 이후 거의 변경 없음 |
| 실행 주체 | 인프라 담당 로컬 실행 |

### 상태 버킷

| 설정 | 값 | 이유 |
| --- | --- | --- |
| 이름 | `awsome-tfstate-<계정ID>` | S3 버킷 이름은 전역 유일. 계정 ID로 충돌 방지. 계정 ID는 코드에 쓰지 않고 조회 |
| 리전 | `ap-northeast-2` | 서비스 리전과 동일 |
| 버전 관리 | 사용 | state 손상·삭제 시 이전 버전 복구 |
| 암호화 | SSE-S3 (AES256) | 추가 비용 없음. KMS 키 관리 부담 없음 |
| 퍼블릭 차단 | 4개 항목 모두 사용 | 실수로 인한 공개 방지 |
| 소유권 | `BucketOwnerEnforced` | ACL 비활성화, 계정 단일 소유 |
| 이전 버전 보관 | 90일 | 복구 기간 확보와 저장 비용 균형 |
| 미완료 업로드 정리 | 7일 | 불필요 비용 방지 |
| 삭제 방지 | `prevent_destroy` | `terraform destroy` 실수 방지 |

### 예산 알림

| 설정 | 값 | 이유 |
| --- | --- | --- |
| 월 예산 | 75 USD | 2026년 12월 기준 운영 한도 |
| 알림 | 실제 50% · 80% · 100%, 예상 100% | 단계적 경고, 월말 초과 예상 시 사전 알림 |
| 알림 대상 | `terraform.tfvars`의 이메일 | 개인 정보 코드 미포함 |
| 집계 범위 | 계정 전체 (같은 계정의 타 프로젝트 비용 포함) | 예상 밖 비용까지 감지 |
| 동작 | 알림만 발송, 사용 차단 없음 | AWS Budgets 기본 동작 |

### 공통 태그

| 태그 | 값 |
| --- | --- |
| `Project` | `awsome` |
| `Environment` | `prod` |
| `ManagedBy` | `terraform` |
| `Layer` | `bootstrap` |

## 3. 구현

### 파일 구성

| 파일 | 역할 |
| --- | --- |
| `versions.tf` | Terraform 1.10 이상, AWS 공급자 `~> 6.0` 고정. 원격 backend 없음 |
| `providers.tf` | 서울 리전, 공통 태그 자동 부착, 현재 계정 정보 조회 |
| `variables.tf` | 프로젝트·환경·리전, 보관 기간, 예산 금액, 알림 이메일 (입력 검증 포함) |
| `main.tf` | 상태 버킷과 보호 설정 7종, 버킷 정책 |
| `budget.tf` | 월 비용 예산과 알림 4개 |
| `outputs.tf` | 버킷 이름·ARN, 리전, 예산 이름 |
| `terraform.example.tfvars` | 변수 입력 예시 (실제 값은 `terraform.tfvars`, 커밋 제외) |

### 핵심 코드

**계정 ID 조회로 버킷 이름 생성**

```hcl
data "aws_caller_identity" "current" {}

locals {
  account_id   = data.aws_caller_identity.current.account_id
  state_bucket = "${var.project}-tfstate-${local.account_id}"
}
```

- 로그인한 계정의 ID를 실행 시점에 조회. 계정 ID를 코드에 하드코딩하지 않음

**버킷 삭제 방지**

```hcl
resource "aws_s3_bucket" "tfstate" {
  bucket = local.state_bucket

  lifecycle {
    prevent_destroy = true
  }
}
```

- 이 리소스를 지우는 plan이 만들어지면 Terraform이 오류로 중단

**설정 리소스 분리**

- AWS 공급자 v4 이후 버전 관리·암호화·수명 주기 등은 버킷과 별도 리소스로 선언
- `aws_s3_bucket_versioning`, `aws_s3_bucket_server_side_encryption_configuration`, `aws_s3_bucket_public_access_block`, `aws_s3_bucket_ownership_controls`, `aws_s3_bucket_lifecycle_configuration`, `aws_s3_bucket_policy`

**공통 태그**

```hcl
provider "aws" {
  region = var.region
  default_tags {
    tags = { Project = var.project, Environment = var.env, ManagedBy = "terraform", Layer = "bootstrap" }
  }
}
```

- 리소스마다 태그를 쓰지 않아도 공급자가 자동 부착

## 4. 보안

### 적용

| 항목 | 방식 | 막는 위험 |
| --- | --- | --- |
| 퍼블릭 차단 | Public Access Block 4종 | 버킷·객체 공개 |
| HTTPS 강제 | 정책 `DenyInsecureTransport` (`aws:SecureTransport = false` 거부) | 평문 통신 중 state 노출 |
| 계정 외 접근 거부 | 정책 `DenyOtherAccounts` (`aws:PrincipalAccount` ≠ 이 계정 거부) | 다른 계정의 접근 (퍼블릭 차단과 이중 잠금) |
| 암호화 미지정 업로드 거부 | 정책 `DenyWeakEncryptionHeader` | 암호화 헤더가 없거나 허용 목록 밖인 업로드. backend에 `encrypt = true` 필수 |
| 이전 버전·버킷 삭제 거부 | 정책 `DenyStateVersionAndBucketDeletion` | state 영구 삭제 (수명 주기 자동 정리는 영향 없음) |
| 기본 암호화 | SSE-S3 | 저장 데이터 노출 |
| 삭제 방지 | `prevent_destroy` | 실수로 인한 destroy |
| 비밀 정보 코드 제외 | 계정 ID 조회, 이메일은 `terraform.tfvars` | 저장소에 개인 정보 노출 |
| 로컬 state 커밋 금지 | `.gitignore` | state의 리소스 정보 노출 |

### 적용하지 않음

| 항목 | 이유 |
| --- | --- |
| MFA Delete | 루트 계정으로만 설정 가능. 루트 미사용 원칙과 충돌 |
| 접근 로그 버킷 | 로그 버킷 추가 필요, 1인 운영 규모에서 효용 낮음. CloudTrail로 대체 가능 |
| KMS 고객 관리형 키 | 키 비용·관리 부담. SSE-S3로 충분 |

### 남은 위험과 대응

- 로컬 `terraform.tfstate` 분실: 버킷은 남아 있음. `terraform import`로 재연결 가능. 개인 백업 권장
- 이전 버전 삭제 거부 정책 해제 필요 시: 콘솔에서 버킷 정책 수정 후 작업, 작업 후 다시 `apply`
- 같은 계정에 타 프로젝트 존재: 예산 합산, 계정 단위 리소스 공유. 타 프로젝트 리소스는 이 저장소에서 수정·삭제 금지

## 5. 실행 절차

인프라 담당 로컬 실행. apply 후 결과 기록

```bash
# 0. 사전 확인
aws sts get-caller-identity          # 계정 ID 확인, 루트 계정 아님 확인
terraform -version                   # 1.10 이상

# 1. 변수 파일 준비
cd terraform/bootstrap
cp terraform.example.tfvars terraform.tfvars   # 이메일 입력

# 2. 초기화와 검증
terraform init
terraform fmt -check
terraform validate

# 3. 계획 확인 후 적용
terraform plan -out=tfplan
terraform apply tfplan

# 4. 출력값 확인
terraform output
```

- `terraform init` 후 생성되는 `.terraform.lock.hcl`은 커밋 대상 (공급자 버전 고정)
- 예산 알림은 이메일 직접 지정 방식으로 별도 구독 승인 불필요 (SNS 토픽 사용 시에만 승인 필요)

## 6. 결과

### 6-1. plan 검증 (2026-12-23)

| 항목 | 결과 |
| --- | --- |
| 실행 계정 | IAM 사용자 (루트 아님) |
| 버전 | Terraform 1.17.2, AWS 공급자 6.75.0 |
| `fmt -check`, `validate` | 통과 |
| plan | 생성 8, 변경 0, 삭제 0 |
| 생성 예정 | 버킷, 버전 관리, 암호화, 퍼블릭 차단, 소유권, 수명 주기, 버킷 정책, 월 예산 |

### 6-2. apply 결과

2026-12-23 실행. 생성 8, 변경 0, 삭제 0

| 생성 리소스 | 내용 |
| --- | --- |
| `aws_s3_bucket` | 상태 버킷 |
| `aws_s3_bucket_versioning` | 버전 관리 |
| `aws_s3_bucket_server_side_encryption_configuration` | SSE-S3 암호화 |
| `aws_s3_bucket_public_access_block` | 퍼블릭 차단 |
| `aws_s3_bucket_ownership_controls` | ACL 비활성화 |
| `aws_s3_bucket_lifecycle_configuration` | 이전 버전 90일 보관 |
| `aws_s3_bucket_policy` | 거부 정책 4개 |
| `aws_budgets_budget` | 월 75 USD 예산 |

| 출력값 | 값 |
| --- | --- |
| `state_bucket_name` | `awsome-tfstate-<계정ID>` |
| `state_bucket_arn` | `arn:aws:s3:::awsome-tfstate-<계정ID>` |
| `region` | `ap-northeast-2` |
| `monthly_budget_name` | `awsome-prod-monthly-cost` |

공개 저장소이므로 계정 ID는 기재하지 않음

### 6-3. 적용 확인

AWS CLI 조회와 `terraform plan` 재실행으로 확인 (2026-12-23)

| 항목 | 확인값 | 결과 |
| --- | --- | --- |
| 버전 관리 | `Enabled` | 정상 |
| 기본 암호화 | `AES256` | 정상 |
| 퍼블릭 차단 | 4개 항목 모두 `true` | 정상 |
| 버킷 공개 여부 | `IsPublic: false` | 정상 |
| `terraform plan` 재실행 | `No changes` | 코드와 실제 리소스 일치 |

## 7. 이슈와 해결

- `DenyWeakEncryptionHeader` 설명 오류: 헤더 미지정 시 기본 암호화로 통과한다고 기재했으나 실제로는 거부됨. 정책은 유지하고 주석·문서 수정

### 같은 계정의 타 프로젝트 영향 확인 (2026-12-23, 서울 리전)

| 항목 | 결과 | 영향 |
| --- | --- | --- |
| EKS, NAT Gateway, RDS | 실행 중인 리소스 없음 | 예산에 합산되는 주요 고정비 없음 |
| GitHub OIDC 공급자 | 이미 존재 | 계정당 1개만 생성 가능. 2단계에서 신규 생성 불가 |
| EKS용 OIDC 공급자 | 클러스터 없이 등록만 존재 | 비용·영향 없음. 타 프로젝트 관리 대상이므로 유지 |

## 8. 다음 단계

- GitHub OIDC 공급자는 신규 생성 없이 기존 것 조회 ([D-013](../decisions/D-013-shared-aws-account.md))

- 2단계(`feature/foundation-oidc`)의 `foundation/backend.tf`에 사용. 버킷 이름은 계정 ID를 포함하므로 코드에 쓰지 않고 `terraform init` 시 전달

```hcl
terraform {
  backend "s3" {
    key          = "prod/foundation/terraform.tfstate"
    region       = "ap-northeast-2"
    encrypt      = true
    use_lockfile = true
  }
}
```
