variable "project" {
  description = "프로젝트 이름. 리소스 이름 접두사와 태그에 사용"
  type        = string
  default     = "awsome"
}

variable "env" {
  description = "환경 이름"
  type        = string
  default     = "prod"
}

variable "region" {
  description = "AWS 리전"
  type        = string
  default     = "ap-northeast-2"
}

# GitHub 조직·저장소 ID는 GitHub API로 누구나 조회 가능한 공개 값
variable "github_org" {
  description = "GitHub 조직 이름과 고유 ID"
  type = object({
    name = string
    id   = number
  })
  default = {
    name = "awsome-project-3"
    id   = 370213224
  }
}

variable "github_infra_repo" {
  description = "인프라 저장소 이름과 고유 ID"
  type = object({
    name = string
    id   = number
  })
  default = {
    name = "awsome-project-infra"
    id   = 1500383328
  }
}

variable "github_backend_repo" {
  description = "백엔드 저장소 이름과 고유 ID"
  type = object({
    name = string
    id   = number
  })
  default = {
    name = "awsome-project-backend"
    id   = 1500382174
  }
}

variable "vpc_cidr" {
  description = "VPC IP 대역"
  type        = string
  default     = "10.42.0.0/16"
}

variable "availability_zones" {
  description = "가용 영역별 서브넷 대역. 키(a, b)는 설계 문서의 AZ-a, AZ-b"
  type = map(object({
    name        = string
    public_cidr = string
    app_cidr    = string
    data_cidr   = string
  }))
  default = {
    a = {
      name        = "ap-northeast-2a"
      public_cidr = "10.42.0.0/24"
      app_cidr    = "10.42.16.0/20"
      data_cidr   = "10.42.64.0/24"
    }
    b = {
      name        = "ap-northeast-2c"
      public_cidr = "10.42.1.0/24"
      app_cidr    = "10.42.32.0/20"
      data_cidr   = "10.42.65.0/24"
    }
  }
}

variable "enable_nat_gateway" {
  description = "NAT Gateway 사용 여부. runtime 종료 후 false로 바꾸면 고정비 중단"
  type        = bool
  default     = true
}

variable "single_nat_gateway" {
  description = "NAT Gateway를 1개만 사용. false면 AZ마다 1개"
  type        = bool
  default     = true
}
