output "eks_cluster_name" {
  description = "EKS 클러스터 이름 (aws eks update-kubeconfig --name <값>)"
  value       = aws_eks_cluster.main.name
}

output "rds_address" {
  description = "RDS 접속 주소 (VPC 내부 전용)"
  value       = aws_db_instance.main.address
}

output "rds_admin_secret_arn" {
  description = "RDS 관리자 비밀번호 보관함 ARN (계정 ID 포함, 공개 금지)"
  value       = aws_db_instance.main.master_user_secret[0].secret_arn
}

output "alb_security_group_id" {
  description = "ALB 보안 그룹 ID (6단계 Ingress에서 지정)"
  value       = aws_security_group.alb.id
}

output "rag_lambda_security_group_id" {
  description = "RAG Lambda 보안 그룹 ID (8단계에서 사용)"
  value       = aws_security_group.rag_lambda.id
}

output "rag_lambda_function_name" {
  description = "RAG Lambda 함수 이름"
  value       = aws_lambda_function.rag.function_name
}
