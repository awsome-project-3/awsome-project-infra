# 5단계. runtime: EKS와 RDS

| 단계 | 브랜치 | 상태 | 작업일 | 관련 결정 |
| --- | --- | --- | --- | --- |
| 5 | `feature/runtime-eks-rds` | 🟢 완료 | 2026-12-23 | [D-004](../decisions/D-004-db-migration.md), [D-006](../decisions/D-006-network.md), [D-008](../decisions/D-008-repository-structure.md), [D-011](../decisions/D-011-domain-and-origin-protection.md) |

## 1. 목표

- API, Argo CD, Prometheus·Grafana를 실행할 EKS 클러스터 구성
- 로컬 기준 DB와 같은 버전의 비공개 RDS 구성
- 파드마다 필요한 AWS 권한만 부여

## 2. 설계

| 항목 | 설정 | 이유 | 리소스 수 |
| --- | --- | --- | --- |
| EKS 클러스터 | 1.37, 관리 주소는 지정한 IP만 허용 | 현재 기본 버전, 2027-12까지 표준 지원 | 3 |
| 노드 | `t3.large` 2대(최대 3대), 앱 서브넷 | 모니터링까지 포함한 파드 수와 메모리 | 6 |
| 필수 애드온 | vpc-cni, kube-proxy, coredns, pod-identity-agent, ebs-csi | ebs-csi는 Redis·Prometheus 디스크에 필요 | 5 |
| RDS | PostgreSQL 17.12, `db.t4g.micro`, gp3 20GB, Single-AZ | 로컬과 같은 버전, 현재 데이터 15MB | 2 |
| 보안 그룹 | ALB, RDS, RAG Lambda와 규칙 7개 | 필요한 경로만 허용 | 10 |
| 파드 권한 | API, ALB 컨트롤러, External Secrets, EBS CSI 역할 분리 | 최소 권한 | 11 |
| **합계** | | | **37** |

### 노드 크기 비교

| 항목 | `t3.medium` 2대 | ✅ `t3.large` 2대 |
| --- | --- | --- |
| 최대 파드 수 | 34개 | 70개 |
| 메모리 합계 | 8GB | 16GB |
| 하루 비용 | 약 2.5달러 | 약 5.0달러 |
| 판단 | 모니터링까지 올리면 부족 | 여유 있음 |

### 비용 (서울 리전, 켜둔 동안)

| 항목 | 하루 |
| --- | --- |
| EKS 관리비 | 약 2.4달러 |
| 노드 2대 | 약 5.0달러 |
| RDS와 디스크 | 약 0.9달러 |
| **합계** | **약 8.3달러** |

- 4단계 NAT 포함 하루 약 10달러. 월 예산 75달러를 약 일주일에 초과
- 발표 후 `runtime` 종료, NAT 끄기 전제

### 설계·계획과 달라진 점

| 항목 | 이전 | 변경 | 이유 | 영향 |
| --- | --- | --- | --- | --- |
| ALB 컨트롤러 권한 | 공식 정책(v3.8.0) 그대로 사용 | 변경 대상을 `awsome-prod-*` ALB로 제한, 보안 그룹·WAF 변경 권한 제외 | 공식 정책은 같은 계정의 타 프로젝트 로드밸런서까지 변경 가능 | 6단계 Ingress에 ALB 이름 `awsome-prod-alb`와 Terraform이 만든 보안 그룹 지정 필수 |
| CloudWatch 알람 | 5단계 `observability.tf` | 9단계로 이동 | 관리자 시스템 상태 화면과 같은 기준값으로 함께 구성 | 9단계 전까지 AWS 자동 알람 없음 |
| 디스크 애드온 | 필수 애드온에 없음 | `ebs-csi` 추가 | Redis·Prometheus 디스크 생성에 필요 | 파드용 역할 1개 추가 |
| 종료 설정 | `lifecycle.tf` 별도 파일 | `rds.tf`에 포함 | 설정 대상이 RDS 하나 | 없음 |
| 디스크 애드온 권한 | `AmazonEBSCSIDriverPolicy` | `AmazonEBSCSIDriverPolicyV2` | AWS가 해당 애드온에 권장하는 정책 | 없음 |

## 3. 구현

| 파일 | 내용 |
| --- | --- |
| `eks.tf` | 클러스터, 노드 그룹, 노드 설정, 애드온 5개 |
| `rds.tf` | 서브넷 그룹, RDS, 백업과 종료 시 최종 스냅샷 |
| `security_groups.tf` | ALB, RDS, RAG Lambda 접근 규칙 |
| `pod_identity.tf` | 파드용 역할 4개와 서비스 계정 연결 |
| `providers.tf` | `foundation` 출력값 참조 |
| `terraform.example.tfvars` | 관리 접속 IP 입력 예시. 실제 값은 `terraform.tfvars`(Git 제외) |

### 서비스 계정 연결

6단계 GitOps 설정의 이름이 아래와 같아야 권한 적용

| 파드 | 네임스페이스 | 서비스 계정 |
| --- | --- | --- |
| API | `awsome` | `api` |
| ALB 컨트롤러 | `kube-system` | `aws-load-balancer-controller` |
| External Secrets | `external-secrets` | `external-secrets` |

## 4. 보안

| 항목 | 적용 내용 |
| --- | --- |
| EKS 관리 주소 | 지정한 IP만 접속, 전체 공개 값은 입력 단계에서 거부 |
| 노드 | 프라이빗 서브넷, 디스크 암호화, 파드가 노드의 AWS 권한을 가져가지 못하게 차단 |
| ALB | CloudFront IP에서 오는 요청만 허용 |
| RDS | 외부 접속 불가, EKS와 RAG Lambda만 허용, 저장 암호화, 삭제 방지 |
| DB 비밀번호 | 관리자 비밀번호는 RDS가 생성·교체, 앱은 별도 계정 사용. Terraform state에 미저장 |
| API 권한 | 콘텐츠 버킷 `raw/`, Titan 모델, 지표 읽기만 허용 |
| ALB 컨트롤러 권한 | 공식 정책(v3.8.0)에서 보안 그룹·WAF 변경 권한 제외, 변경 대상은 `awsome-prod-*` ALB로 제한 |

- 남은 위험: 관리 접속 IP가 바뀌면 `terraform.tfvars` 수정 후 apply 필요
- 적용하지 않은 것: EKS 관리 로그 수집 (로그 비용 발생)

## 5. 실행 절차

```powershell
# terraform/runtime 폴더에서 실행
# terraform.example.tfvars를 terraform.tfvars로 복사하고 접속할 공인 IP 입력
$bucket = terraform "-chdir=../bootstrap" output -raw state_bucket_name
terraform init "-backend-config=bucket=$bucket"
terraform plan "-out=tfplan"
terraform apply tfplan
aws eks update-kubeconfig --name awsome-prod-eks --region ap-northeast-2
kubectl get nodes
```

## 6. 결과

| 확인 | 결과 |
| --- | --- |
| `fmt`, `validate` | 통과 |
| `plan` | 생성 37, 변경 0, 삭제 0. 설계와 일치 |
| EKS 1.37용 애드온 5개, 노드 이미지 | 제공 확인 |
| `apply` | 생성 37, 변경 0, 삭제 0 |
| 재실행 `plan` | 변경 없음 |

### 동작·권한 테스트

임시 파드를 실행해 확인 후 파드와 디스크 삭제

| 구분 | 확인 | 기대 | 결과 |
| --- | --- | --- | --- |
| 노드 | 2대 상태 | 준비 | `Ready` |
| 애드온 | 파드 12개 | 실행 | 모두 `Running` |
| 디스크 | gp3 디스크 자동 생성, 쓰기 | 성공 | 성공 |
| 외부 통신 | 파드 → OpenAI, AWS 문서 | 연결 | 연결 |
| 노드 권한 보호 | 파드 → 노드 정보 주소 | 차단 | 차단 |
| RDS | 파드에서 접속 | 허용 | 접속 가능 |
| RDS | 관리자 PC에서 접속 | 차단 | 차단 |
| API 권한 | `raw/` 목록, Titan 호출, 지표 조회 | 허용 | 허용 |
| API 권한 | `raw/` 밖 목록·업로드, 전체 버킷 목록, 비밀값 읽기 | 거부 | `AccessDenied` |
| ALB 컨트롤러 권한 | `awsome-prod-alb` 리스너 생성·삭제 | 허용 | `allowed` |
| ALB 컨트롤러 권한 | 다른 ALB 삭제, 보안 그룹 변경 | 거부 | `implicitDeny` |
| 보안 그룹 | ALB 인바운드 | CloudFront 목록만 | IP 직접 허용 없음 |

- ALB 컨트롤러 권한은 IAM 정책 시뮬레이터로 확인. 실제 ALB 생성은 6단계에서 확인

### DB 이전 (2026-12-23)

로컬 기준 DB의 덤프를 클러스터의 임시 파드에서 RDS로 복원. 완료 후 파드, 임시 비밀값, 복사한 덤프 삭제

| 단계 | 내용 |
| --- | --- |
| 1 | 로컬 DB를 읽기 전용으로 덤프 (`pg_dump` 17.12). 파일은 Git 제외 위치에 보관 |
| 2 | RDS가 비어 있는지 확인, 관리자 계정으로 앱 전용 계정 `awsome_app`과 `vector` 확장 생성 |
| 3 | 앱 계정으로 복원. 오류가 있으면 전체 취소되도록 한 번의 트랜잭션으로 실행 |
| 4 | 로컬과 비교 후 접속 주소를 Secrets Manager `awsome-prod-db-url`에 저장. 비밀번호는 무작위 생성, 화면 미출력 |

| 확인 | 결과 |
| --- | --- |
| 테이블 50개의 행 수와 내용 | 로컬과 모두 일치 |
| 자동 증가 값 34개 | 로컬과 모두 일치 |
| 제약 조건, 인덱스 | 외래 키 74, 고유 16, 값 제한 11, 인덱스 73. 로컬과 일치 |
| pgvector | 0.8.6, 로컬과 동일. 벡터 검색 동작 |
| 마이그레이션 버전 | `0005`. `0006`, `0007`은 첫 배포 때 적용 |
| 앱 계정 권한 | 마이그레이션 실행 가능, 관리자 권한 없음 |
| 암호화하지 않은 접속 | 거부 |
| 저장한 접속 주소로 접속 | 성공 |

- 남은 작업: 옮긴 계정 4개는 테스트용이므로 API를 외부에 연결하기 전 비밀번호 변경

## 7. 이슈와 해결

| 이슈 | 원인 | 해결 |
| --- | --- | --- |
| 로컬에서 백엔드 이미지 빌드 실패, Docker 재시작 | PC 디스크 여유 3GB로 부족 | 이미지 빌드 확인을 백엔드 CI로 이동 |

## 8. 다음 단계

- 6단계: Argo CD, ALB 컨트롤러, External Secrets, Redis, API 배포
