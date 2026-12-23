# S3 게이트웨이 엔드포인트: 파드·Lambda가 NAT를 거치지 않고 S3에 접근 (무료)
# ECR 이미지 레이어도 S3에서 받으므로 NAT 데이터 처리 요금 절감

resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [for table in aws_route_table.app : table.id]

  tags = { Name = "${local.name_prefix}-s3" }
}
