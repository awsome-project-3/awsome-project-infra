# 9단계. 모니터링과 관리자 화면 연동

| 단계 | 브랜치 | 상태 | 작업일 | 관련 결정 |
| --- | --- | --- | --- | --- |
| 9 | `feature/gitops-monitoring`, `feature/gitops-api-metrics`, `feature/gitops-grafana-access` | 🟡 진행 중 | 2026-12-24 | [D-008](../decisions/D-008-repository-structure.md), [D-015](../decisions/D-015-grafana-access.md) |

## 1. 목표

- 서비스 상태를 실제 값으로 기록하고 장애 발생과 복구 과정을 그래프로 확인
- 관리자 시스템 상태 화면의 예시 값을 실제 값으로 교체

## 2. 설계

```mermaid
%%{init: {"flowchart": {"curve": "basis", "nodeSpacing": 55, "rankSpacing": 75, "padding": 20, "diagramPadding": 24, "htmlLabels": true}, "themeVariables": {"fontSize": "15px"}}}%%
flowchart LR
  subgraph K["EKS 클러스터"]
    API["<b>API 파드</b><br/>지표 전용 포트"] --> P["<b>Prometheus</b><br/>15초마다 수집 · 7일 보관"]
    N["<b>노드 · 파드 · Argo CD</b>"] --> P
    P --> G["<b>Grafana</b><br/>외부 비공개"]
    P ==> M["<b>모니터링 API</b><br/>관리자 권한 확인"]
  end
  A["<b>ALB · RDS · Lambda · Bedrock</b>"] --> C["<b>CloudWatch</b><br/>지표 · 알람 6개"]
  C ==> M
  D[("<b>RDS · Redis</b><br/>비용 · 차단 기록")] ==> M
  M ==> U["<b>관리자 화면</b><br/>시스템 상태"]
  G -.->|"내 PC에서만 접속"| O["<b>인프라 담당</b>"]

  class U,O edge
  class API,N,A ops
  class P,G,C,M comp
  class D data
  classDef edge fill:#E6F1FB,stroke:#185FA5,color:#0C447C,stroke-width:1.5px
  classDef ops fill:#E1F5EE,stroke:#0F6E56,color:#085041,stroke-width:1.5px
  classDef comp fill:#EEEDFE,stroke:#534AB7,color:#3C3489,stroke-width:1.5px
  classDef data fill:#FAEEDA,stroke:#854F0B,color:#633806,stroke-width:1.5px
  style K fill:#F9F8FF,stroke:#CECBF6,color:#3C3489
```

**범례** 초록 = 지표가 나오는 곳 · 보라 = 수집과 처리 · 주황 = 데이터 · 파랑 = 보는 사람 · 굵은 선: 관리자 화면에 표시되는 경로

### 결정과 이유

| 항목 | 결정 | 이유 |
| --- | --- | --- |
| 설치 | `kube-prometheus-stack` 차트, Argo CD 앱으로 추가 | 노드·파드 지표와 기본 대시보드 포함 |
| 배포 순서 | API 다음 | 모니터링 문제가 서비스 배포를 막지 않음 |
| Grafana 접속 | 외부 비공개, 관리자 로그인 확인 후 백엔드가 읽기 전용으로 중계 ([D-015](../decisions/D-015-grafana-access.md)) | 로그인 화면을 인터넷에 노출하지 않고 운영 사이트에서 확인 |
| Grafana 비밀번호 | 무작위 생성, 클러스터에만 저장 | 저장소와 Terraform에 비밀값 미저장 |
| API 지표 | 서비스와 다른 포트 | 로드밸런서가 연결하지 않아 외부에서 볼 수 없음 |
| 알람 기준 | Prometheus 규칙과 CloudWatch 알람에만 작성, 화면은 읽어서 표시 | 기준값을 한 곳에서 관리 |
| 알림 발송 | 제외 | n8n과 함께 [확장](../expansion/README.md#알림과-추적) |

### 알람

| 출처 | 알람 |
| --- | --- |
| Prometheus | API 전체 중단, API 파드 부족, Redis 중단, 파드 재시작 반복, 노드 메모리, API 응답 지연, AI 모델 응답 지연 |
| CloudWatch | API 5xx 오류, ALB 정상 대상 없음, RDS CPU, RDS 남은 저장 공간, RAG Lambda 오류, RAG Lambda 실행 시간 |

### 비용

- 디스크 10GB와 알람 6개로 월 2달러 미만(대략치). 노드 추가 없음

### 설계와 달라진 점

| 항목 | 설계 | 변경 | 이유 |
| --- | --- | --- | --- |
| API 파드 권한 | 변경 없음 | CloudWatch 알람 조회 권한 추가 (읽기 전용) | 화면에 알람 상태와 발생 이력 표시 |
| Grafana 접속 | 내 PC에서만 | 관리자 로그인으로 운영 사이트에서 보기, CloudWatch 지표 포함 | 운영 환경에서 관리자가 직접 확인해야 함 |
| 알림 이력 | 예시 값 유지 | 최근 24시간 알람 발생·해소 기록 | 발송 기능 없이도 실제 이력 표시 가능 |

## 3. 구현

| 파일 | 내용 |
| --- | --- |
| `gitops/argocd/apps/templates/5-monitoring.yaml` | Argo CD 앱 |
| `gitops/monitoring/values.yaml` | Prometheus, Grafana 설정과 서비스 알람 7개 |
| `gitops/monitoring/dashboards/` | 장애 테스트용 대시보드 |
| `gitops/monitoring/create-grafana-login.ps1` | Grafana 비밀번호 생성 |
| `runtime/observability.tf` | CloudWatch 알람 6개 |
| `runtime/pod_identity.tf` | API 파드에 알람 조회 권한 추가 |
| `gitops/apps/api/` | API 이미지 버전 변경, 지표 포트와 Prometheus 주소 추가 |

## 4. 보안

- Prometheus, Grafana 모두 외부 연결 없음
- 추가한 권한은 조회만 가능. 알람 생성·변경·삭제 불가
- 알람 조회는 이름으로 범위를 좁힐 수 없어 같은 계정의 알람 이름까지 조회 가능. API는 `awsome-prod-` 알람만 사용
- 지표에 질문 내용과 사용자 정보 미포함
- 남은 위험: 클러스터 안의 다른 파드는 Prometheus에 접속 가능

## 5. 실행 절차

1. Grafana 비밀번호 생성 (병합 전 1회)

```powershell
./gitops/monitoring/create-grafana-login.ps1
```

2. `terraform/runtime` apply
3. `develop` 병합 → Argo CD가 자동 설치
4. Grafana 접속: 아래 명령 실행 후 `http://localhost:3000`, 사용자 `admin`

```powershell
kubectl port-forward -n monitoring svc/grafana 3000:80
```

5. 백엔드 병합 후 API 이미지 버전, `METRICS_PORT`, `PROMETHEUS_URL` 설정 추가
6. 프론트 병합. 백엔드가 배포된 뒤 진행

## 6. 결과

| 확인 | 결과 |
| --- | --- |
| `fmt`, `validate` | 통과 |
| `plan` | 생성 6, 변경 1, 삭제 0 |
| 차트 렌더링, 클러스터 모의 적용 | 61개 통과 |
| 백엔드 테스트 | 모니터링 테스트 13개 포함 전체 통과 |
| 프론트 | 타입 검사, lint, 빌드 통과. 정상·지표 조회 실패 화면 확인 |
| `apply` | 생성 6, 변경 1, 삭제 0 |
| 재실행 `plan` | 변경 없음 |
| Grafana 비밀번호 | 생성 완료. 다시 실행하면 기존 값 유지 |
| Prometheus, Grafana 설치 | 병합 후 자동 설치. 파드 6개, 수집 대상 20개 정상 |
| 서비스 알람 7개 | 정상 동작, 발생 0건 |
| Grafana | 로그인과 대시보드 정상. 비밀번호 없이 접속 시 401 |
| 외부 공개 | 모든 서비스가 클러스터 내부 전용 |
| 백엔드 조회식 | 실제 Prometheus에서 모두 실행 확인 |
| 새 API 배포 | 중단 없이 교체. 교체 중 요청 40번 모두 정상 응답 |
| API 지표 수집 | API 2대 수집, 외부에서 지표 접근 불가 |
| 시스템 상태 API | 1.1초에 응답, 모든 영역 실제 값 확인 |
| 관리자 화면 | 운영 사이트에서 실제 값 표시 확인 |
| Grafana 지표 읽기 권한 `apply` | 생성 3, 변경 0, 삭제 0. 재실행 `plan` 변경 없음 |
| Grafana 권한 범위 | 지표 조회만 허용. 로그, S3, 비밀값, 알람 변경은 거부 |
| Grafana 중계 | 관리자만 조회 가능, 로그인·관리·수정 차단 확인 |
| CloudWatch 그래프 | 그래프 9개의 모든 조회 성공, ALB·RDS·Lambda·Bedrock 값 확인 |
| 감사 로그, 시스템 상태, Grafana 버튼 | 운영 사이트에서 동작 확인 |
| 장애 테스트 | 4가지 진행, 모두 정상 복구 ([결과](#장애-테스트-2026-12-24)) |

### 장애 테스트 (2026-12-24)

파드를 유예 시간 없이 강제 종료. 사이트에 0.5초마다 요청을 보내 실패 횟수 측정

| 테스트 | 복구 | 종료 후 요청 실패 | 확인한 것 |
| --- | --- | --- | --- |
| API 1대 종료 | 34초 후 다시 2대 | 117번 중 2번 (0.5초) | 나머지 1대가 요청 처리, 새 파드 자동 생성 |
| Redis 종료 | 1.6초 중단 | 측정 요청이 Redis를 사용하지 않아 영향 없음 | 종료 전에 저장한 값 유지 |
| API 2대 동시 종료 | 19초 후 다시 2대 | 89번 중 35번 (약 17초) | 관리자 화면은 마지막 값과 오류 안내 표시 후 자동 복귀 |
| 새 파드를 배치할 서버 없음 | 배치를 막은 2분 39초 동안 1대로 운영, 해제 후 15초 만에 2대 | 376번 중 2번 (약 1초) | `API 파드 부족` 알람 발생, 관리자 화면 배너 표시. 스스로 복구되지 않는 장애는 알람으로 감지 |

- 응시 중인 모의시험이 없는 것을 확인하고 진행. DB 데이터 변경 없음
- 2대 동시 종료가 더 빨리 복구된 원인은 미확인. 각 1회 측정이라 시간은 참고값

**알람 반응**

| 알람 | 결과 | 원인 |
| --- | --- | --- |
| Prometheus `API 전체 중단` | 발생 후 자동 해소 | 정상 |
| 관리자 화면 알람 이력 | 표시되지 않음 | 이력을 1분 간격으로 조회해 1분보다 짧은 발생을 놓침 |
| CloudWatch `API 5xx 오류` | 발생하지 않음 | API가 응답한 5xx만 집계. 전체 중단 때는 ALB가 직접 5xx 응답 (약 48건) |
| CloudWatch `ALB 정상 대상 없음` | 발생하지 않음 | 중단이 기준(2분)보다 짧음 |

## 7. 이슈와 해결

| 이슈 | 원인 | 해결 |
| --- | --- | --- |
| 정상 대상이 없을 때 오류율이 0%로 계산될 수 있음 | 요청 수 지표는 대상에 전달한 요청만 집계 | 로드밸런서가 직접 응답한 5xx를 합산 |
| 설치 직후 노드 CPU가 90%로 계산됨 | 수집 기록이 짧아 유휴 시간이 적게 계산됨 | 전체 시간 대비 비율로 계산식 변경 |
| Grafana 경로 변경 시 설정 새로 읽기 주소 불일치 | 설정을 읽는 보조 컨테이너가 기존 경로 사용 | 새 경로로 변경 (차트 검증 중 발견) |
| Grafana 새 파드가 준비 단계에서 멈춤 | 데이터 연결을 시작 전에 준비하는 `initDatasources` 설정이 끝나지 않는 컨테이너를 생성 | 설정 제거. 기존 파드가 계속 실행되어 서비스 영향 없음 |
| Prometheus 수집 대상 1개 실패 (21/22) | Grafana 경로를 바꾸면서 Grafana 자체 지표 주소도 변경 | 수집 주소를 새 경로로 변경 |

## 8. 다음 단계

- CloudWatch `API 5xx 오류` 알람에 ALB가 직접 응답한 5xx 포함
- 알람 이력 조회 간격을 줄여 짧은 알람도 표시
- 노드 비우기는 제외. Redis 디스크가 가용 영역에 묶여 있고 영역마다 노드가 1대라 Redis가 다시 시작되지 못함
