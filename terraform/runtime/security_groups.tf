# 보안 그룹: ALB, RDS, RAG Lambda의 접근 제어 (D-011, D-012)
# EKS 노드·파드는 EKS가 만드는 클러스터 보안 그룹 사용

locals {
  cluster_sg_id = aws_eks_cluster.main.vpc_config[0].cluster_security_group_id
}

# 1. ALB: CloudFront에서 오는 요청만 허용
data "aws_ec2_managed_prefix_list" "cloudfront" {
  name = "com.amazonaws.global.cloudfront.origin-facing"
}

resource "aws_security_group" "alb" {
  name        = "${local.name_prefix}-alb"
  description = "ALB: HTTP from CloudFront only"
  vpc_id      = local.foundation.vpc_id

  tags = { Name = "${local.name_prefix}-alb" }
}

resource "aws_vpc_security_group_ingress_rule" "alb_from_cloudfront" {
  security_group_id = aws_security_group.alb.id
  description       = "HTTP from CloudFront"
  prefix_list_id    = data.aws_ec2_managed_prefix_list.cloudfront.id
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
}

resource "aws_vpc_security_group_egress_rule" "alb_to_api" {
  security_group_id            = aws_security_group.alb.id
  description                  = "API pods"
  referenced_security_group_id = local.cluster_sg_id
  ip_protocol                  = "tcp"
  from_port                    = var.api_port
  to_port                      = var.api_port
}

# 2. API 파드: ALB에서 오는 API 포트 허용
resource "aws_vpc_security_group_ingress_rule" "api_from_alb" {
  security_group_id            = local.cluster_sg_id
  description                  = "API port from ALB"
  referenced_security_group_id = aws_security_group.alb.id
  ip_protocol                  = "tcp"
  from_port                    = var.api_port
  to_port                      = var.api_port
}

# 3. RAG Lambda: 외부 HTTPS(Bedrock, S3)와 RDS로만 나감. 함수는 8단계에서 생성
resource "aws_security_group" "rag_lambda" {
  name        = "${local.name_prefix}-rag-lambda"
  description = "RAG Lambda: HTTPS and RDS outbound only"
  vpc_id      = local.foundation.vpc_id

  tags = { Name = "${local.name_prefix}-rag-lambda" }
}

resource "aws_vpc_security_group_egress_rule" "rag_lambda_https" {
  security_group_id = aws_security_group.rag_lambda.id
  description       = "HTTPS to AWS APIs"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

resource "aws_vpc_security_group_egress_rule" "rag_lambda_to_rds" {
  security_group_id            = aws_security_group.rag_lambda.id
  description                  = "PostgreSQL"
  referenced_security_group_id = aws_security_group.rds.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}

# 4. RDS: EKS 파드와 RAG Lambda만 접속 허용, 나가는 통신 없음
resource "aws_security_group" "rds" {
  name        = "${local.name_prefix}-rds"
  description = "RDS: PostgreSQL from EKS and RAG Lambda only"
  vpc_id      = local.foundation.vpc_id

  tags = { Name = "${local.name_prefix}-rds" }
}

resource "aws_vpc_security_group_ingress_rule" "rds_from" {
  for_each = {
    eks        = local.cluster_sg_id
    rag-lambda = aws_security_group.rag_lambda.id
  }

  security_group_id            = aws_security_group.rds.id
  description                  = "PostgreSQL from ${each.key}"
  referenced_security_group_id = each.value
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}
