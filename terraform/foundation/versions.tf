# Terraform·공급자 버전 고정 (모든 레이어 동일 기준)

terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}
