output "tf_plan_role_arn" {
  description = "PR plan 워크플로가 사용할 IAM 역할 ARN (계정 ID 포함, 공개 금지)"
  value       = aws_iam_role.tf_plan.arn
}
