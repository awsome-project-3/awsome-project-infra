# AWSome Infra

AWSome은 AWS를 공부하는 학습자가 AI 튜터에게 궁금한 점을 질문하고, 모의시험으로 실력을 점검할 수 있는 LMS 기반 학습 서비스입니다.

이 저장소는 AWSome의 AWS 리소스(Terraform)와 Kubernetes 배포 설정(GitOps)을 관리합니다.

### 프로젝트 기간

`2026-12-18` ~ `2026-12-24`

## Tech Stack

### Cloud

![AWS](https://img.shields.io/badge/AWS-232F3E?style=for-the-badge&logo=amazonwebservices&logoColor=white)
![Amazon EKS](https://img.shields.io/badge/Amazon%20EKS-FF9900?style=for-the-badge&logo=amazoneks&logoColor=white)
![Amazon RDS](https://img.shields.io/badge/Amazon%20RDS-527FFF?style=for-the-badge&logo=amazonrds&logoColor=white)
![Amazon S3](https://img.shields.io/badge/Amazon%20S3-569A31?style=for-the-badge&logo=amazons3&logoColor=white)
![Amazon CloudFront](https://img.shields.io/badge/Amazon%20CloudFront-8C4FFF?style=for-the-badge)
![AWS Lambda](https://img.shields.io/badge/AWS%20Lambda-FF9900?style=for-the-badge&logo=awslambda&logoColor=white)

### Infrastructure as Code

![Terraform](https://img.shields.io/badge/Terraform-844FBA?style=for-the-badge&logo=terraform&logoColor=white)

### Container & GitOps

![Kubernetes](https://img.shields.io/badge/Kubernetes-326CE5?style=for-the-badge&logo=kubernetes&logoColor=white)
![Helm](https://img.shields.io/badge/Helm-0F1689?style=for-the-badge&logo=helm&logoColor=white)
![Argo CD](https://img.shields.io/badge/Argo%20CD-EF7B4D?style=for-the-badge&logo=argo&logoColor=white)

### Data & Cache

![PostgreSQL](https://img.shields.io/badge/PostgreSQL-4169E1?style=for-the-badge&logo=postgresql&logoColor=white)
![pgvector](https://img.shields.io/badge/pgvector-475569?style=for-the-badge)
![Redis](https://img.shields.io/badge/Redis-DC382D?style=for-the-badge&logo=redis&logoColor=white)

### Security

![AWS Secrets Manager](https://img.shields.io/badge/Secrets%20Manager-DD344C?style=for-the-badge)
![External Secrets](https://img.shields.io/badge/External%20Secrets-475569?style=for-the-badge)
![GitHub OIDC](https://img.shields.io/badge/GitHub%20OIDC-181717?style=for-the-badge&logo=github&logoColor=white)

### AI

![Amazon Bedrock](https://img.shields.io/badge/Amazon%20Bedrock-A95200?style=for-the-badge)

### CI/CD

![GitHub Actions](https://img.shields.io/badge/GitHub%20Actions-0868CD?style=for-the-badge&logo=githubactions&logoColor=white)
![Amazon ECR](https://img.shields.io/badge/Amazon%20ECR-B45309?style=for-the-badge)

### Observability (관측 단계)

![OpenTelemetry](https://img.shields.io/badge/OpenTelemetry-3B51A0?style=for-the-badge&logo=opentelemetry&logoColor=white)
![Prometheus](https://img.shields.io/badge/Prometheus-E6522C?style=for-the-badge&logo=prometheus&logoColor=white)
![Grafana](https://img.shields.io/badge/Grafana-F46800?style=for-the-badge&logo=grafana&logoColor=white)
![Amazon CloudWatch](https://img.shields.io/badge/Amazon%20CloudWatch-FF4F8B?style=for-the-badge)
![n8n](https://img.shields.io/badge/n8n-EA4B71?style=for-the-badge&logo=n8n&logoColor=white)

## 아키텍처

![AWSome 인프라 아키텍처](docs/images/awsome_infra_architecture.svg)

- 클러스터 밖 AWS 리소스는 Terraform, 클러스터 안 Kubernetes 리소스는 Argo CD
- `develop` 병합 시 운영 반영, `main`은 단계 완료 기록
- 상세: [인프라 구조와 배포 흐름](docs/architecture.md)

## 디렉터리 구조

```text
terraform/
├── bootstrap/     # Terraform 원격 상태 저장소 (최초 1회)
├── foundation/    # 장수명 리소스: VPC·NAT, ECR, 콘텐츠 S3, Secrets Manager, OIDC
├── runtime/       # 종료·재생성 대상: EKS, RDS, RAG Lambda, 보안 그룹, 파드 권한
└── frontend/      # 프론트 S3, CloudFront, 프론트 배포 역할

gitops/
├── argocd/        # Argo CD 설치값, 루트 앱, Application 정의
├── platform/      # ALB 컨트롤러, External Secrets, 디스크 종류
├── apps/
│   ├── api/       # FastAPI Helm 차트 (Ingress, 마이그레이션 Job)
│   └── redis/     # 로그인 보조 데이터, 응시 중 답안 저장소
└── monitoring/    # Prometheus, Grafana

scripts/           # 운영 스크립트 (학습 자료 등록)

docs/              # 컨벤션, 구조, 의사결정, 확장 계획, 전달 사항
```

## 개발 문서

- [인프라 구조와 배포 흐름](docs/architecture.md)
- [구축 작업 목록](docs/build-plan.md)
- [공통 개발 컨벤션](docs/conventions.md)
- [의사결정 기록](docs/decisions/README.md)
- [확장 계획](docs/expansion/README.md)
- [다른 저장소 전달 사항](docs/handoff/README.md)
