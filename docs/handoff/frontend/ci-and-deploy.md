# 프론트 CI와 자동 배포 워크플로

| 항목 | 내용 |
| --- | --- |
| 상태 | 반영 완료 (룰셋의 필수 검사 설정만 남음) |
| 대상 | 프론트 저장소 |
| 관련 결정 | [D-003](../../decisions/D-003-terraform-change-flow.md), [D-005](../../decisions/D-005-frontend-static-deploy.md) |

## 배경
- 비공개 S3 버킷, CloudFront, 배포 역할 생성 완료 ([구축 기록](../../build-log/03-frontend.md))
- 배포 역할은 프론트 저장소 `develop` 브랜치에서만 사용 가능. PR과 다른 브랜치는 AWS 인증 거부

## 요청 사항
- [x] GitHub Secrets 2개, Variables 1개 등록 (인프라 담당 등록 완료)
- [x] `.github/workflows/ci.yml` 추가
- [x] `.github/workflows/deploy.yml` 추가
- [x] `.github/dependabot.yml` 추가
- [x] `develop` 병합 후 Actions 성공, 접속 주소 화면, 하위 주소 새로고침 확인
- [ ] `develop` 룰셋에 `verify` 검사 통과 필수 추가 (`ci.yml` 최초 실행 후)

### GitHub Secrets와 Variables

등록 위치: Settings → Secrets and variables → Actions. 2026-12-23 등록 완료

| 이름 | 등록 위치 | Terraform 출력 | 계정 ID 포함 |
| --- | --- | --- | --- |
| `AWS_DEPLOY_ROLE_ARN` | Secrets | `deploy_role_arn` | 포함 |
| `FRONTEND_BUCKET` | Secrets | `frontend_bucket` | 포함 |
| `CLOUDFRONT_DISTRIBUTION_ID` | Variables | `cloudfront_distribution_id` | 미포함 |

- 공개 저장소의 Actions 로그는 누구나 조회 가능. 계정 ID가 포함된 값은 로그에서 가려지는 Secrets 사용
- `mask-aws-account-id: true`로 인증 이후 로그의 계정 ID도 가림
- 다시 등록할 때는 인프라 저장소의 `terraform/frontend`에서 실행. 값을 화면에 출력하지 않고 바로 전달

```powershell
$repo = "awsome-project-3/awsome-project-frontend"
gh secret set AWS_DEPLOY_ROLE_ARN -R $repo --body (terraform output -raw deploy_role_arn)
gh secret set FRONTEND_BUCKET -R $repo --body (terraform output -raw frontend_bucket)
gh variable set CLOUDFRONT_DISTRIBUTION_ID -R $repo --body (terraform output -raw cloudfront_distribution_id)

# 이름만 확인
gh secret list -R $repo --json name
gh variable list -R $repo --json name
```

### `.github/workflows/ci.yml`

```yaml
name: CI

on:
  pull_request:
    branches: [develop, main]

permissions:
  contents: read

concurrency:
  group: ci-${{ github.ref }}
  cancel-in-progress: true

jobs:
  verify:
    runs-on: ubuntu-latest
    timeout-minutes: 10
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false
      - uses: actions/setup-node@8fccf151e3ba8038c300f83b40c8fd1e94f9c5ce # v7.2.0
        with:
          node-version-file: package.json
          cache: npm
      - run: npm ci
      - run: npm run lint
      # 타입 체크(tsc -b)와 vite build를 함께 실행
      - run: npm run build
```

### `.github/workflows/deploy.yml`

```yaml
name: Deploy

on:
  push:
    branches: [develop]
  workflow_dispatch:

permissions:
  contents: read

# 배포가 겹치지 않도록 순서대로 실행
concurrency:
  group: deploy-frontend
  cancel-in-progress: false

jobs:
  # 외부 패키지를 실행하는 빌드에는 AWS 권한을 주지 않음
  build:
    runs-on: ubuntu-latest
    timeout-minutes: 10
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false
      - uses: actions/setup-node@8fccf151e3ba8038c300f83b40c8fd1e94f9c5ce # v7.2.0
        with:
          node-version-file: package.json
          cache: npm
      - run: npm ci
      - run: npm run build
      - uses: actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9 # v7.0.2
        with:
          name: dist
          path: dist
          if-no-files-found: error
          retention-days: 1

  deploy:
    needs: build
    if: github.ref == 'refs/heads/develop'
    runs-on: ubuntu-latest
    timeout-minutes: 10
    permissions:
      id-token: write # OIDC 토큰 발급
    env:
      FRONTEND_BUCKET: ${{ secrets.FRONTEND_BUCKET }}
      CLOUDFRONT_DISTRIBUTION_ID: ${{ vars.CLOUDFRONT_DISTRIBUTION_ID }}
    steps:
      - uses: actions/download-artifact@9000827ccba6bdab643e8b6fd33ac0654aef8333 # v8.0.2
        with:
          name: dist
          path: dist
      - uses: aws-actions/configure-aws-credentials@789683517d297d8e6dae7a179e3ab5483a61a739 # v6.3.3
        with:
          role-to-assume: ${{ secrets.AWS_DEPLOY_ROLE_ARN }}
          aws-region: ap-northeast-2
          mask-aws-account-id: true # 공개 로그에서 계정 ID 가림

      # index.html을 마지막에 올려 새 화면이 아직 없는 파일을 찾는 상황 방지
      - name: Upload hashed assets
        run: |
          aws s3 sync dist/assets "s3://$FRONTEND_BUCKET/assets" \
            --cache-control "public, max-age=31536000, immutable" --only-show-errors
      - name: Upload other files
        run: |
          aws s3 sync dist "s3://$FRONTEND_BUCKET" \
            --exclude "assets/*" --exclude index.html \
            --cache-control no-cache --only-show-errors
      - name: Upload index.html
        run: |
          aws s3 cp dist/index.html "s3://$FRONTEND_BUCKET/index.html" \
            --cache-control no-cache --only-show-errors
      - name: Invalidate index.html
        run: |
          aws cloudfront create-invalidation \
            --distribution-id "$CLOUDFRONT_DISTRIBUTION_ID" \
            --paths /index.html --query Invalidation.Status --output text
```

### `.github/dependabot.yml`

```yaml
version: 2
updates:
  - package-ecosystem: github-actions
    directory: /
    schedule:
      interval: monthly
    groups:
      actions:
        patterns: ["*"]
```

- 워크플로에서 쓰는 외부 액션의 새 버전을 월 1회 확인해 PR 1개로 제안
- npm 패키지는 대상 아님

### 팀 공유 사항

| 상황 | 내용 |
| --- | --- |
| PR 생성 | `verify` 검사 자동 실행 (lint, 타입 체크, 빌드). 실패 시 수정 후 다시 푸시 |
| `develop` 병합 | 서비스 주소에 바로 배포. 화면 확인을 마친 변경만 병합 |
| 배포 확인 | Actions 탭의 `Deploy` 실행 결과 확인 |
| 배포 후 문제 발생 | 해당 PR을 Revert해 병합하면 이전 코드로 다시 배포 |
| Node 버전 변경 | `package.json`의 `engines.node`만 수정. 워크플로가 같은 값 사용 |
| Dependabot PR | `verify` 통과와 변경 내용 확인 후 병합 |

### 워크플로 설계 기준

| 설정 | 이유 |
| --- | --- |
| GitHub OIDC 임시 권한 | Access Key를 저장하지 않아 유출 대상 없음 |
| 빌드와 배포 작업 분리 | 외부 패키지가 실행되는 빌드에 AWS 권한 미부여 |
| 외부 액션을 커밋 해시로 고정 | 태그가 다른 코드로 바뀌어도 영향 없음 |
| 검사 이름 `verify`, 배포용 빌드 이름 `build` | 이름이 같으면 필수 검사 지정 시 구분 불가 |
| 배포 순차 실행 | 동시 병합 시 배포 충돌 방지 |

### 캐시 기준

| 파일 | `Cache-Control` | 이유 |
| --- | --- | --- |
| `assets/*` | `public, max-age=31536000, immutable` | 내용이 바뀌면 파일명도 변경 |
| `models/*.onnx` 등 나머지 | `no-cache` | 파일명이 고정이라 장기 캐시 시 이전 파일 사용 |
| `index.html` | `no-cache` | 항상 최신 화면 사용 |

### 주의 사항
- `aws s3 sync`에 `--delete` 사용 금지: 배포 역할에 삭제 권한 없음
- `VITE_*` 값은 빌드 결과물에 공개되므로 비밀값 사용 금지
- API 호출은 현재 코드의 상대 경로 `/api` 유지. `/api/*`는 백엔드 미구축으로 7단계에서 연결 예정이며, 그전까지 배포 화면에서 로그인 등 API 기능 사용 불가

## 인프라 측 준비 사항
- [x] 버킷, CloudFront, 배포 역할 생성
- [x] 배포 역할의 허용·거부 권한 확인 (IAM 정책 시뮬레이터)
- [x] 프론트 `develop` 임시 복제본에서 `npm ci`, lint, 빌드 통과
- [x] 업로드 명령 3개 `--dryrun` 확인: 빌드 결과 207개 파일 모두 포함
- [x] GitHub Actions의 실제 역할 인증과 배포, 로그의 계정 ID·버킷 이름 가림 확인 (2026-12-23)
