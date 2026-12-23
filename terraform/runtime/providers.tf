# AWS 공급자 설정
# default_tags: 이 레이어에서 만드는 모든 리소스에 공통 태그 자동 부착

provider "aws" {
  region = var.region

  default_tags {
    tags = local.common_tags
  }
}

# 현재 로그인한 계정 정보 조회 (계정 ID를 코드에 직접 쓰지 않기 위함)
data "aws_caller_identity" "current" {}

# foundation 레이어의 출력값 참조 (읽기 전용): 서브넷, 버킷, 비밀값 보관함
data "terraform_remote_state" "foundation" {
  backend = "s3"

  config = {
    bucket = "${var.project}-tfstate-${data.aws_caller_identity.current.account_id}"
    key    = "${var.env}/foundation/terraform.tfstate"
    region = var.region
  }
}

locals {
  name_prefix = "${var.project}-${var.env}"
  foundation  = data.terraform_remote_state.foundation.outputs

  common_tags = {
    Project     = var.project
    Environment = var.env
    ManagedBy   = "terraform"
    Layer       = "runtime"
  }
}
