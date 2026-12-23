# D-015. 운영 사이트에서 Grafana·CloudWatch 보기

## 한눈에 보기

| 항목 | 내용 |
| --- | --- |
| 상태 | 🟢 결정 |
| 결정일 | 2026-12-24 |
| 결정 | 사이트 관리자 로그인을 확인한 뒤 백엔드가 Grafana를 읽기 전용으로 중계. CloudWatch 지표도 Grafana 안에서 표시 |
| 영향 저장소 | 인프라, 백엔드, 프론트 |
| 관련 결정 | [D-011](D-011-domain-and-origin-protection.md) |

## 1. 배경

- Grafana가 외부 비공개라 접속 명령을 켜 둔 PC에서만 열림
- CloudWatch 콘솔은 AWS 계정 로그인이 필요해 관리자 계정만으로는 볼 수 없음
- 운영 사이트에 관리자로 로그인하면 추가 로그인 없이 볼 수 있어야 함

## 2. 선택지 비교

| 기준 | ✅ 백엔드가 관리자 확인 후 중계 | Grafana 로그인 화면 공개 | 기존 유지 |
| --- | --- | --- | --- |
| 볼 수 있는 사람 | 사이트 관리자 | Grafana 비밀번호를 아는 사람 | 클러스터 접속 권한자 |
| 인터넷 공개 | 없음. 기존 `/api` 경로 사용 | 로그인 화면 노출 | 없음 |
| 로그인 | 1번 | 2번 (사이트, Grafana) | 접속 명령 필요 |
| CloudFront 변경 | 없음 | 필요 | 없음 |
| 추가 비용 | 고정비 없음 | 고정비 없음 | 없음 |
| 단점 | 화면 파일이 API를 거쳐 첫 화면이 다소 느림 | 외부 로그인 시도에 노출 | 발표·운영에서 사용 불편 |

## 3. 결정 근거

### 접속 흐름

```mermaid
%%{init: {"flowchart": {"curve": "basis", "nodeSpacing": 55, "rankSpacing": 75, "padding": 20, "diagramPadding": 24, "htmlLabels": true}, "themeVariables": {"fontSize": "15px"}}}%%
flowchart LR
  U["<b>관리자</b><br/>사이트 로그인"] ==>|"1 · 버튼 클릭"| S["<b>모니터링 API</b><br/>관리자 권한 확인"]
  S -->|"2 · 1시간 쿠키 발급"| U
  U ==>|"3 · 새 탭"| P["<b>Grafana 중계</b><br/>쿠키 확인 · 로그인 경로 차단"]
  P ==>|"4 · 조회만"| G["<b>Grafana</b><br/>클러스터 내부 · 읽기 전용"]
  G --> M["<b>Prometheus</b><br/>파드 · API · AI 모델"]
  G --> C["<b>CloudWatch</b><br/>ALB · RDS · Lambda · Bedrock"]
  X["<b>관리자가 아닌 사용자</b>"] -.->|"거부 401 · 403"| P

  class U edge
  class S,P comp
  class G ops
  class M,C data
  class X deny
  classDef edge fill:#E6F1FB,stroke:#185FA5,color:#0C447C,stroke-width:1.5px
  classDef comp fill:#EEEDFE,stroke:#534AB7,color:#3C3489,stroke-width:1.5px
  classDef ops fill:#E1F5EE,stroke:#0F6E56,color:#085041,stroke-width:1.5px
  classDef data fill:#FAEEDA,stroke:#854F0B,color:#633806,stroke-width:1.5px
  classDef deny fill:#FCEBEB,stroke:#A32D2D,color:#791F1F,stroke-width:1.5px
```

**범례** 파랑 = 관리자 · 보라 = 백엔드 API · 초록 = Grafana · 주황 = 지표 저장소 · 빨강 = 차단 · 굵은 선: 관리자가 보는 경로

### 이유

| 결정 | 이유 |
| --- | --- |
| 별도 쿠키 사용 | 새 탭은 로그인 토큰을 보내지 못함. 쿠키는 Grafana 경로에서만 전송되고 화면 코드에서 읽을 수 없음 |
| 쿠키 유효 시간 1시간 | 로그아웃해도 이미 발급된 쿠키는 남으므로 짧게 제한. 지나면 버튼을 다시 누름 |
| 읽기 전용, 로그인·관리 경로 차단 | 사이트 관리자가 Grafana 설정을 바꾸거나 비밀번호를 시도할 수 없음 |
| CloudWatch를 Grafana에 연결 | AWS 계정 없이 지표 확인. 두 화면을 같은 방식으로 제공 |

## 4. 영향

| 저장소 | 변경 |
| --- | --- |
| 인프라 | Grafana 읽기 전용 접속과 경로 설정, CloudWatch 연결, AWS 대시보드, Grafana 파드의 지표 읽기 권한 |
| 백엔드 | `POST /api/admin/monitoring/grafana-session`, `/api/admin/grafana/*` 중계 |
| 프론트 | Grafana, CloudWatch, 그래프 보기 버튼 |

**남은 위험**
- 클러스터 안의 다른 파드는 로그인 없이 Grafana 조회 가능. 외부 접근은 불가
- CloudWatch 지표 권한은 범위를 좁힐 수 없어 같은 계정의 타 프로젝트 지표도 조회 가능. 대시보드는 AWSome 리소스만 표시, 로그 내용은 조회 불가

## 5. 전환 조건

- 관리자가 많아져 API 부하가 생기면 Grafana 전용 주소와 통합 로그인(OIDC) 검토

## 6. 참고

### 6-1. Grafana 설정을 바꿀 때

대시보드는 `gitops/monitoring/dashboards`에서 수정. 관리자 로그인이 필요하면 접속 명령 실행 후 `http://localhost:3000/api/admin/grafana/login` 사용

```powershell
kubectl port-forward -n monitoring svc/grafana 3000:80
```
