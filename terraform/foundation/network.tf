# 네트워크: VPC, 서브넷 3계층 × AZ 2개, 인터넷·NAT 게이트웨이, 라우트 테이블 (D-006)

locals {
  az_keys = sort(keys(var.availability_zones))

  # NAT를 두는 AZ: 끔 = 없음, 1개 = 첫 번째 AZ, 2개 = AZ마다
  nat_azs = var.enable_nat_gateway ? (
    var.single_nat_gateway ? slice(local.az_keys, 0, 1) : local.az_keys
  ) : []

  # 앱 서브넷 라우트 테이블: NAT 1개면 두 AZ가 함께 사용, 2개면 AZ마다 분리
  app_route_table_azs = var.single_nat_gateway ? slice(local.az_keys, 0, 1) : local.az_keys
}

# 1. VPC
resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true # RDS·EKS 엔드포인트의 내부 DNS 해석에 필요

  tags = { Name = "${local.name_prefix}-vpc" }
}

# 기본 보안 그룹의 규칙을 모두 제거해 실수로 사용해도 통신 불가
resource "aws_default_security_group" "main" {
  vpc_id = aws_vpc.main.id

  tags = { Name = "${local.name_prefix}-default-locked" }
}

# 2. 서브넷
# 퍼블릭: ALB, NAT Gateway
resource "aws_subnet" "public" {
  for_each = var.availability_zones

  vpc_id            = aws_vpc.main.id
  availability_zone = each.value.name
  cidr_block        = each.value.public_cidr

  tags = {
    Name                     = "${local.name_prefix}-public-${each.key}"
    "kubernetes.io/role/elb" = "1" # ALB 컨트롤러가 인터넷용 ALB를 만들 서브넷
  }
}

# 프라이빗 앱: EKS 노드·파드, RAG Lambda
resource "aws_subnet" "app" {
  for_each = var.availability_zones

  vpc_id            = aws_vpc.main.id
  availability_zone = each.value.name
  cidr_block        = each.value.app_cidr

  tags = {
    Name                              = "${local.name_prefix}-app-${each.key}"
    "kubernetes.io/role/internal-elb" = "1"
  }
}

# 프라이빗 데이터: RDS
resource "aws_subnet" "data" {
  for_each = var.availability_zones

  vpc_id            = aws_vpc.main.id
  availability_zone = each.value.name
  cidr_block        = each.value.data_cidr

  tags = { Name = "${local.name_prefix}-data-${each.key}" }
}

# 3. 인터넷 게이트웨이
resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = { Name = "${local.name_prefix}-igw" }
}

# 4. NAT Gateway: 프라이빗 앱 서브넷에서 외부(Bedrock, OpenAI)로 나가는 통로
# enable_nat_gateway = false로 apply하면 NAT, 공인 IP, 앱 서브넷 기본 경로만 삭제
resource "aws_eip" "nat" {
  for_each = toset(local.nat_azs)

  domain = "vpc"

  tags = { Name = "${local.name_prefix}-nat-${each.key}" }

  depends_on = [aws_internet_gateway.main]
}

resource "aws_nat_gateway" "main" {
  for_each = toset(local.nat_azs)

  allocation_id = aws_eip.nat[each.key].id
  subnet_id     = aws_subnet.public[each.key].id

  tags = { Name = "${local.name_prefix}-nat-${each.key}" }

  depends_on = [aws_internet_gateway.main]
}

# 5. 라우트 테이블
# 퍼블릭 → 인터넷 게이트웨이
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  tags = { Name = "${local.name_prefix}-public" }
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.main.id
}

resource "aws_route_table_association" "public" {
  for_each = var.availability_zones

  subnet_id      = aws_subnet.public[each.key].id
  route_table_id = aws_route_table.public.id
}

# 프라이빗 앱 → NAT Gateway
resource "aws_route_table" "app" {
  for_each = toset(local.app_route_table_azs)

  vpc_id = aws_vpc.main.id

  tags = { Name = "${local.name_prefix}-app-${each.key}" }
}

resource "aws_route" "app_nat" {
  for_each = toset(local.nat_azs)

  route_table_id         = aws_route_table.app[each.key].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.main[each.key].id
}

resource "aws_route_table_association" "app" {
  for_each = var.availability_zones

  subnet_id      = aws_subnet.app[each.key].id
  route_table_id = aws_route_table.app[var.single_nat_gateway ? local.az_keys[0] : each.key].id
}

# 프라이빗 데이터: 기본 경로 없음 (VPC 안에서만 통신)
resource "aws_route_table" "data" {
  vpc_id = aws_vpc.main.id

  tags = { Name = "${local.name_prefix}-data" }
}

resource "aws_route_table_association" "data" {
  for_each = var.availability_zones

  subnet_id      = aws_subnet.data[each.key].id
  route_table_id = aws_route_table.data.id
}
