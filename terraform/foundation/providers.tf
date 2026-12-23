# AWS 공급자 설정
# default_tags: 이 레이어에서 만드는 모든 리소스에 공통 태그 자동 부착

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project     = var.project
      Environment = var.env
      ManagedBy   = "terraform"
      Layer       = "foundation"
    }
  }
}

# 현재 로그인한 계정 정보 조회 (계정 ID를 코드에 직접 쓰지 않기 위함)
data "aws_caller_identity" "current" {}
