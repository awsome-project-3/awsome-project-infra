# D-002 Terraform 상태 레이어 분리와 잠금

| 상태 | 결정일 | 분류 | 영향 저장소 | 관련 결정 |
| --- | --- | --- | --- | --- |
| 🟢 결정 | 2026-12-22 | 인프라 코드 | 인프라 | D-008 |

**한눈에 보기**

| 구분 | 내용 |
| --- | --- |
| **결정** | 4개 레이어(`bootstrap`·`foundation`·`runtime`·`frontend`), 레이어별 S3 원격 상태, S3 네이티브 잠금 |
| **이유** | 고비용 리소스만 종료·재생성해도 기반 리소스가 안전 |

## 1. 배경

- 비용 절감을 위해 EKS·RDS 등 고비용 리소스의 종료·재생성 필요
- 종료 시에도 VPC, ECR, OIDC, 데이터 리소스 보존 필요

## 2. 선택지 비교

**상태 구성**

| 항목 | 단일 상태 | ✅ 레이어별 상태 |
| --- | --- | --- |
| 구성 난이도 | 낮음 | 중간 |
| 일부만 종료 | 불가 | 가능 (`runtime`만) |
| 실수 영향 범위 | 전체 | 해당 레이어 |
| plan 검토 범위 | 전체 | 해당 레이어 |

**잠금 방식**

| 항목 | DynamoDB 잠금 | ✅ S3 네이티브 잠금 |
| --- | --- | --- |
| 추가 리소스 | DynamoDB 테이블 | 없음 |
| 요구 버전 | 제한 없음 | Terraform 1.10 이상 |
| 설정 | `dynamodb_table` | `use_lockfile = true` |
| 동작 | 테이블에 잠금 행 기록 | 상태 버킷에 `.tflock` 파일 조건부 생성 |

## 3. 결정 근거

1. 레이어 분리로 `runtime` 삭제 시 `foundation` 영향 없음 (Blast Radius 최소화)
2. 레이어별 `plan` 범위 축소로 검토 부담 감소
3. S3 네이티브 잠금으로 관리 리소스 1개 감소
4. 재사용 대상이 없어 모듈화는 보류 (YAGNI)

## 4. 영향

- **인프라**
  - [ ] `bootstrap`에 상태 버킷 생성 (버전 관리·암호화·퍼블릭 차단)
  - [ ] 각 레이어 `backend.tf`에 `use_lockfile = true`
  - [ ] `versions.tf`에 `required_version = ">= 1.10"`
- **백엔드**: 해당 없음
- **프론트**: 해당 없음

## 5. 전환 조건

- 개발 환경 추가 시 상태 경로를 환경별로 분리 (`<env>/<레이어>`)
- 같은 코드 3회 이상 반복 시 `modules/` 도입

## 6. 참고

### 6-1. 레이어 구성 상세

| 레이어 | 대상 | 변경 빈도 | 상태 |
| --- | --- | --- | --- |
| `bootstrap` | 원격 상태 버킷 | 거의 없음 | 로컬 (커밋 금지) |
| `foundation` | 네트워크, ECR, 콘텐츠 S3, Secrets Manager, OIDC | 낮음 | `prod/foundation` |
| `runtime` | EKS, RDS, Lambda, 보안 그룹, 파드 권한 | 높음 | `prod/runtime` |
| `frontend` | 프론트 S3, CloudFront, 배포 역할 | 중간 | `prod/frontend` |

- 의존 방향 `bootstrap` → `foundation` → `runtime` → `frontend`
- 값 전달 `terraform_remote_state` (읽기 전용)
- `force-unlock`은 다른 실행 부재 확인 후에만 사용

