# 3단계. frontend: 정적 배포와 프론트 CI/CD

| 단계 | 브랜치 | 상태 | 작업일 | 관련 결정 |
| --- | --- | --- | --- | --- |
| 3 | `feature/frontend-cloudfront` | 🟡 진행 중 | 2026-12-23 | [D-005](../decisions/D-005-frontend-static-deploy.md), [D-011](../decisions/D-011-domain-and-origin-protection.md) |

## 1. 목표

- React 빌드 결과물을 비공개 S3 버킷과 CloudFront로 제공
- 프론트 저장소 `develop` 병합 시 자동 배포할 역할 구성

## 2. 설계

| 항목 | 설정 | 이유 |
| --- | --- | --- |
| 버킷 | `awsome-prod-frontend-<계정ID>`, 비공개 | CloudFront를 거치지 않는 접근 차단 |
| 버킷 접근 | OAC, 이 배포만 허용 | 다른 CloudFront 배포의 접근 차단 |
| 주소 | `*.cloudfront.net` 기본 인증서 | 도메인 미사용 |
| 캐시 | `Managed-CachingOptimized` | 파일의 `Cache-Control` 값을 따름 |
| 보안 헤더 | `Managed-SecurityHeadersPolicy` | HSTS, 클릭재킹·MIME 추측 방지 |
| SPA 라우팅 | CloudFront Function | 하위 주소 새로고침 오류 방지, `/api/*` 오류 응답에 영향 없음 |
| 가격 등급 | `PriceClass_200` | 한국 엣지 포함 등급 중 최저 비용 |
| 버전 관리 | 미사용 | 원본은 Git, 재빌드로 복구 가능 |
| `/api/*` | 미포함 (7단계) | ALB 생성 전 |

## 3. 구현

| 파일 | 리소스 | 내용 |
| --- | --- | --- |
| `s3.tf` | `aws_s3_bucket` 외 4개 | 버킷, 퍼블릭 차단, ACL 비활성화, 암호화, 버킷 정책 |
| `cloudfront.tf` | `aws_cloudfront_origin_access_control` | 비공개 버킷 접근용 서명 |
| `cloudfront.tf` | `aws_cloudfront_function` | SPA 라우팅 (`functions/spa-rewrite.js`) |
| `cloudfront.tf` | `aws_cloudfront_distribution` | 배포 |
| `deploy_role.tf` | `aws_iam_role`, `aws_iam_role_policy` | 프론트 배포 역할과 권한 |
| `outputs.tf` | - | 접속 주소, GitHub Secrets·Variables 등록 값 |

## 4. 보안

| 항목 | 방식 | 막는 위험 |
| --- | --- | --- |
| 버킷 직접 접근 차단 | 퍼블릭 차단 4종, OAC | CloudFront 우회 |
| HTTPS 강제 | CloudFront 리다이렉트, 버킷 정책 | 평문 통신 |
| 배포 역할 사용처 제한 | 프론트 저장소 `develop`만 허용, 고유 ID 확인 | PR·다른 저장소의 운영 배포 |
| 배포 역할 권한 최소화 | 업로드, 캐시 무효화만 허용. 삭제 없음 | 자격 증명 유출 시 피해 범위 |

### 남은 위험과 대응

- CloudFront 기본 인증서는 최소 TLS 버전 지정 불가: 도메인 도입 시 `TLSv1.2_2021` 이상 적용
- 삭제 권한이 없어 이전 빌드 파일 누적: 용량이 커지면 수명 주기 또는 정리 작업 추가
- `VITE_*` 값은 빌드 결과물에 포함되어 공개: 비밀값 사용 금지

## 5. 실행 절차

```powershell
cd terraform/bootstrap
$bucket = terraform output -raw state_bucket_name
cd ../frontend
terraform init "-backend-config=bucket=$bucket"
terraform fmt -check -recursive
terraform validate
terraform plan "-out=tfplan"
terraform apply tfplan
```

## 6. 결과

### 6-1. plan · apply (2026-12-23)

| 항목 | 결과 |
| --- | --- |
| 버전 | AWS 공급자 6.75.0 |
| `fmt -check`, `validate` | 통과 |
| plan | 생성 10, 변경 0, 삭제 0 |
| apply | 생성 10, 변경 0, 삭제 0 |
| plan 재실행 | `No changes` |
| state 저장 위치 | `prod/frontend/terraform.tfstate` (S3) |
| 접속 주소 | `terraform output site_url`로 확인 |

### 6-2. 동작 테스트 (2026-12-23)

테스트용 `index.html`을 올린 뒤 `curl`로 확인

| 구분 | 작업 | 기대 | 결과 |
| --- | --- | --- | --- |
| 접속 | CloudFront 주소 `/` | 200 | 200 |
| HTTPS 전환 | `http://` 주소 접속 | HTTPS로 이동 | 301, `https://` 주소로 이동 |
| 하위 주소 새로고침 | `/courses/1` 직접 접속 | 200, `index.html` | 200, `index.html` |
| 없는 파일 | `/assets/none.js` | 오류 응답 | 403 |
| 쓰기 요청 | CloudFront 주소로 `PUT` | 거부 | 403 |
| S3 직접 접근 | S3 주소의 `index.html` (HTTPS, HTTP) | 거부 | 403 |
| S3 목록 조회 | S3 버킷 주소 | 거부 | 403 |

보안 헤더

| 헤더 | 값 |
| --- | --- |
| `Strict-Transport-Security` | `max-age=31536000` |
| `X-Content-Type-Options` | `nosniff` |
| `X-Frame-Options` | `SAMEORIGIN` |
| `Referrer-Policy` | `strict-origin-when-cross-origin` |
| `X-XSS-Protection` | `1; mode=block` |

### 6-3. 배포 역할 권한 테스트 (2026-12-23)

IAM 정책 시뮬레이터(`aws iam simulate-principal-policy`)로 확인. 실제 리소스 변경 없음

| 구분 | 작업 | 기대 | 결과 |
| --- | --- | --- | --- |
| 프론트 버킷 업로드 | `s3:PutObject` | 허용 | `allowed` |
| 프론트 버킷 목록 조회 | `s3:ListBucket` | 허용 | `allowed` |
| 캐시 갱신, 상태 조회 | `cloudfront:CreateInvalidation`, `cloudfront:GetInvalidation` | 허용 | `allowed` |
| 파일·버킷 삭제 | `s3:DeleteObject`, `s3:DeleteBucket` | 거부 | `implicitDeny` |
| 버킷 정책 변경 | `s3:PutBucketPolicy` | 거부 | `implicitDeny` |
| 상태 버킷 접근 | `s3:PutObject`, `s3:GetObject`, `s3:ListBucket` | 거부 | `implicitDeny` |
| 다른 버킷 업로드 | `s3:PutObject` | 거부 | `implicitDeny` |
| 다른 배포의 캐시 갱신 | `cloudfront:CreateInvalidation` | 거부 | `implicitDeny` |
| CloudFront 설정 변경 | `cloudfront:UpdateDistribution` | 거부 | `implicitDeny` |

### 6-4. 프론트 워크플로 사전 확인 (2026-12-23)

| 항목 | 결과 |
| --- | --- |
| `npm ci`, lint, 빌드 | 프론트 `develop` 임시 복제본에서 통과 |
| 업로드 명령 | `--dryrun`으로 빌드 결과 207개 파일 모두 포함 확인 |

### 6-5. 후속 확인

- GitHub Actions의 실제 역할 인증과 자동 배포: 프론트 저장소에 워크플로 추가 후 확인
- 테스트용 `index.html`은 첫 자동 배포 시 덮어쓰기
- 인프라 PR의 plan 워크플로(선택 작업)는 미작성, 2단계 후속 확인 항목 유지

## 7. 이슈와 해결

- 해시 없는 파일의 캐시: `models/*.onnx`는 파일명이 고정이라 장기 캐시 시 이전 파일 사용. 배포 워크플로에서 `no-cache`로 분리
- 없는 파일 요청 시 404 대신 403: CloudFront에 버킷 목록 권한을 주지 않아 S3가 파일 존재 여부를 숨김. 권한을 넓히지 않고 유지
- 계정 ID의 로그 노출 방지: 공개 저장소의 Actions 로그에서 Variables 값은 가려지지 않음
  - 결정: 계정 ID가 포함된 `AWS_DEPLOY_ROLE_ARN`, `FRONTEND_BUCKET`은 Secrets, `CLOUDFRONT_DISTRIBUTION_ID`는 Variables에 등록
  - 등록: `terraform output` 값을 `gh secret set`, `gh variable set`의 `--body`로 바로 전달, 화면과 파일에 출력하지 않음
  - 추가: 배포 워크플로의 AWS 인증 단계에 `mask-aws-account-id: true` 적용
  - 확인: `gh secret list`, `gh variable list`에서 이름 3개 확인 (2026-12-23). 실제 로그의 가림 여부는 첫 배포에서 확인

## 8. 다음 단계

- 프론트 저장소에 `ci.yml`, `deploy.yml` 추가: [전달 문서](../handoff/frontend/ci-and-deploy.md)
- 4단계: 네트워크와 장수명 리소스
