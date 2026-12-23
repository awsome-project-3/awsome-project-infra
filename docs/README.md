# AWSome 인프라 문서

## 읽는 순서

| 순서 | 문서 | 내용 |
| --- | --- | --- |
| 1 | [architecture.md](architecture.md) | 전체 구조, 트래픽 경로, 레이어 책임, 설계 원칙, 개념 풀이 |
| 2 | [conventions.md](conventions.md) | 커밋, 브랜치, PR, Terraform, GitOps 규칙 |
| 3 | [decisions/](decisions/README.md) | 기능별 의사결정 기록 (비교표, 결정, 근거, 전환 조건) |
| 4 | [expansion/](expansion/README.md) | 현재 구현하지 않은 확장 계획과 전환 방법 |
| 5 | [handoff/](handoff/README.md) | 다른 저장소에 전달할 요청 사항 (`backend/`, `frontend/` 등 저장소별 디렉터리) |
| 6 | [build-plan.md](build-plan.md) | 단계별 구축·CI/CD 작업 목록과 브랜치 |
| 7 | [build-log/](build-log/README.md) | 단계별 실제 진행 기록 (설계, 구현, 보안, 결과) |
| 8 | runbooks/ | 장애 대응 절차 (해당 기능 구축 시 작성) |

## 문서 작성 규칙

- 결정 1건 = 파일 1개. 새 결정은 `decisions/`에 `D-<번호>-<영문-이름>.md`로 추가하고 목록 갱신
- 결정 변경 시 기존 문서 삭제 금지. 상태를 `대체됨`으로 바꾸고 새 결정 문서 링크
- 구현하지 않은 확장 방안은 `expansion/`, 다른 저장소 작업이 필요한 사항은 `handoff/`에 기록
- 문체: 개조식, 비교는 표 사용
- 코드 변경과 관련 문서 변경은 같은 PR에 포함
