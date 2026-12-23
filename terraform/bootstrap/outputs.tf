# 다음 단계(foundation, runtime, frontend)의 backend.tf에서 사용할 값

output "state_bucket_name" {
  description = "Terraform 원격 상태 버킷 이름"
  value       = aws_s3_bucket.tfstate.bucket
}

output "state_bucket_arn" {
  description = "Terraform 원격 상태 버킷 ARN (CI 역할 권한 설정에 사용)"
  value       = aws_s3_bucket.tfstate.arn
}

output "region" {
  description = "상태 버킷 리전"
  value       = var.region
}

output "monthly_budget_name" {
  description = "월 비용 예산 이름"
  value       = aws_budgets_budget.monthly.name
}
