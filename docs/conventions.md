# AWSome 인프라 개발 컨벤션

## 커밋

### 커밋 메시지 형식

```text
<작업 타입>: <작업 내용>
```

### 작업 타입

| **타입** | **설명** |
| --- | --- |
| `begin` | 프로젝트 시작 |
| `feat` | 새로운 리소스·기능 추가 |
| `docs` | 문서 파일 추가 및 수정 |
| `add` | 기존 리소스·설정에 항목 추가 및 수정 |
| `typos` | 단순 오타 수정 |
| `fix` | 설정 오류 수정 |
| `test` | 테스트·검증 코드 작성 및 수정 |
| `rename` | 파일·경로 이동 또는 이름 변경 |
| `refactor` | 동작 변경 없는 구조 개선 |
| `comment` | 주석 추가 및 변경 |
| `remove` | 파일·리소스 삭제 |
| `branch` | 브랜치 추가 및 병합 |
| `chore` | 도구 버전·환경 설정 변경 |

## 브랜치

### 브랜치 전략

Git Flow 기반 전략 사용. 현재 운영 환경이 하나이므로 `develop` 병합 시 운영 환경에 반영하고, `main`은 단계 완료 시점의 기록으로 관리. 상세 근거는 [D-007](decisions/D-007-branch-strategy.md) 참조.

### 브랜치 구조

| **브랜치** | **역할** | **병합 시 동작** |
| --- | --- | --- |
| `main` | 단계 완료 후 검증된 최종본 보관 | 배포 없음. 릴리스 태그 생성 |
| `develop` | 기능 통합 및 운영 반영 | `terraform apply`, Argo CD 동기화 |
| `feature/기능명` | 개별 기능 개발 | PR에서 `fmt`·`validate`·`plan` 검증 |

- 브랜치 이름 형식 `feature/기능명-세부기능명`
- 기능명과 세부기능명은 하이픈(`-`)으로 연결
- 예시 `feature/foundation-network`, `feature/runtime-rds`

### 병합 흐름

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

### `main` 병합 규칙

- 단계(마일스톤) 완료 후 `develop` → `main` PR 생성
- 백엔드·프론트 저장소와 같은 시점에 진행해 버전 일치
- 병합 후 태그 생성. 형식 `v<주>.<부>` 예시 `v1.0`, 태그 설명에 단계 이름 기재
- `main` 직접 커밋 금지

### 브랜치 보호

| 브랜치 | 규칙 |
| --- | --- |
| `develop` | PR 필수, CI(plan) 통과 필수, 승인 1명 이상. 병합 즉시 운영 반영되므로 가장 엄격하게 관리 |
| `main` | PR 필수, `develop`에서 오는 PR만 허용 |

**참고** 개발 환경 추가 시 `develop` → 개발 환경, `main` → 운영 환경으로 전환 예정. [확장 계획](expansion/README.md) 참조

## 풀 리퀘스트(PR)

### 생성 및 병합

1. 작업 완료 후 `develop`을 대상으로 PR 생성
2. PR 제목은 커밋 메시지와 동일한 형식 사용
3. PR 본문에 작업 내용, 변경 사항, 검증 결과 작성
4. Terraform 변경 시 `plan` 결과 요약 필수 (생성·변경·삭제 개수, 삭제·교체 리소스 이름)
5. 승인 1명 이상 확보 후 병합
6. 병합 후 사용이 끝난 기능 브랜치 삭제

### PR 제목 예시

```text
feat: foundation 네트워크 구성
add: runtime RDS 최종 스냅샷 설정
docs: Redis 운영 방식 결정 기록
```

## Terraform

### 레이어

| 레이어 | 대상 | state key |
| --- | --- | --- |
| `bootstrap` | 원격 상태 버킷 | 로컬 (커밋 금지) |
| `foundation` | 장수명 리소스, 데이터 보존 대상 | `prod/foundation/terraform.tfstate` |
| `runtime` | 고비용, 종료·재생성 대상 | `prod/runtime/terraform.tfstate` |
| `frontend` | 프론트 배포 리소스 | `prod/frontend/terraform.tfstate` |

- 의존 방향 `bootstrap` → `foundation` → `runtime` → `frontend`. 역방향 참조 금지
- 다른 레이어 값은 `terraform_remote_state`로 읽기 전용 참조
- 원격 상태 잠금은 S3 네이티브 잠금(`use_lockfile = true`) 사용. Terraform 1.10 이상
- 데이터를 보관하는 리소스(S3 콘텐츠, Secrets Manager, ECR)는 `foundation`에 배치

### 파일 구성

- 레이어 안은 모듈 대신 관심사별 파일로 분리. 예시 `network.tf`, `rds.tf`
- 공통 파일 `backend.tf`, `versions.tf`, `variables.tf`, `outputs.tf`는 모든 레이어에 유지
- `modules/`는 같은 코드가 3회 이상 반복될 때 도입

### 이름과 태그

- 리소스 이름 `awsome-${var.env}-<리소스>` 예시 `awsome-prod-rds`
- S3 버킷 이름 `awsome-${var.env}-<용도>-<계정ID>` 예시 `awsome-prod-frontend-<계정ID>`. 버킷 이름은 전역 유일하므로 계정 ID 추가
- 예외: 상태 버킷은 `awsome-tfstate-<계정ID>`. 모든 환경이 공유하고 환경은 state key(`prod/...`)로 구분
- 환경 이름은 변수(`var.env`)로 전달. 하드코딩 금지
- 공통 태그 `Project = "awsome"`, `Environment = var.env`, `ManagedBy = "terraform"`, `Layer = "<레이어>"`
- 공급자 `default_tags`로 일괄 적용

### 금지 사항

- `*.tfstate`, `*.tfplan`, 비밀값이 든 `*.tfvars` 커밋 금지
- 콘솔에서 Terraform 관리 리소스 직접 수정 금지
- `terraform force-unlock`은 다른 실행이 없는 것을 확인한 경우에만 사용

## GitOps

- 클러스터 안 리소스는 `gitops/`에 선언하고 Argo CD가 `develop` 브랜치 기준으로 동기화
- 하나의 리소스는 하나의 도구만 관리. 예시 ALB는 Ingress(AWS Load Balancer Controller)가 생성하고 Terraform에서 생성하지 않음
- 이미지 태그는 커밋 해시 사용. `latest` 금지
- 비밀값은 Git에 저장하지 않음. Secrets Manager → External Secrets로 주입
- 계정 ID가 든 값(이미지 주소, 버킷 이름)과 리소스 ID도 Git에 저장하지 않음. 설치 스크립트가 클러스터의 루트 앱에 저장
- 클러스터에서 `kubectl edit`·`kubectl apply`로 직접 수정 금지. Argo CD가 Git 상태로 되돌림

## 문서

- 의사결정은 `docs/decisions/`에 1건 1파일로 기록
- 다른 저장소 작업이 필요한 사항은 `docs/handoff/<저장소>/`에 기록
- 코드 변경과 관련 문서 변경은 같은 PR에 포함

### 도식

구조, 흐름, 결정 과정은 mermaid로 작성하고 아래 기준을 항상 적용

| 항목 | 기준 |
| --- | --- |
| 가독성 | `%%{init}%%`로 상자 간격, 여백, 글자 크기 지정. 상자는 굵은 제목과 짧은 설명 2줄 이내 |
| 색상 구분 | 역할별 `classDef` 사용. 같은 문서 안에서 같은 색은 같은 의미 |
| 영역 구분 | 저장소, 클러스터 등 경계는 옅은 배경의 `subgraph`로 묶음 |
| 선 구분 | 핵심 흐름은 굵은 선(`==>`), 보조 흐름은 점선(`-.->`) |
| 범례 | 도식 바로 아래에 색과 선의 의미 표기 |
| 확대·축소·이동 | GitHub이 제공하는 도식 버튼 사용. 도식 위에 마우스를 올리면 확대, 축소, 이동, 전체 화면 표시 |

| 역할 | 배경 | 테두리 | 글자 |
| --- | --- | --- | --- |
| 사용자, CloudFront, CI | `#E6F1FB` | `#185FA5` | `#0C447C` |
| 실행, 네트워크 | `#E1F5EE` | `#0F6E56` | `#085041` |
| 처리, Terraform | `#EEEDFE` | `#534AB7` | `#3C3489` |
| 데이터, 저장소 | `#FAEEDA` | `#854F0B` | `#633806` |
| 비밀값, 보안 | `#FBEAF0` | `#993556` | `#72243E` |
| 외부 서비스 | `#EFEFEF` | `#5E5E5E` | `#2C2C2C` |
| 실패, 차단 | `#FCEBEB` | `#A32D2D` | `#791F1F` |
