# D-007 브랜치 전략과 배포 트리거

| 상태 | 결정일 | 분류 | 영향 저장소 | 관련 결정 |
| --- | --- | --- | --- | --- |
| 🟢 결정 | 2026-12-22 | 운영 방식 | 인프라, 백엔드, 프론트 | D-001, D-003 |

**한눈에 보기**

| 구분 | 내용 |
| --- | --- |
| **결정** | Git Flow 기반. `develop` 병합 시 운영 반영, `main`은 단계 완료 최종본과 태그 |
| **이유** | 환경이 1개라 `develop`이 실제 운영이고, `main`은 단계별 기록으로 활용 |

## 1. 배경

- 운영 환경 1개 ([D-001](D-001-single-environment.md))
- 단계 완료 시점의 전체 구성 기록 필요 (회고, 포트폴리오, 재현)

```mermaid
%%{init: {"theme": "base", "gitGraph": {"showCommitLabel": false, "mainBranchName": "main"}, "themeVariables": {"fontSize": "14px", "git0": "#85B7EB", "gitBranchLabel0": "#042C53", "git1": "#9FE1CB", "gitBranchLabel1": "#04342C", "git2": "#CECBF6", "gitBranchLabel2": "#26215C", "git3": "#CECBF6", "gitBranchLabel3": "#26215C", "gitInv0": "#042C53", "gitInv1": "#04342C", "gitInv2": "#26215C", "gitInv3": "#26215C", "tagLabelBackground": "#FAEEDA", "tagLabelColor": "#633806", "tagLabelBorder": "#EF9F27"}}}%%
gitGraph
  commit tag: "v0.1"
  branch develop
  checkout develop
  commit
  branch feature/foundation-network
  checkout feature/foundation-network
  commit
  commit
  checkout develop
  merge feature/foundation-network tag: "운영 반영"
  branch feature/runtime-rds
  checkout feature/runtime-rds
  commit
  checkout develop
  merge feature/runtime-rds tag: "운영 반영"
  checkout main
  merge develop tag: "v1.0 단계 완료"
```

**요약** `feature/*` → `develop` 병합 시 운영 반영 · 단계 완료 시 `develop` → `main` 병합 후 태그

## 2. 선택지 비교

| 항목 | 일반 Git Flow | ✅ AWSome |
| --- | --- | --- |
| `develop` | 개발 환경 배포 | 운영 환경 배포 |
| `main` | 운영 환경 배포 | 기록·태그 |
| 안전장치 위치 | `main` 병합 전 | `develop` 병합 전 |

## 3. 결정 근거

1. 환경 1개에서 `main`을 배포 트리거로 두면 통합 결과를 검증할 환경이 없음
2. `develop` 병합 전에 PR·plan·승인을 집중해 안전장치 일원화
3. 세 저장소 동시 태그로 단계별 전체 구성 재현 가능

## 4. 영향

- **인프라**
  - [ ] `terraform-apply.yml` 트리거 `push: branches: [develop]`
  - [ ] OIDC 신뢰 조건 `ref:refs/heads/develop`
  - [ ] Argo CD Application `targetRevision: develop`
  - [ ] `develop` 브랜치 보호 (PR·plan·승인 필수)
- **백엔드**
  - [ ] `develop` 병합 시 배포, 인프라 저장소 `develop`의 이미지 태그 갱신
- **프론트**
  - [ ] `develop` 병합 시 배포

## 5. 전환 조건

- 개발 환경 추가 시 `develop` → 개발 환경, `main` → 운영 환경으로 전환

## 6. 참고

### 6-1. 브랜치별 동작

| 브랜치 | 역할 | 병합 시 동작 |
| --- | --- | --- |
| `feature/*` | 작업 단위 | PR 검증 (plan, 테스트, 빌드) |
| `develop` | 통합 및 운영 반영 | apply, 배포, Argo CD 동기화 |
| `main` | 단계 완료 최종본 | 배포 없음, 태그 생성 |

- `main` 병합은 세 저장소 동시 진행
- 태그 형식 `v<주>.<부>`, 태그 설명에 단계 이름

