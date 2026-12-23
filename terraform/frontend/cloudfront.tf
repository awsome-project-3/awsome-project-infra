# CloudFront: 사용자가 접속하는 주소 (*.cloudfront.net)
# 화면은 S3, /api/*는 ALB로 전달 (ALB 연결 구성은 api_origin.tf)

# AWS 관리형 정책 조회
data "aws_cloudfront_cache_policy" "optimized" {
  name = "Managed-CachingOptimized"
}

data "aws_cloudfront_response_headers_policy" "security" {
  name = "Managed-SecurityHeadersPolicy"
}

# 1. OAC: CloudFront가 비공개 S3 버킷을 읽을 때 쓰는 서명 설정
resource "aws_cloudfront_origin_access_control" "frontend" {
  name                              = "${local.name_prefix}-frontend"
  description                       = "Frontend bucket access"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# 2. SPA 라우팅 함수: 하위 주소 새로고침 시 오류 방지
resource "aws_cloudfront_function" "spa_rewrite" {
  name    = "${local.name_prefix}-spa-rewrite"
  comment = "Rewrite SPA routes to index.html"
  runtime = "cloudfront-js-2.0"
  publish = true
  code    = file("${path.module}/functions/spa-rewrite.js")
}

# 3. 배포
resource "aws_cloudfront_distribution" "frontend" {
  comment             = "${local.name_prefix}-frontend"
  enabled             = true
  is_ipv6_enabled     = true
  http_version        = "http2and3"
  default_root_object = "index.html"
  price_class         = "PriceClass_200" # 한국 엣지 포함 등급 중 최저 비용

  origin {
    origin_id                = "s3-frontend"
    domain_name              = aws_s3_bucket.frontend.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.frontend.id
  }

  dynamic "origin" {
    for_each = data.aws_lb.api

    content {
      origin_id   = "alb-api"
      domain_name = origin.value.dns_name

      custom_origin_config {
        http_port              = 80
        https_port             = 443
        origin_protocol_policy = "http-only" # 도메인 미사용으로 ALB 인증서 없음 (D-011)
        origin_ssl_protocols   = ["TLSv1.2"]
        origin_read_timeout    = 60 # AI 답변 대기
      }
    }
  }

  default_cache_behavior {
    target_origin_id       = "s3-frontend"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    compress               = true

    cache_policy_id            = data.aws_cloudfront_cache_policy.optimized.id
    response_headers_policy_id = data.aws_cloudfront_response_headers_policy.security.id

    function_association {
      event_type   = "viewer-request"
      function_arn = aws_cloudfront_function.spa_rewrite.arn
    }
  }

  # API: 캐시하지 않고 HTTPS만 허용. SPA 라우팅 함수는 연결하지 않음
  dynamic "ordered_cache_behavior" {
    for_each = data.aws_lb.api

    content {
      path_pattern           = "/api/*"
      target_origin_id       = "alb-api"
      viewer_protocol_policy = "https-only"
      allowed_methods        = ["GET", "HEAD", "OPTIONS", "PUT", "POST", "PATCH", "DELETE"]
      cached_methods         = ["GET", "HEAD"]

      cache_policy_id            = data.aws_cloudfront_cache_policy.disabled.id
      origin_request_policy_id   = data.aws_cloudfront_origin_request_policy.api.id
      response_headers_policy_id = data.aws_cloudfront_response_headers_policy.security.id

      function_association {
        event_type   = "viewer-request"
        function_arn = aws_cloudfront_function.api_origin.arn
      }
    }
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  # 도메인 미사용: CloudFront 기본 인증서 (D-011)
  viewer_certificate {
    cloudfront_default_certificate = true
  }
}
