# D-009 Redis 운영 방식

| 상태 | 결정일 | 분류 | 영향 저장소 | 관련 결정 |
| --- | --- | --- | --- | --- |
| 🟢 결정 | 2026-12-22 | 데이터 | 인프라, 백엔드 | D-001 |

**한눈에 보기**

| 구분 | 내용 |
| --- | --- |
| **결정** | ElastiCache 대신 클러스터 내부 Redis StatefulSet(1Gi) 운영 |
| **이유** | 저장 데이터가 유실되어도 영향이 작은 보조 데이터이고, 추가 비용이 없음 |

## 1. 배경

- 백엔드 인증(`auth/security_store.py`)의 로그인 시도 횟수 제한, 로그아웃 토큰 차단 목록에 Redis 사용
- API 파드 2개 이상 운영으로 파드 간 상태 공유 필요

## 2. 선택지 비교

| 항목 | ElastiCache | ✅ Redis 파드 |
| --- | --- | --- |
| 운영 주체 | AWS 관리형 | 직접 운영 |
| 비용 | 노드 비용 별도 | 추가 비용 없음 |
| 장애 대응 | 자동 장애 조치, Multi-AZ 복제 | 재시작, 수십 초 공백 |
| 백업·패치 | 자동 | 직접 관리 |
| 관리 위치 | `terraform/runtime` | `gitops/apps/redis` |
| **적합한 경우** | 핵심 데이터, 공백 허용 불가 | 유실 시 재생성 가능한 보조 데이터 |

## 3. 결정 근거

1. 저장 데이터가 1분 단위 카운터와 토큰 차단 목록으로 유실 영향 제한적
2. 장애 시 `SecurityStoreUnavailable`로 로그인이 일시 실패하는 수준
3. 차단 목록 유실 위험은 1Gi 디스크 연결로 보완

## 4. 영향

- **인프라**
  - [ ] `gitops/apps/redis` StatefulSet·Service 작성
- **백엔드**
  - [ ] `AUTH_REDIS_URL`을 내부 Service 주소로 설정
- **프론트**: 해당 없음

## 5. 전환 조건

- Redis 공백이 서비스 장애로 이어지면 ElastiCache로 전환. 백엔드는 `AUTH_REDIS_URL` 값만 교체
- 방법: [확장 계획 · Redis](../expansion/README.md#redis-elasticache)

## 6. 참고

### 6-1. 세부 구성

- `statefulset.yaml`: Redis 1개, gp3 1Gi
- `service.yaml`: 내부 6379, 외부 미노출

