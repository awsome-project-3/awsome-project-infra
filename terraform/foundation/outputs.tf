output "tf_plan_role_arn" {
  description = "PR plan 워크플로가 사용할 IAM 역할 ARN (계정 ID 포함, 공개 금지)"
  value       = aws_iam_role.tf_plan.arn
}

# runtime 레이어에서 참조하는 값

output "vpc_id" {
  description = "VPC ID"
  value       = aws_vpc.main.id
}

output "public_subnet_ids" {
  description = "퍼블릭 서브넷 ID (ALB)"
  value       = [for key in local.az_keys : aws_subnet.public[key].id]
}

output "app_subnet_ids" {
  description = "프라이빗 앱 서브넷 ID (EKS, RAG Lambda)"
  value       = [for key in local.az_keys : aws_subnet.app[key].id]
}

output "data_subnet_ids" {
  description = "프라이빗 데이터 서브넷 ID (RDS)"
  value       = [for key in local.az_keys : aws_subnet.data[key].id]
}

output "ecr_repository_urls" {
  description = "이미지 저장소 주소 (계정 ID 포함, 공개 금지)"
  value       = { for key, repo in aws_ecr_repository.main : key => repo.repository_url }
}

output "content_bucket_name" {
  description = "학습 자료 버킷 이름 (계정 ID 포함, 공개 금지)"
  value       = aws_s3_bucket.content.id
}

output "secret_arns" {
  description = "비밀값 보관함 ARN (계정 ID 포함, 공개 금지)"
  value       = { for key, secret in aws_secretsmanager_secret.main : key => secret.arn }
}

output "backend_ci_role_arn" {
  description = "백엔드 배포 워크플로가 사용할 IAM 역할 ARN (계정 ID 포함, 공개 금지)"
  value       = aws_iam_role.backend_ci.arn
}
