output "site_url" {
  description = "서비스 접속 주소"
  value       = "https://${aws_cloudfront_distribution.frontend.domain_name}"
}

# 아래 3개는 프론트 저장소의 GitHub Actions에 등록
# 계정 ID가 포함된 버킷 이름과 역할 ARN은 Secrets, 배포 ID는 Variables
output "frontend_bucket" {
  description = "FRONTEND_BUCKET"
  value       = aws_s3_bucket.frontend.bucket
}

output "cloudfront_distribution_id" {
  description = "CLOUDFRONT_DISTRIBUTION_ID"
  value       = aws_cloudfront_distribution.frontend.id
}

output "deploy_role_arn" {
  description = "AWS_DEPLOY_ROLE_ARN (계정 ID 포함)"
  value       = aws_iam_role.deploy.arn
}

output "origin_secret_store_arn" {
  description = "비밀 헤더 KeyValueStore ARN (계정 ID 포함, 공개 금지)"
  value       = aws_cloudfront_key_value_store.origin_secret.arn
}
