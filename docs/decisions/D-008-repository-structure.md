# D-008 인프라 저장소 디렉터리 구조

| 상태 | 결정일 | 분류 | 영향 저장소 | 관련 결정 |
| --- | --- | --- | --- | --- |
| 🟢 결정 | 2026-12-22 | 인프라 코드 | 인프라 | D-002, D-009~D-012 |

**한눈에 보기**

| 구분 | 내용 |
| --- | --- |
| **결정** | Terraform 4개 레이어 + GitOps(argocd·platform·apps·monitoring) + docs. 레이어 안은 관심사별 파일 |
| **이유** | 데이터와 컴퓨팅의 수명을 분리하고, 클러스터 안팎의 관리 도구를 분리 |

## 1. 배경

- 설계도(AWS 네트워크·서비스, 빌드·배포, NAT 1개 구성)를 저장소 구조로 옮기는 기준 필요
- 종료·재생성 대상과 보존 대상을 구분해야 함

## 2. 선택지 비교

**리소스 배치**

| 리소스 | 위치 | 근거 |
| --- | --- | --- |
| S3 콘텐츠 버킷 | `foundation` | `runtime` 종료 시 학습 자료 원본 보존 |
| Secrets Manager | `foundation` | 삭제 후 7~30일 동일 이름 재생성 불가 |
| ECR | `foundation` | 재생성 시 배포할 이미지 필요 |
| S3 게이트웨이 엔드포인트 | `foundation` | 네트워크와 같은 수명. 파드·Lambda가 NAT 없이 S3에 접근해 NAT 데이터 처리 요금 절감. 엔드포인트 자체는 무료 |
| RDS | `runtime` | 비용상 종료 대상, 최종 스냅샷으로 보호 |
| RAG Lambda | `runtime` | VPC 안에서 RDS 접근, RDS와 같은 수명 |
| 보안 그룹 | `runtime` | ALB·RDS·Lambda 접근 제어 |
| Bedrock | `runtime` 권한만 | 생성 리소스 없는 관리형 서비스 |
| 관측 스택 | `gitops/monitoring` + `runtime` | 클러스터 안은 GitOps, CloudWatch는 Terraform |

**관리 도구 경계**

| 기준 | Terraform | GitOps |
| --- | --- | --- |
| 위치 | 클러스터 밖 AWS 리소스 | 클러스터 안 Kubernetes 리소스 |
| EKS 구성 요소 | 필수 애드온 (vpc-cni, kube-proxy, coredns, pod-identity-agent, ebs-csi) | 컨트롤러 (ALB 컨트롤러, External Secrets) |
| 판단 질문 | 클러스터가 동작하려면 필요한가 | 클러스터가 뜬 뒤 올리는 앱인가 |

## 3. 결정 근거

1. 데이터 리소스는 삭제 시 복구 불가 또는 제약 → 장수명 레이어 배치
2. 환경 1개로 재사용 대상이 없어 모듈 대신 관심사별 파일 (`network.tf`, `rds.tf` 등)
3. Argo CD는 최초 1회 `helm install` 후 App of Apps로 나머지 관리

## 4. 영향

- **인프라**
  - [ ] README와 디렉터리 구조 반영
  - [ ] 삭제: `gitops/apps/mcp`, `gitops/apps/litellm`, `gitops/cluster`
  - [ ] 추가: `gitops/platform`, `gitops/apps/redis`, `docs/` 하위 구조
- **백엔드**: 해당 없음
- **프론트**: 해당 없음

## 5. 전환 조건

- 개발 환경 추가 시 관심사별 파일을 `modules/`로 이동

## 6. 참고

### 6-1. 이전 안 대비 변경

| 항목 | 이전 | 최종 | 근거 |
| --- | --- | --- | --- |
| `gitops/apps/mcp`, `litellm` | 별도 파드 | 삭제 | [D-010](D-010-llm-mcp-in-process.md) |
| `gitops/apps/redis` | 없음 | 추가 | [D-009](D-009-redis.md) |
| `gitops/cluster` | 클러스터 공통 | `gitops/platform` | 플랫폼 구성 요소 범위 확대 |
| `frontend/acm.tf` | 있음 | 삭제 | [D-011](D-011-domain-and-origin-protection.md) |
| `runtime/security_groups.tf` | 없음 | 추가 | ALB 보호, RDS·Lambda 접근 제어 |
| `foundation/vpc_endpoints.tf` | 없음 | 추가 | Lambda·파드의 S3 접근 |
| ECR | api | api, rag-lambda | [D-012](D-012-rag-lambda-deploy.md) |
| 문서 | `.github/docs/` | `docs/` | 규칙·구조·결정·확장·전달 사항 분리 |

### 6-2. 이력

| 날짜 | 이전 | 변경 | 이유 |
| --- | --- | --- | --- |
| 2026-12-23 | S3 콘텐츠·로그 버킷 | S3 콘텐츠 버킷 | 로그 버킷을 사용하는 리소스 없음. [확장 계획](../expansion/README.md#로그-버킷)으로 이동 |
| 2026-12-23 | 필수 애드온에 디스크 애드온 없음 | `ebs-csi` 추가 | Redis·Prometheus 디스크 생성에 필요 |
