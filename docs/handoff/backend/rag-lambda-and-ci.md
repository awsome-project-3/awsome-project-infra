# 백엔드 CI 배포 흐름과 RAG Lambda 이미지

| 항목 | 내용 |
| --- | --- |
| 상태 | 작성 |
| 대상 | 백엔드 저장소 (CI, RAG 담당) |
| 관련 결정 | [D-004](../../decisions/D-004-db-migration.md), [D-007](../../decisions/D-007-branch-strategy.md), [D-012](../../decisions/D-012-rag-lambda-deploy.md) |

작업 순서는 [backend-tasks.md](backend-tasks.md) 기준

## 배경
- `develop` 병합 시 운영 반영 (브랜치 전략 공통)
- API는 GitOps(Argo CD), RAG Lambda는 컨테이너 이미지 방식
- 인프라는 함수·권한·저장소를 만들고, 이미지 빌드와 코드 갱신은 백엔드 CI 담당

## 요청 사항

### API 배포 (GitHub Actions, `develop` 병합 시)
- [ ] `Dockerfile` 작성 (API 이미지)
- [ ] 테스트 → 이미지 빌드 → ECR `awsome-prod-api` 푸시, 태그는 커밋 해시
- [ ] 인프라 저장소 `develop` 브랜치의 `gitops/apps/api/values.yaml` → `image.tag` 갱신 커밋
- [ ] AWS 인증은 OIDC 역할 `awsome-prod-backend-ci` 사용 (Access Key 저장 금지)
- [ ] `alembic.ini`, `migrations/env.py`, 리비전 파일 `0001`~`0007` 커밋 (파일 확보, 저장소 미반영)
- [ ] 첫 리비전에 `CREATE EXTENSION IF NOT EXISTS vector`
- [ ] 컬럼 삭제·이름 변경은 두 번의 배포로 분리 (Expand-Contract)

### RAG Lambda (GitHub Actions, `develop` 병합 시)
- [ ] Lambda용 Dockerfile 작성
  - 베이스 이미지: AWS Lambda Python 공식 이미지
  - 핸들러: `app.domains.rag.lambda_handler.handler`
- [ ] 이미지 빌드 → ECR `awsome-prod-rag-lambda` 푸시, 태그는 커밋 해시
- [ ] `aws lambda update-function-code --function-name <함수 이름> --image-uri <이미지 URI>` 실행
- [ ] Lambda 환경 변수 목록 확정 후 공유 (현재 기준: `RAG_STORAGE_BACKEND=s3`, `RAG_S3_BUCKET`, `RAG_EMBEDDING_BACKEND=bedrock`, `RAG_EMBEDDING_MODEL`, `RAG_EMBEDDING_DIM`, `RAG_BEDROCK_REGION`, DB 접속 정보)
- [ ] 메모리·타임아웃 권장값 공유 (큰 문서 처리 시간 기준)

## 인프라 측 준비 사항
- ECR 저장소 `api`, `rag-lambda`
- OIDC 역할 `awsome-prod-backend-ci`: ECR 푸시, RAG 함수 `UpdateFunctionCode`, 인프라 저장소 태그 갱신용 권한 별도 협의
- Lambda 함수·VPC·IAM·S3 트리거, `image_uri`는 CI 갱신 허용(`ignore_changes`)
- `DATABASE_URL` 등 비밀값은 Secrets Manager 관리, Lambda·API에 주입

## 협의 필요
- 인프라 저장소 이미지 태그 갱신 방식 (GitHub App 토큰, 배포 키 등)
- 최초 배포 전 `RAG_PROCESSING_MODE=inline` 운영 여부
