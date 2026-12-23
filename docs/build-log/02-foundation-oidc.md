# 2단계. foundation (1차): GitHub OIDC와 plan 역할

| 단계 | 브랜치 | 상태 | 작업일 | 관련 결정 |
| --- | --- | --- | --- | --- |
| 2 | `feature/foundation-oidc` | 🟢 완료 | 2026-12-23 | [D-003](../decisions/D-003-terraform-change-flow.md), [D-013](../decisions/D-013-shared-aws-account.md) |

## 1. 목표

- GitHub Actions가 Access Key 없이 AWS에 접근하는 기반 구성
- 인프라 저장소 PR에서 `terraform plan`만 실행하는 읽기 전용 역할 생성
- 원격 상태 버킷을 사용하는 첫 레이어 구성

## 2. 설계

| 항목 | 설정 | 이유 |
| --- | --- | --- |
| 상태 위치 | `prod/foundation/terraform.tfstate` | 레이어별 상태 분리 |
| 잠금 | `use_lockfile = true` | S3 네이티브 잠금, DynamoDB 불필요 |
| 버킷 이름 | `terraform init` 시 전달 | 계정 ID 비공개 |
| OIDC 공급자 | 기존 것 조회 | 계정당 1개 제한, 타 프로젝트와 공유 |
| 역할 이름 | `awsome-prod-tf-plan` | 이름 규칙 `awsome-<환경>-<리소스>` |
| 신뢰 조건 | 인프라 저장소의 PR, 이름과 고유 ID 모두 일치 | 다른 저장소·브랜치 사용 차단 |
| 세션 시간 | 1시간 | 임시 자격 증명 유출 시 피해 시간 제한 |
| apply 역할 | 생성 안 함 (9단계) | 사용하지 않는 큰 권한을 미리 두지 않음 |

### 인증 흐름

1. PR 생성 시 GitHub Actions가 GitHub에서 토큰 발급
2. AWS가 토큰의 `aud`와 `sub`를 신뢰 조건과 비교
3. 일치하면 1시간짜리 임시 자격 증명 발급
4. 임시 자격 증명으로 `terraform plan` 실행

## 3. 구현

| 파일 | 역할 |
| --- | --- |
| `backend.tf` | S3 원격 상태, 잠금, 암호화 |
| `versions.tf` | Terraform 1.10 이상, AWS 공급자 `~> 6.0` |
| `providers.tf` | 서울 리전, 공통 태그(`Layer = foundation`), 계정 정보 조회 |
| `variables.tf` | 프로젝트·환경·리전, GitHub 조직·저장소 이름과 ID |
| `github_oidc.tf` | 공급자 조회, 신뢰 조건, plan 역할, 읽기 권한과 차단 정책 |
| `outputs.tf` | plan 역할 ARN |

| 리소스 | 내용 |
| --- | --- |
| `data.aws_iam_openid_connect_provider` | 기존 공급자 조회, 대상에 `sts.amazonaws.com` 포함 여부 검증 |
| `aws_iam_role` | plan 역할 |
| `aws_iam_role_policy_attachment` | AWS 관리형 `ReadOnlyAccess` 연결 |
| `aws_iam_role_policy` | 비밀값·데이터 내용 읽기 거부 |

## 4. 보안

### 적용

| 항목 | 방식 | 막는 위험 |
| --- | --- | --- |
| 저장된 키 없음 | OIDC 임시 자격 증명 | 장기 키 유출 |
| 사용처 제한 | `sub`를 `StringEquals`로 정확히 비교 | 다른 저장소·브랜치의 역할 사용 |
| 고유 ID 확인 | `sub`에 조직·저장소 ID 포함 | 같은 이름으로 만든 저장소의 도용 |
| S3 파일 읽기 제한 | AWSome 상태 파일만 허용 | 타 프로젝트·콘텐츠 파일 노출 |
| 비밀값 읽기 거부 | Secrets Manager, SSM 파라미터 거부 | 비밀번호·API 키 노출 |
| 데이터 읽기 거부 | 로그, DynamoDB, SQS 거부 | 운영 데이터 노출 |

### 남은 위험과 대응

- 저장소 쓰기 권한이 있는 사용자는 PR에서 워크플로를 수정해 읽기 권한 사용 가능: 변경 권한과 비밀값 읽기는 차단
- 상태 파일은 plan에 필요해 읽기 허용: 비밀값을 Terraform으로 관리하지 않아 상태에 저장되지 않도록 유지
- Secrets Manager는 보관함만 Terraform으로 생성하고 값은 별도 입력. 값을 Terraform으로 관리하면 plan 역할에서 조회 거부로 실패
- 공개 저장소이므로 plan 출력에 계정 ID가 노출될 수 있음: 3단계 plan 워크플로에서 출력 범위 제한

## 5. 실행 절차

```powershell
# 1. 상태 버킷 이름을 조회해 초기화
cd terraform/bootstrap
$bucket = terraform output -raw state_bucket_name
cd ../foundation
terraform init "-backend-config=bucket=$bucket"

# 2. 검증
terraform fmt -check
terraform validate

# 3. 계획 확인 후 적용
terraform plan "-out=tfplan"
terraform apply tfplan
```

## 6. 결과

### 6-1. plan · apply (2026-12-23)

| 항목 | 결과 |
| --- | --- |
| 버전 | AWS 공급자 6.75.0 |
| `fmt -check`, `validate` | 통과 |
| plan | 생성 3, 변경 0, 삭제 0 |
| apply | 생성 3, 변경 0, 삭제 0 |
| plan 재실행 | `No changes` |
| state 저장 위치 | `prod/foundation/terraform.tfstate` (S3) |
| 역할 신뢰 조건 | 인프라 저장소의 `pull_request`, 대상 `sts.amazonaws.com` |

### 6-2. 권한 테스트 (2026-12-23)

IAM 정책 시뮬레이터(`aws iam simulate-principal-policy`)로 확인. 실제 리소스 변경 없음

| 구분 | 작업 | 기대 | 결과 |
| --- | --- | --- | --- |
| 리소스 조회 | `ec2:DescribeVpcs`, `iam:GetRole` | 허용 | `allowed` |
| state 읽기 | `s3:GetObject` | 허용 | `allowed` |
| 리소스 생성 | `ec2:RunInstances`, `iam:CreateRole` | 거부 | `implicitDeny` |
| state 쓰기·삭제 | `s3:PutObject`, `s3:DeleteObject` | 거부 | `implicitDeny` |
| 비밀값 읽기 | `secretsmanager:GetSecretValue`, `ssm:GetParameter` | 거부 | `explicitDeny` |
| 로그 읽기 | `logs:FilterLogEvents` | 거부 | `explicitDeny` |
| AWSome 외 버킷 파일 읽기 | `s3:GetObject` | 거부 | `explicitDeny` |

- `implicitDeny`: 허용한 정책이 없어 거부
- `explicitDeny`: 차단 정책으로 직접 거부. 이후 다른 허용 정책이 추가돼도 거부 유지

### 6-3. 후속 확인

- GitHub Actions의 실제 역할 인증: 3단계 plan 워크플로에서 확인

## 7. 이슈와 해결

- 상태 버킷 이름에 계정 ID 포함: 공개 저장소 노출 방지를 위해 `backend.tf`에서 제외하고 `terraform init` 시 전달

## 8. 다음 단계

- 3단계: 프론트 S3·CloudFront와 배포 역할 구성
- plan 워크플로에서 역할 인증 실제 확인
