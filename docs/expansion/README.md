# 확장 계획

현재 구현하지 않은 확장 방안과 전환 방법. 구현 시 해당 결정 문서 갱신.

| 항목 | 현재 | 확장 | 전환 조건 | 관련 결정 |
| --- | --- | --- | --- | --- |
| [NAT Gateway](#nat-gateway-2개) | 1개 | AZ별 2개 | 외부 API 중단이 서비스 장애로 이어질 때 | D-006 |
| [RDS](#rds-multi-az) | Single-AZ | Multi-AZ | 실사용자 발생, DB 공백 허용 불가 | D-006 |
| [Redis](#redis-elasticache) | 클러스터 내부 StatefulSet | ElastiCache | Redis 공백이 서비스 장애로 이어질 때 | D-009 |
| [MCP](mcp-isolation.md) | API 파드 내부 | 사이드카 → 별도 파드 | 백엔드 개선 후에도 병목 지속 | D-010 |
| [도메인·HTTPS](#도메인과-acm) | CloudFront 기본 주소 | 도메인 + ACM | 서비스 공개, 브랜드 주소 필요 | D-011 |
| [개발 환경](#개발-환경-추가) | prod 1개 | dev + prod | 운영 중 실험 위험, 인원 증가 | D-001, D-007 |
| [알림과 추적](#알림과-추적) | Prometheus·Grafana만 구성 | n8n 알림, OTel 추적, `vision_alerts` 테이블 | 장애·자리 비움 알림을 자동으로 받아야 할 때 | D-008 |
| [로그 버킷](#로그-버킷) | 없음 | 접속 기록 전용 S3 버킷 | ALB·CloudFront 접속 기록을 보관하거나 분석해야 할 때 | D-008 |
| [이미지 취약점](#이미지-취약점-조치) | 업로드 시 자동 검사 | 기본 이미지 업데이트, 재빌드 | 발표 후 조치. 실사용자 공개 전 필수 | D-008 |
| [Terraform 모듈](#terraform-모듈화) | 관심사별 파일 | `modules/` | 같은 코드 3회 이상 반복 | D-008 |

## NAT Gateway 2개
- `foundation` 변수 `single_nat_gateway = false` (코드 반영 완료)
- AZ-b 퍼블릭 서브넷에 NAT 추가, AZ-b 프라이빗 앱 라우트 테이블을 NAT B로 변경
- 무중단 전환 가능

## RDS Multi-AZ
- `runtime` 변수 `rds_multi_az = true`
- AWS가 다른 AZ 데이터 서브넷에 대기 인스턴스 생성, 동기 복제
- 대기 인스턴스는 평소 접속 불가. 장애 시 1~2분 내 승격, 엔드포인트 유지
- 전환 중 성능 저하 가능 → 점검 시간에 적용
- 비용 약 2배

## Redis ElastiCache
- `terraform/runtime/redis.tf` 추가, 데이터 서브넷 배치, 보안 그룹으로 API 파드만 허용
- 백엔드 `AUTH_REDIS_URL` 값 교체
- `gitops/apps/redis` 제거

## 도메인과 ACM
- 도메인 구매, `foundation/dns.tf`에 Route 53 호스팅 영역
- ACM 2장
  - 사용자 도메인용: `us-east-1` 발급, CloudFront 연결
  - ALB 오리진 도메인용: `ap-northeast-2` 발급, ALB 리스너 연결
- CloudFront → ALB 오리진 프로토콜 HTTPS 전환
- 오리진 보호 2종은 유지

## 개발 환경 추가
- 후보
  1. 같은 코드 + 환경별 변수 파일: 가장 단순
  2. `terraform/envs/<env>/<레이어>` + `modules/` 추출
  3. AWS 계정 분리 (AWS Organizations): 현업 표준, 현 단계에서 과함
- 비용 절감안: VPC·EKS 공유, 네임스페이스로 환경 분리
- 브랜치: `develop` → 개발 환경, `main` → 운영 환경

## 알림과 추적
- n8n: `gitops/monitoring`에 추가, Prometheus·CloudWatch 알람을 Slack·이메일로 전달
- 자리 비움 알림: `vision_alerts` 테이블을 Alembic 리비전으로 추가 후 `vision_events`와 연결. 현재 DB와 백엔드 코드에 없음
- OTel Collector: AI 튜터 응답 구간별 시간 수집. 백엔드 계측 코드 필요

## 로그 버킷
- `foundation/s3_logs.tf`에 비공개 버킷 추가, 보관 기간이 지나면 자동 삭제
- ALB 접속 기록: Ingress 설정에서 버킷 지정. CloudFront 접속 기록: `frontend/cloudfront.tf`에서 지정
- 관리자 작업 기록(`audit_logs`)은 RDS 테이블로 저장, 로그 버킷과 무관

## 이미지 취약점 조치

- ECR이 이미지 업로드 시 OS 패키지를 공개 취약점 목록(CVE)과 자동 비교 (`foundation/ecr.tf`의 `scan_on_push`)
- 2026-12-23 첫 업로드에서 기본 이미지의 OS 패키지에 CRITICAL·HIGH 발견
- 발견 위치와 조치 순서: 백엔드 저장소 `.github/docs/deploy/decisions.md`의 "이미지 취약점 조치"

**검사 결과 확인**

```powershell
aws ecr describe-image-scan-findings --repository-name awsome-prod-api --image-id imageTag=<커밋 해시> --query "imageScanFindings.findingSeverityCounts"
```

**이후 자동화 후보**: 기본 이미지 업데이트를 Dependabot으로 알림, CRITICAL 발견 시 배포 중단

## Terraform 모듈화
- 관심사별 파일을 그대로 `modules/<이름>/`로 이동
- 레이어 폴더는 모듈 조합만 담당하는 루트 모듈로 유지
