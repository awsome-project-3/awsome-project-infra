# MCP 격리 확장 방안

| 항목 | 내용 |
| --- | --- |
| 현재 | AWS 문서 MCP를 API 파드 안 하위 프로세스로 실행 ([D-010](../decisions/D-010-llm-mcp-in-process.md)) |
| 문제 | 검색 요청마다 MCP 서버 프로세스 생성. 요청 집중 시 API 파드 CPU·메모리 증가 |
| 1차 대응 | 백엔드 코드 개선 ①~③ → [handoff/backend/mcp-performance.md](../handoff/backend/mcp-performance.md) |
| 확장 | 1차 대응 후에도 병목 지속 시 ④ 사이드카 → ⑤ 별도 파드 |

## 확장 단계

```mermaid
%%{init: {"flowchart": {"curve": "step", "nodeSpacing": 70, "rankSpacing": 90, "padding": 24, "diagramPadding": 24, "htmlLabels": true}, "themeVariables": {"fontSize": "14px"}}}%%
flowchart LR
  subgraph NOW["현재"]
    direction TB
    N1["API 파드<br/>FastAPI + MCP 하위 프로세스"]
  end
  subgraph SC["④ 사이드카"]
    direction TB
    S1["API 파드<br/>fastapi 컨테이너 + mcp 컨테이너"]
  end
  subgraph SP["⑤ 별도 파드"]
    direction TB
    P1["API 파드"] --> P2["MCP 파드 N개"]
  end
  NOW --> SC --> SP
  class N1,S1,P1,P2 comp
  classDef edge fill:#E6F1FB,stroke:#185FA5,color:#0C447C
  classDef net fill:#E1F5EE,stroke:#0F6E56,color:#085041
  classDef comp fill:#EEEDFE,stroke:#534AB7,color:#3C3489
  classDef data fill:#FAEEDA,stroke:#854F0B,color:#633806
  classDef sec fill:#FBEAF0,stroke:#993556,color:#72243E
  classDef ext fill:#EFEFEF,stroke:#5E5E5E,color:#2C2C2C
  classDef ci fill:#E6F1FB,stroke:#185FA5,color:#0C447C
  classDef tf fill:#EEEDFE,stroke:#534AB7,color:#3C3489
  classDef ops fill:#E1F5EE,stroke:#0F6E56,color:#085041
  classDef fail fill:#FCEBEB,stroke:#A32D2D,color:#791F1F
```

**참고** 백엔드 개선 ①~③ 적용 후에도 병목 지속 시 오른쪽 단계로 이동

## 단계 비교

| 단계 | 방법 | 담당 | 효과 | 비용·복잡도 |
| --- | --- | --- | --- | --- |
| ① 프로세스 재사용 | FastAPI lifespan에서 MCP 세션 1회 생성 후 재사용 | 백엔드 | 프로세스 생성 비용 제거 | 가장 낮음 |
| ② 결과 캐시 | 같은 검색어 결과를 Redis에 TTL 저장 | 백엔드 | 반복 질문 시 MCP 호출 생략 | 낮음 |
| ③ 동시 실행 제한 | 세마포어로 파드당 동시 호출 수 제한 | 백엔드 | 집중 시 파드 보호 (대기 발생) | 낮음 |
| ④ 사이드카 | 같은 파드 안 MCP 컨테이너, localhost 호출 | 인프라 + 백엔드 | 자원 한도 분리 | 중간 |
| ⑤ 별도 파드 | MCP 독립 Deployment·Service | 인프라 + 백엔드 | 완전 격리, 독립 확장 | 높음 |

## 판단 지표
- API 파드 CPU 사용률이 한도의 80% 이상 지속
- 튜터 응답 지연 증가, MCP 호출 타임아웃(15초) 발생
- MCP 하위 프로세스로 인한 메모리 한도 초과(OOMKilled)

## ④ 사이드카

```mermaid
%%{init: {"flowchart": {"curve": "step", "nodeSpacing": 70, "rankSpacing": 90, "padding": 24, "diagramPadding": 24, "htmlLabels": true}, "themeVariables": {"fontSize": "14px"}}}%%
flowchart LR
  subgraph POD["API 파드"]
    direction LR
    FA["fastapi 컨테이너<br/>resources 별도"]
    MC["mcp 컨테이너<br/>resources 별도"]
    FA -->|localhost| MC
  end
  class FA,MC comp
  classDef edge fill:#E6F1FB,stroke:#185FA5,color:#0C447C
  classDef net fill:#E1F5EE,stroke:#0F6E56,color:#085041
  classDef comp fill:#EEEDFE,stroke:#534AB7,color:#3C3489
  classDef data fill:#FAEEDA,stroke:#854F0B,color:#633806
  classDef sec fill:#FBEAF0,stroke:#993556,color:#72243E
  classDef ext fill:#EFEFEF,stroke:#5E5E5E,color:#2C2C2C
  classDef ci fill:#E6F1FB,stroke:#185FA5,color:#0C447C
  classDef tf fill:#EEEDFE,stroke:#534AB7,color:#3C3489
  classDef ops fill:#E1F5EE,stroke:#0F6E56,color:#085041
  classDef fail fill:#FCEBEB,stroke:#A32D2D,color:#791F1F
```

- 사이드카(Sidecar): 한 파드 안에 주 컨테이너와 보조 컨테이너를 함께 실행하는 패턴. 같이 시작·종료, localhost 통신
- 인프라 작업
  - `gitops/apps/api/templates/deployment.yaml`에 `mcp` 컨테이너 추가
  - 컨테이너별 `resources` 한도 설정
  - MCP 서버 이미지: 공개 이미지 사용 또는 ECR `mcp` 저장소 추가
- 백엔드 작업
  - MCP 연결 방식을 stdio 하위 프로세스 → HTTP(`localhost`)로 변경
- 장점: 별도 파드보다 단순, 자원 한도 분리
- 한계: API 파드와 함께 확장, 독립 확장 불가

## ⑤ 별도 파드

```mermaid
%%{init: {"flowchart": {"curve": "step", "nodeSpacing": 70, "rankSpacing": 90, "padding": 24, "diagramPadding": 24, "htmlLabels": true}, "themeVariables": {"fontSize": "14px"}}}%%
flowchart LR
  subgraph APIP["API 파드"]
    FA["fastapi"]
  end
  SVC["mcp Service"]
  subgraph MCPP["MCP 파드 · N개"]
    M1["mcp"]
  end
  FA -->|HTTP| SVC --> M1
  class FA,M1 comp
  class SVC net
  classDef edge fill:#E6F1FB,stroke:#185FA5,color:#0C447C
  classDef net fill:#E1F5EE,stroke:#0F6E56,color:#085041
  classDef comp fill:#EEEDFE,stroke:#534AB7,color:#3C3489
  classDef data fill:#FAEEDA,stroke:#854F0B,color:#633806
  classDef sec fill:#FBEAF0,stroke:#993556,color:#72243E
  classDef ext fill:#EFEFEF,stroke:#5E5E5E,color:#2C2C2C
  classDef ci fill:#E6F1FB,stroke:#185FA5,color:#0C447C
  classDef tf fill:#EEEDFE,stroke:#534AB7,color:#3C3489
  classDef ops fill:#E1F5EE,stroke:#0F6E56,color:#085041
  classDef fail fill:#FCEBEB,stroke:#A32D2D,color:#791F1F
```

- 인프라 작업
  - `gitops/apps/mcp/` Helm 차트 (Deployment, Service, 필요 시 HPA)
  - `gitops/argocd/apps/mcp.yaml` Application 추가
  - ECR `mcp` 저장소 (직접 빌드 시)
- 백엔드 작업
  - MCP 서버 주소를 설정값으로 분리 (예: `MCP_AWS_DOCS_URL`)
- 장점: 완전 격리, MCP만 독립 확장, 다른 서비스와 공유 가능
- 한계: 차트·이미지·배포 대상 증가, 네트워크 호출 추가
