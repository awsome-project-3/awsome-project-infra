# 관리자 시스템 상태 화면 연동

| 항목 | 내용 |
| --- | --- |
| 상태 | 작성 |
| 대상 | 백엔드 저장소, 프론트 저장소 |
| 관련 결정 | [D-008](../../decisions/D-008-repository-structure.md), [D-010](../../decisions/D-010-llm-mcp-in-process.md) |

## 배경
- 기존 `/admin/monitoring` 화면은 예시 값만 표시. 2026-12-24 실제 값 연동 완료
- 지표는 서비스와 분리된 포트로 제공. 로드밸런서가 연결하지 않아 외부 접근 불가
- 브라우저는 Prometheus·CloudWatch를 직접 호출하지 않고 백엔드 API를 거침. 내부 주소와 AWS 권한 노출 방지

```mermaid
%%{init: {"flowchart": {"curve": "basis", "nodeSpacing": 50, "rankSpacing": 75, "padding": 20, "diagramPadding": 24, "htmlLabels": true}, "themeVariables": {"fontSize": "15px"}}}%%
flowchart LR
  subgraph SRC["지표가 나오는 곳"]
    API["<b>API 파드</b><br/>/metrics"]
    K8S["<b>노드 · 파드</b><br/>CPU · 메모리"]
    AWS["<b>AWS 서비스</b><br/>ALB · RDS · Lambda · Bedrock"]
    DB[("<b>RDS</b><br/>비용 · 하네스 기록")]
  end

  PROM["<b>Prometheus</b><br/>클러스터 지표 수집"]
  CW["<b>CloudWatch</b><br/>AWS 지표 수집"]
  GRAF["<b>Grafana</b><br/>운영자용 그래프"]
  BE["<b>백엔드 모니터링 API</b><br/>관리자 권한 확인"]
  UI["<b>관리자 화면</b><br/>시스템 상태"]

  API --> PROM
  K8S --> PROM
  AWS --> CW
  PROM --> GRAF
  PROM ==> BE
  CW ==> BE
  DB ==> BE
  BE ==> UI

  class API,K8S ops
  class AWS ext
  class DB data
  class PROM,CW,GRAF,BE comp
  class UI edge
  classDef edge fill:#E6F1FB,stroke:#185FA5,color:#0C447C,stroke-width:1.5px
  classDef ops fill:#E1F5EE,stroke:#0F6E56,color:#085041,stroke-width:1.5px
  classDef comp fill:#EEEDFE,stroke:#534AB7,color:#3C3489,stroke-width:1.5px
  classDef data fill:#FAEEDA,stroke:#854F0B,color:#633806,stroke-width:1.5px
  classDef ext fill:#EFEFEF,stroke:#5E5E5E,color:#2C2C2C,stroke-width:1.5px
  style SRC fill:#FAFAFA,stroke:#D5D5D5,color:#2C2C2C
```

**범례** 초록 = 클러스터 · 회색 = AWS 서비스 · 주황 = 데이터 · 보라 = 수집과 처리 · 파랑 = 사용자 화면 · 굵은 선: 관리자 화면에 표시되는 경로

## 요청 사항

### 백엔드
- [x] `/metrics` 추가: 요청 수, 응답 시간, AI 모델·튜터 구간별 시간. `METRICS_PORT` 설정 시에만 제공
- [x] `GET /api/admin/monitoring/overview?range=1h` 추가, 관리자 권한 확인
- [x] 조회 실패한 항목은 예시 값 대신 "값 없음"으로 응답

### 프론트
- [x] `api.ts`를 실제 API 호출로 교체, `mockData.ts` 삭제
- [x] 실제 구성에 맞게 수정: `litellm`·`mcp`는 별도 파드가 아닌 API 파드 내부 실행, 현재 튜터 모델은 OpenAI
- [x] 모든 영역을 실제 값으로 연결. 알림 발송 관련 항목은 제거
- [x] Grafana·CloudWatch 버튼은 백엔드 중계로 연결 ([D-015](../../decisions/D-015-grafana-access.md))

## 연동 범위

| 화면 영역 | 출처 |
| --- | --- |
| EKS 워크로드, 노드 CPU·메모리, 배포 버전, Argo CD | Prometheus |
| API 요청·지연, LLM 지연, 튜터 응답 구간 | Prometheus (API 지표) |
| 최근 사용자 질문 50개 (작성자 제외) | DB `tutor_messages` |
| 가용성, 5xx 오류율, ALB, RDS, Lambda, Bedrock | CloudWatch |
| LLM 비용과 호출 수, 하네스 차단·오탐, 마이그레이션 버전 | RDS |
| Redis 메모리, 적중률 | Redis |
| 알람, 알람 이력 | Prometheus, CloudWatch |

| 화면 변경 | 이유 |
| --- | --- |
| 가용성 30일 → 24시간 | 30일치 기록 없음 |
| 비용 원 → 달러 | 저장된 값이 달러. 환율 기준 없음 |
| 알림 채널, 알림 이력 → 알람 이력 | 알림 발송은 확장 |
| 튜터 구간 p95 → 평균 | 구간별 시간의 합이 전체와 일치 |

## 인프라 측 준비 사항
- Prometheus, Grafana 설치 (`gitops/monitoring`)
- API 파드에 CloudWatch 읽기 전용 권한
- 백엔드에 Prometheus 내부 주소 전달
