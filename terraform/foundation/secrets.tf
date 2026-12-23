# 비밀값 보관함
# 보관함만 만들고 값은 콘솔·CLI로 직접 입력 (Terraform 코드·state에 비밀값 저장 금지)

locals {
  # 이름이 "하이픈 + 6글자"로 끝나면 AWS가 붙이는 임의 접미사와 혼동되므로 피함
  secrets = {
    "db-url"            = "Database connection URL for API and RAG Lambda"
    "jwt-key"           = "Signing key for login tokens"
    "openai-key"        = "OpenAI API key"
    "origin-verify-key" = "Value of X-Origin-Verify header between CloudFront and API"
  }
}

resource "aws_secretsmanager_secret" "main" {
  for_each = local.secrets

  name                    = "${local.name_prefix}-${each.key}"
  description             = each.value
  recovery_window_in_days = 7 # 삭제해도 7일 동안 복구 가능
}
