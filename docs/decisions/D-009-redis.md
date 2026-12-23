# D-009 Redis 운영 방식

| 상태 | 결정일 | 분류 | 영향 저장소 | 관련 결정 |
| --- | --- | --- | --- | --- |
| 🟢 결정 | 2026-12-22 | 데이터 | 인프라, 백엔드 | D-001 |

**한눈에 보기**

| 구분 | 내용 |
| --- | --- |
| **결정** | ElastiCache 대신 클러스터 내부 Redis StatefulSet(1Gi) 운영 |
| **이유** | 추가 노드 비용 없음. 응시 중 답안은 디스크 저장(AOF)으로 재시작 시 유실 위험 축소 |

## 1. 배경

- 백엔드 인증(`auth/security_store.py`)의 로그인 시도 횟수 제한, 로그아웃 토큰 차단 목록에 Redis 사용
- 백엔드 모의시험(`exam/answer_store.py`)이 응시 중 답안을 Redis에 저장 (`EXAM_REDIS_URL`)
- API 파드 2개 이상 운영으로 파드 간 상태 공유 필요

## 2. 선택지 비교

| 항목 | ElastiCache | ✅ Redis 파드 |
| --- | --- | --- |
| 운영 주체 | AWS 관리형 | 직접 운영 |
| 비용 | 노드 비용 별도 | 추가 비용 없음 |
| 장애 대응 | 자동 장애 조치, Multi-AZ 복제 | 재시작, 수십 초 공백 |
| 백업·패치 | 자동 | 직접 관리 |
| 관리 위치 | `terraform/runtime` | `gitops/apps/redis` |
| **적합한 경우** | 핵심 데이터, 공백 허용 불가 | 짧은 공백 허용 가능한 데이터 |

## 3. 결정 근거

1. 로그인 카운터와 토큰 차단 목록은 유실 영향 제한적
2. 장애 시 로그인과 모의시험 답안 저장이 일시 실패, Redis 재시작 후 복구
3. 응시 중 답안은 다시 만들 수 없는 데이터 → AOF(`appendfsync everysec`)로 1Gi 디스크에 계속 기록. 비정상 종료 시 최대 약 1초분 유실 가능

## 4. 영향

- **인프라**
  - [ ] `gitops/apps/redis` StatefulSet·Service 작성, AOF 활성화
  - [ ] 파드 재시작 후 데이터 유지 확인
- **백엔드**
  - [ ] `AUTH_REDIS_URL`, `EXAM_REDIS_URL`을 내부 Service 주소로 설정 (DB 번호로 구분)
- **프론트**: 해당 없음

## 5. 전환 조건

- Redis 공백이 서비스 장애로 이어지면 ElastiCache로 전환. 백엔드는 `AUTH_REDIS_URL`, `EXAM_REDIS_URL` 값만 교체
- 방법: [확장 계획 · Redis](../expansion/README.md#redis-elasticache)

## 6. 참고

### 6-1. 세부 구성

- `statefulset.yaml`: Redis 1개, gp3 1Gi, `appendonly yes`, `appendfsync everysec`
- `service.yaml`: 내부 6379, 외부 미노출

### 6-2. 이력

| 날짜 | 이전 | 변경 | 이유 |
| --- | --- | --- | --- |
| 2026-12-23 | 로그인 보조 데이터만 저장 | 모의시험 답안 추가, AOF 활성화 | 백엔드 코드 확인 결과 응시 중 답안도 Redis 사용 |
