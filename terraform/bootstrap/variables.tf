variable "project" {
  description = "프로젝트 이름. 리소스 이름 접두사와 태그에 사용"
  type        = string
  default     = "awsome"
}

variable "env" {
  description = "환경 이름"
  type        = string
  default     = "prod"
}

variable "region" {
  description = "AWS 리전"
  type        = string
  default     = "ap-northeast-2"
}

variable "state_noncurrent_retention_days" {
  description = "state 파일 이전 버전 보관 기간(일)"
  type        = number
  default     = 90
}

variable "monthly_budget_usd" {
  description = "월 예산 금액(USD). 초과 시 알림만 발송하며 사용을 막지는 않음"
  type        = number
  default     = 75
}

variable "budget_alert_emails" {
  description = "예산 알림 받을 이메일 목록. terraform.tfvars로 전달 (커밋 금지)"
  type        = list(string)

  validation {
    condition     = length(var.budget_alert_emails) > 0
    error_message = "예산 알림 이메일을 1개 이상 입력해야 함."
  }
}
