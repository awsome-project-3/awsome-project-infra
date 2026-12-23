# Terraform·공급자 버전 고정
# - S3 네이티브 잠금(use_lockfile)을 쓰는 다른 레이어와 같은 기준으로 1.10 이상 요구
# - 공급자 메이저 버전 고정: 예기치 않은 큰 변경 방지

terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # bootstrap은 상태 버킷 자체를 만드는 레이어라 원격 backend를 쓰지 않음
  # 상태는 로컬 terraform.tfstate에 저장 (.gitignore로 커밋 제외)
}
