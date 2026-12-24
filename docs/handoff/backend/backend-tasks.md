# 백엔드 저장소 작업 목록 (Docker, CI/CD)

| 항목 | 내용 |
| --- | --- |
| 상태 | 반영 완료 (`main` 룰셋 남음) |
| 대상 | 백엔드 저장소 |
| 관련 결정 | [D-004](../../decisions/D-004-db-migration.md), [D-007](../../decisions/D-007-branch-strategy.md), [D-011](../../decisions/D-011-domain-and-origin-protection.md), [D-012](../../decisions/D-012-rag-lambda-deploy.md) |

백엔드 저장소에서 할 일은 이 문서를 기준으로 진행. 배경과 상세 조건은 각 항목의 링크 참조

- 브랜치: 백엔드 저장소 `develop`에서 `feature/deploy-setup` 생성 후 작업, `develop`으로 PR

## 역할 구분

| 인프라 저장소 | 백엔드 저장소 |
| --- | --- |
| 네트워크, EKS, RDS, Redis, 로드밸런서 | `Dockerfile`, `Dockerfile.lambda`, `.dockerignore` |
| 이미지 저장소(ECR), 배포 역할 | CI(테스트, 이미지 빌드), ECR 업로드 |
| 비밀값 보관함과 파드 주입 | 환경 변수를 읽는 코드 |
| Argo CD 배포 설정, 마이그레이션 실행 | Alembic 파일 |
| CloudFront 비밀 헤더 추가 | 비밀 헤더 검증 코드, `/health` |

## 작업 순서

### 1. 이미지
- [x] `Dockerfile`: Python 3.14, 포트 8000, 관리자 권한 없는 사용자로 실행
  - 포함: `app/`, `content/`, `migrations/`, `alembic.ini`
  - 실행: `uvicorn app.main:app --host 0.0.0.0 --port 8000`
- [x] `Dockerfile.lambda`: `public.ecr.aws/lambda/python:3.14`, 핸들러 `app.domains.rag.lambda_handler.handler`
- [x] `.dockerignore`: `.env`, 테스트, 로컬 자료 제외
- [x] 라이브러리 버전 고정. `requirements.txt`에 버전이 없어 빌드 시점마다 달라질 수 있음

### 2. 코드
- [x] `alembic.ini`, `migrations/` `0001`~`0007` 커밋. 이미지 안에서 `alembic upgrade head` 실행 가능해야 함
- [x] `/health`: 로그인 없이 200 응답. DB는 확인하지 않음
- [x] 비밀 헤더 검증과 HTTPS 인정 처리: [origin-verify-header.md](origin-verify-header.md). 없으면 운영에서 로그인 불가

### 3. GitHub 설정
- [x] Secrets에 `AWS_DEPLOY_ROLE_ARN` 등록 (계정 ID 포함, Variables 사용 금지). 값은 인프라 담당이 전달
- [x] `develop` 룰셋: CI 통과 필수, Squash
- [ ] `main` 룰셋: Merge commit

### 4. CI (`.github/workflows/ci.yml`, PR)
- [x] 테스트 실행: pgvector가 있는 PostgreSQL 17 서비스, `TEST_DATABASE_URL` 설정
- [x] 이미지 2종 빌드와 `/health` 응답 확인. AWS 권한 없이 실행

### 5. 배포 (`.github/workflows/deploy.yml`, `develop` push)
- [x] OIDC로 `AWS_DEPLOY_ROLE_ARN` 사용 (`permissions: id-token: write`), `mask-aws-account-id: true`
- [x] 이미지 2종을 아래 규칙으로 ECR에 업로드
- [x] 인프라 저장소 이미지 태그 갱신: [D-016](../../decisions/D-016-image-tag-automation.md) 방식으로 추가

## 지켜야 하는 값

| 항목 | 값 |
| --- | --- |
| 리전 | `ap-northeast-2` |
| API 이미지 저장소 | `awsome-prod-api` |
| Lambda 이미지 저장소 | `awsome-prod-rag-lambda` |
| 이미지 태그 | 커밋 해시. 덮어쓰기 금지 설정으로 `latest` 사용 불가 |
| CPU 종류 | `linux/amd64` |
| 배포 역할 사용 조건 | `develop` 브랜치에서 실행된 워크플로만 가능. PR과 다른 브랜치는 거부 |
| 배포 역할 권한 | 위 저장소 2개에 업로드만 가능. 이미지 삭제, 다른 AWS 작업 불가 |
| Lambda 이미지 | `docker build --provenance=false`로 빌드. 부가 정보가 붙은 이미지는 Lambda에서 사용 불가 |

환경 변수 목록: [deploy-readiness.md](deploy-readiness.md#필요한-환경-변수). 값은 인프라에서 주입하므로 이미지에 넣지 않음

## 완료 확인
- [x] PR에서 CI 통과
- [x] `develop` 병합 후 ECR 저장소 2개에 커밋 해시 태그 이미지 존재
- [x] Actions 로그에 계정 ID가 보이지 않음
- [x] 인프라 담당에게 커밋 해시 전달 → 첫 배포 진행

## 협의 필요
- 이미지 태그 갱신 방식: GitHub App으로 자동 변경 ([D-016](../../decisions/D-016-image-tag-automation.md))
- 자동화가 실패하면 인프라 담당이 이미지 태그를 직접 갱신
- Lambda 코드 갱신(`update-function-code`)은 8단계에서 함수를 만든 뒤 추가
- 새 라이브러리 추가 시 고정한 버전 목록도 함께 수정

## 확인 결과 (2026-12-23)

| 확인 | 결과 |
| --- | --- |
| CI `verify`, `image` | 성공 |
| ECR 업로드 | 2개 저장소에 커밋 해시 태그 이미지 존재. API 212MB, Lambda 377MB |
| Actions 로그의 계정 ID | 0건 |
| 이미지 취약점 검사 | 기본 이미지의 OS 패키지에서 CRITICAL·HIGH 발견 (API: `perl`, `util-linux` / Lambda: `glibc`, `krb5` 등) |

- 취약점 의미와 조치 방법: [확장 계획](../../expansion/README.md#이미지-취약점-조치)
