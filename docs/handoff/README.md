# 다른 저장소 전달 사항

인프라 설계상 다른 저장소 작업이 필요한 항목. 저장소별 디렉터리에 1건 1파일로 기록.

| 저장소 | 문서 | 내용 | 우선순위 |
| --- | --- | --- | --- |
| 프론트 | [frontend/ci-and-deploy.md](frontend/ci-and-deploy.md) | PR 검사, S3·CloudFront 자동 배포 워크플로 | 높음 (배포 전 필수) |
| 백엔드 | **[backend/backend-tasks.md](backend/backend-tasks.md)** | 백엔드 저장소 작업 목록 (Docker, CI/CD). 가장 먼저 확인 | 높음 (배포 전 필수) |
| 백엔드 | [backend/deploy-readiness.md](backend/deploy-readiness.md) | 운영 배포 전 확인 사항, 환경 변수 | 높음 (배포 전 필수) |
| 백엔드 | [backend/rag-lambda-and-ci.md](backend/rag-lambda-and-ci.md) | CI 배포 흐름, RAG Lambda 이미지 | 높음 (배포 전 필수) |
| 백엔드 | [backend/origin-verify-header.md](backend/origin-verify-header.md) | CloudFront 비밀 헤더 검증, HTTPS 인정 처리 | 높음 (로그인에 필요) |
| 백엔드, 프론트 | [backend/admin-monitoring.md](backend/admin-monitoring.md) | 관리자 시스템 상태 화면 연동 | 높음 |
| 백엔드 | [backend/mcp-performance.md](backend/mcp-performance.md) | AWS 문서 MCP 성능 개선 | 중간 |

## 작성 규칙
- 요청 배경, 요청 사항(체크박스), 인프라 측 준비 사항, 관련 결정 링크 포함
- 전달 후 상태 갱신: `작성` → `전달` → `반영 완료`
