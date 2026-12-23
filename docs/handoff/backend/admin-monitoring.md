# 관리자 시스템 상태 화면 연동

| 항목 | 내용 |
| --- | --- |
| 상태 | 작성 |
| 대상 | 백엔드 저장소, 프론트 저장소 |
| 관련 결정 | [D-008](../../decisions/D-008-repository-structure.md), [D-010](../../decisions/D-010-llm-mcp-in-process.md) |

## 배경
- `/admin/monitoring` 화면은 현재 예시 값(`mockData.ts`)만 표시 (2026-12-23 확인)
- 백엔드에 지표 주소(`/metrics`)와 모니터링 API 없음
- 브라우저는 Prometheus·CloudWatch를 직접 호출하지 않고 백엔드 API를 거침. 내부 주소와 AWS 권한 노출 방지

```mermaid
flowchart LR
  API["API 파드 /metrics"] --> PROM["Prometheus"]
  K8S["노드·파드 상태"] --> PROM
  AWS["ALB · RDS · Lambda · Bedrock"] --> CW["CloudWatch"]
  PROM --> GRAF["Grafana"]
  PROM --> BE["백엔드 모니터링 API"]
  CW --> BE
  DB["RDS<br/>비용 · 하네스 기록"] --> BE
  BE --> UI["관리자 시스템 상태 화면"]
```

## 요청 사항

### 백엔드
- [ ] `/metrics` 추가: 요청 수, 응답 시간, 오류 수. 외부 접근 차단 필요
- [ ] `GET /api/admin/monitoring/overview?range=1h` 추가, 관리자 권한 확인
- [ ] 조회 실패한 항목은 예시 값 대신 "값 없음"으로 응답

### 프론트
- [ ] `api.ts`를 실제 API 호출로 교체, `mockData.ts` 삭제
- [ ] 실제 구성에 맞게 수정: `litellm`·`mcp`는 별도 파드가 아닌 API 파드 내부 실행, 현재 튜터 모델은 OpenAI
- [ ] 연동 전 영역은 숨기거나 "예시"로 표시
- [ ] Grafana 접속 방식 결정 후 `VITE_GRAFANA_URL` 설정

## 연동 범위

| 순서 | 화면 영역 | 출처 |
| --- | --- | --- |
| 1 | EKS 워크로드, 노드 CPU·메모리, API 요청 수·지연·오류율 | Prometheus |
| 1 | ALB, RDS, Lambda, Bedrock 상태 | CloudWatch |
| 2 | LLM 비용, 하네스 차단 | RDS (`cost_daily`, `harness_events`) |
| 2 | Redis, Argo CD 배포 버전 | Prometheus |
| 확장 | 튜터 응답 구간, 알림 이력, 30일 가용성 | OTel, n8n, 장기 보관 지표 |

## 인프라 측 준비 사항
- Prometheus, Grafana 설치 (`gitops/monitoring`)
- API 파드에 CloudWatch 읽기 전용 권한
- 백엔드에 Prometheus 내부 주소 전달
