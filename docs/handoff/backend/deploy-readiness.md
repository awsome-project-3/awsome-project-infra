# 백엔드 운영 배포 전 확인 사항

| 항목 | 내용 |
| --- | --- |
| 상태 | 작성 |
| 대상 | 백엔드 저장소 |
| 관련 결정 | [D-004](../../decisions/D-004-db-migration.md), [D-009](../../decisions/D-009-redis.md), [D-011](../../decisions/D-011-domain-and-origin-protection.md) |

작업 순서는 [backend-tasks.md](backend-tasks.md) 기준

## 배경
- 백엔드 `develop`(`b237445`) 코드를 기준으로 운영 배포에 부족한 항목 확인 (2026-12-23)
- 로컬 환경과 같은 버전, 데이터, 설정으로 운영 환경 구성 필요

## 확인 결과

| 항목 | 현재 | 운영에 필요한 것 |
| --- | --- | --- |
| Docker 이미지 | `Dockerfile` 없음 | API용, Lambda용 각 1개 |
| 라이브러리 버전 | `requirements.txt`에 버전 없음 | 로컬에서 확인한 버전으로 고정 |
| DB 구조 | Alembic 파일이 저장소에 없음 | `alembic.ini`, `migrations/` 커밋 |
| 상태 확인 주소 | 없음 | 인증 없는 `/health` |
| HTTPS 확인 | 요청 주소가 `https`가 아니면 거부 | CloudFront → ALB가 HTTP이므로 원래 접속 방식 확인 필요 |
| 접속자 IP | 연결된 주소 사용 | ALB 뒤에서는 실제 접속자 IP 전달 확인. 로그인 횟수 제한에 영향 |
| 강의 본문 | 저장소의 `content/` 사용 | 이미지에 `content/` 포함 |

## 요청 사항
- 아래 항목의 파일 내용 작성 완료, 백엔드 PR 병합 후 체크
- [ ] `Dockerfile`, `Dockerfile.lambda`, `.dockerignore` 추가 (Python 3.14)
- [ ] 라이브러리 버전 고정: `constraints.txt` (`requirements.txt`는 유지)
- [ ] `ci.yml`: 테스트, 이미지 빌드 확인. `deploy.yml`: ECR 업로드
- [ ] `alembic.ini`, `migrations/` 커밋
- [ ] `/health` 추가
- [ ] HTTPS 확인 방식 수정: 비밀 헤더 일치 시 HTTPS로 인정 → [origin-verify-header.md](origin-verify-header.md)
- [ ] 로그인 횟수 제한에 사용하는 접속자 IP 확인: 비밀 헤더가 일치할 때만 `X-Forwarded-For` 끝에서 두 번째 값 사용

## 필요한 환경 변수

| 구분 | 이름 |
| --- | --- |
| 비밀값 | `DATABASE_URL`, `AUTH_JWT_SECRET`, `OPENAI_API_KEY`, `ORIGIN_VERIFY_SECRET` |
| 인증 | `AUTH_ENVIRONMENT=production`, `AUTH_REDIS_URL` |
| 모의시험 | `EXAM_REDIS_URL` |
| RAG | `RAG_STORAGE_BACKEND=s3`, `RAG_S3_BUCKET`, `RAG_EMBEDDING_BACKEND=bedrock`, `RAG_EMBEDDING_MODEL`, `RAG_EMBEDDING_DIM`, `RAG_BEDROCK_REGION`, `RAG_PROCESSING_MODE` |

- `RAG_EMBEDDING_BACKEND`의 기본값은 `hash`. `bedrock`으로 설정하지 않으면 저장된 학습 자료 검색 불가

## 초안 검증 결과 (2026-12-23)

| 확인 | 결과 |
| --- | --- |
| 비밀 헤더 없는 로그인 요청 | 403 `ORIGIN_FORBIDDEN` |
| 비밀 헤더가 있는 운영 모드 로그인 요청 | HTTPS 검사 통과 |
| 추가한 테스트 | 7개 통과 |
| Alembic 최신 버전 | 로컬 기준 DB와 일치 (`0005`) |
| 리눅스용 라이브러리 설치 파일 | 모두 존재 |
| 이미지 빌드, 전체 테스트 | 백엔드 PR의 CI에서 확인 예정 |

## 인프라 측 준비 사항
- 위 파일의 내용 초안 제공, 병합은 백엔드 저장소에서 진행
- RDS, Redis, 콘텐츠 버킷, Bedrock 권한, 비밀값 주입
