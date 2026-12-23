# CloudFront 비밀 헤더 검증 미들웨어

| 항목 | 내용 |
| --- | --- |
| 상태 | 작성 |
| 대상 | 백엔드 저장소 |
| 관련 결정 | [D-011](../../decisions/D-011-domain-and-origin-protection.md) |

## 배경
- 도메인 미사용으로 CloudFront → ALB 구간이 HTTP
- ALB 기본 주소로 직접 요청 시 CloudFront를 우회할 수 있음
- 보호 2종 적용
  - ① 보안 그룹: ALB 인바운드를 CloudFront IP 목록으로 제한 (인프라)
  - ② 비밀 헤더: CloudFront가 붙인 헤더를 백엔드가 검증 (인프라 + 백엔드)
- ①만으로는 다른 AWS 계정의 CloudFront 경유 요청 차단 불가

## 동작

```mermaid
%%{init: {"sequence": {"actorMargin": 80, "messageMargin": 40, "boxMargin": 16, "noteMargin": 14, "mirrorActors": false}, "themeVariables": {"fontSize": "14px"}}}%%
sequenceDiagram
  autonumber
  participant B as 브라우저
  participant CF as CloudFront
  participant ALB as ALB
  participant API as FastAPI 미들웨어
  participant X as 직접 접근 시도
  B->>CF: HTTPS /api/*
  CF->>ALB: HTTP + X-Origin-Verify
  Note over ALB: 보안 그룹 통과<br/>CloudFront IP
  ALB->>API: 요청 전달
  Note over API: 헤더 값 비교
  API-->>B: 정상 응답
  X->>ALB: ALB 주소로 직접 요청
  Note over ALB: 보안 그룹 차단 ①
  X->>CF: 타 계정 CloudFront 경유
  CF->>ALB: 헤더 없음
  ALB->>API: 요청 전달
  API-->>X: 403 ②
```

**범례** ① 보안 그룹: CloudFront IP 외 차단 · ② 비밀 헤더: 우리 CloudFront 외 차단

## 요청 사항
- [ ] FastAPI 미들웨어 추가
  - 요청 헤더 `X-Origin-Verify` 값과 환경 변수 `ORIGIN_VERIFY_SECRET` 비교
  - 불일치·누락 시 403 응답 (공통 오류 형식 사용, 예시 `ORIGIN_FORBIDDEN`)
  - 비교는 `hmac.compare_digest` 사용 (타이밍 공격 방지)
- [ ] 검증 제외 경로 정의: 쿠버네티스 헬스 체크 경로 (예: `/healthz`)
- [ ] 로컬 개발 시 비활성화 조건: `ORIGIN_VERIFY_SECRET` 미설정 시 검증 생략
- [ ] 테스트: 헤더 일치·불일치·누락·제외 경로
- [ ] `.env.example`에 `ORIGIN_VERIFY_SECRET` 항목 추가 (값 비움)

## 인프라 측 준비 사항
- Secrets Manager에 비밀값 생성 (`foundation/secrets.tf`)
- External Secrets로 API 파드 환경 변수 `ORIGIN_VERIFY_SECRET` 주입
- CloudFront `/api/*` 오리진에 커스텀 헤더 `X-Origin-Verify` 추가
- ALB 헬스 체크 경로를 제외 경로와 일치

## 적용 순서
1. 백엔드 미들웨어 배포 (비밀값 미설정 상태로 검증 생략)
2. 인프라에서 비밀값 생성·주입, CloudFront 헤더 추가
3. 정상 동작 확인 후 ALB 직접 요청 시 403 확인

## 비밀값 교체
- Secrets Manager 값 변경 → External Secrets 동기화 → API 파드 재시작 → CloudFront 헤더 값 변경
- 교체 중 일시적 403 발생 가능 → 이전 값·새 값 동시 허용 기간 지원 여부 협의
