# D-011 도메인 미사용과 오리진 보호

| 상태 | 결정일 | 분류 | 영향 저장소 | 관련 결정 |
| --- | --- | --- | --- | --- |
| 🟢 결정 | 2026-12-22 | 네트워크·보안 | 인프라, 백엔드 | D-005 |

**한눈에 보기**

| 구분 | 내용 |
| --- | --- |
| **결정** | 도메인 구매 안 함. CloudFront 기본 인증서 사용, ACM 미사용. CloudFront → ALB는 HTTP + 보호 2종 |
| **이유** | 학습·포트폴리오 목적에서 도메인 비용 대비 효용이 낮고, 오리진은 보호 2종으로 직접 접근 차단 |

## 1. 배경

- ACM 인증서는 소유 도메인 검증 필요. `*.cloudfront.net`, `*.elb.amazonaws.com`은 발급 불가
- 도메인 미사용 시 CloudFront → ALB 구간 HTTPS 적용 불가

## 2. 선택지 비교

**도메인**

| 항목 | ✅ 도메인 미사용 | 도메인 구매 |
| --- | --- | --- |
| 접속 주소 | `xxxx.cloudfront.net` | 구매한 도메인 |
| 비용 | 없음 | 도메인 연 1~2만 원 수준 + Route 53 월 약 0.5달러 |
| 사용자 → CloudFront | HTTPS (기본 인증서) | HTTPS (ACM) |
| CloudFront → ALB | HTTP + 보호 2종 | HTTPS (ACM) |
| ACM | 미사용 | 2장 (무료) |

**HTTPS 확인 방법**

운영 모드의 백엔드는 HTTPS 요청만 허용. CloudFront → ALB가 HTTP라서 원래 접속 방식을 확인할 방법 필요

| 항목 | 전달 헤더를 그대로 신뢰 | ✅ 비밀 헤더 일치 시 HTTPS로 인정 |
| --- | --- | --- |
| 근거 | `CloudFront-Forwarded-Proto` 등 헤더 값 | 우리 CloudFront를 거친 요청만 `X-Origin-Verify` 보유 |
| 위조 | 헤더를 꾸며 보낼 수 있음 | 비밀값을 모르면 불가 |
| 전제 | - | CloudFront `/api/*`가 HTTPS 요청만 전달 |

**오리진 보호 2종**

| 보호 | 방식 | 차단 단계 | 담당 |
| --- | --- | --- | --- |
| ① 보안 그룹 | ALB 인바운드를 CloudFront prefix list로만 허용 | 네트워크 | 인프라 |
| ② 비밀 헤더 | CloudFront가 `X-Origin-Verify` 추가, 백엔드가 검증 후 불일치 시 403 | 애플리케이션 | 인프라 + 백엔드 |

## 3. 결정 근거

1. 사용자 구간은 기본 인증서로 HTTPS 보장
2. ①만으로는 다른 AWS 고객의 CloudFront 경유 요청 차단 불가 → ② 추가
3. CloudFront가 HTTPS 요청만 전달하면 ② 일치가 곧 HTTPS 접속의 증거 → 별도 헤더를 신뢰하지 않아도 됨
4. ②를 ALB 규칙에 두면 비밀값이 Git에 평문 저장 → 미들웨어 검증

## 4. 영향

- **인프라**
  - [x] `runtime/security_groups.tf`에 ALB 보안 그룹 (CloudFront prefix list)
  - [x] `foundation/secrets.tf`에 오리진 헤더 비밀값
  - [x] External Secrets로 `ORIGIN_VERIFY_SECRET` 주입
  - [x] CloudFront `/api/*` 요청에 비밀 헤더 추가. 전달 방식은 [D-014](D-014-origin-secret-delivery.md)
  - [x] CloudFront `/api/*`는 HTTPS만 허용 (`https-only`)
- **백엔드**
  - [x] 헤더 검증 미들웨어와 HTTPS 인정 처리. 로그인에 필요하므로 6단계 API 배포에 포함 → [handoff/backend/origin-verify-header.md](../handoff/backend/origin-verify-header.md)
- **프론트**: 해당 없음

## 5. 전환 조건

- 도메인 구매 시 Route 53 호스팅 영역, ACM 2장, CloudFront → ALB HTTPS로 전환
- 방법: [확장 계획 · 도메인](../expansion/README.md#도메인과-acm)

## 6. 참고

### 6-1. 적용 순서

1. ① 보안 그룹: ALB 생성 시 함께 적용
2. 비밀값을 먼저 저장하고 백엔드 배포. 첫 배포부터 검증 적용
3. ② CloudFront 헤더 활성화
4. ALB 직접 요청 시 차단 확인

### 6-2. 이력

| 날짜 | 이전 | 변경 | 이유 |
| --- | --- | --- | --- |
| 2026-12-23 | 비밀 헤더는 직접 접근 차단에만 사용 | HTTPS 확인에도 사용, 백엔드 작업을 6단계로 이동 | 운영 모드에서 `request.url.scheme`이 `http`로 보여 로그인이 거부됨 |
| 2026-12-23 | 첫 배포는 검증 생략 | 첫 배포부터 검증 | CloudFront 연결 전 직접 접근 차단 |
