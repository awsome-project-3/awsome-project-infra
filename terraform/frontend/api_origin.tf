# 프론트와 백엔드 연결: /api/* 요청을 ALB로 전달하는 데 필요한 구성 (D-014)

# ALB는 6단계에서 Ingress가 생성. 이름으로 조회해 주소를 코드에 쓰지 않음
data "aws_lb" "api" {
  count = var.enable_api_origin ? 1 : 0

  name = "${local.name_prefix}-alb"
}

data "aws_cloudfront_cache_policy" "disabled" {
  name = "Managed-CachingDisabled"
}

# 로그인 토큰, 쿼리, 함수가 추가한 헤더를 백엔드로 전달. Host는 ALB 주소로 변경
data "aws_cloudfront_origin_request_policy" "api" {
  name = "Managed-AllViewerExceptHostHeader"
}

# 비밀 헤더 값을 담는 공간. 값은 sync-origin-secret.ps1로 입력 (Terraform 상태에 저장하지 않음)
resource "aws_cloudfront_key_value_store" "origin_secret" {
  name    = "${local.name_prefix}-origin-secret"
  comment = "X-Origin-Verify value, set outside Terraform"
}

resource "aws_cloudfront_function" "api_origin" {
  name    = "${local.name_prefix}-api-origin"
  comment = "Add X-Origin-Verify header to API requests"
  runtime = "cloudfront-js-2.0"
  publish = true
  code    = file("${path.module}/functions/api-origin.js")

  key_value_store_associations = [aws_cloudfront_key_value_store.origin_secret.arn]
}
