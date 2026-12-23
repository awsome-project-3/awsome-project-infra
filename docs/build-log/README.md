# 단계별 구축 기록

[구축 작업 목록](../build-plan.md)의 단계별 실제 진행 기록. 설계 → 구현 → 보안 → 실행 절차 → 결과 순서로 작성.

| 단계 | 문서 | 브랜치 | 상태 |
| --- | --- | --- | --- |
| 1 | [01-bootstrap.md](01-bootstrap.md) | `feature/bootstrap-state` | 🟢 완료 |
| 2 | [02-foundation-oidc.md](02-foundation-oidc.md) | `feature/foundation-oidc` | 🟢 완료 |
| 3 | [03-frontend.md](03-frontend.md) | `feature/frontend-cloudfront`, `feature/frontend-deploy-docs` | 🟢 완료 |
| 4 | [04-foundation-network.md](04-foundation-network.md) | `feature/foundation-network` | 🟢 완료 |
| 5 | [05-runtime-eks-rds.md](05-runtime-eks-rds.md) | `feature/runtime-eks-rds` | 🟢 완료 |
| 6 | [06-gitops-bootstrap.md](06-gitops-bootstrap.md) | `feature/gitops-bootstrap` | 🟢 완료 |
| 7 | [07-frontend-backend-connect.md](07-frontend-backend-connect.md) | `feature/frontend-backend-connect` | 🟢 완료 |
| 8 | [08-runtime-rag-lambda.md](08-runtime-rag-lambda.md) | `feature/runtime-rag-lambda` | 🟢 완료 |
| 9 | [09-gitops-monitoring.md](09-gitops-monitoring.md) | `feature/gitops-monitoring`, `feature/gitops-api-metrics`, `feature/gitops-grafana-access` | 🟡 진행 중 |

## 문서 구성

| 섹션 | 내용 |
| --- | --- |
| 메타 표 | 단계, 브랜치, 상태, 작업일, 관련 결정 |
| 1. 목표 | 이 단계에서 만드는 것 |
| 2. 설계 | 설정 · 값 · 이유 |
| 3. 구현 | 파일별 역할, 핵심 코드와 설명 |
| 4. 보안 | 적용한 보안 설정, 적용하지 않은 것과 이유, 남은 위험 |
| 5. 실행 절차 | 실제 실행 명령어 순서 |
| 6. 결과 | 생성 리소스, 출력값, 완료 확인 |
| 7. 이슈와 해결 | 진행 중 문제와 해결 방법 |
| 8. 다음 단계 | 다음 단계에 넘기는 값과 준비 사항 |

- 상태: 🟡 진행 중 · 🟢 완료 · ⚪ 대기
- 결정이 새로 생기면 [decisions/](../decisions/README.md)에 별도 기록 후 링크
