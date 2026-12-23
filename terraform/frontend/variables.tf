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

variable "github_frontend_repo" {
  description = "프론트 저장소 이름과 고유 ID"
  type = object({
    name = string
    id   = number
  })
  default = {
    name = "awsome-project-frontend"
    id   = 1500382756
  }
}

variable "enable_api_origin" {
  description = "/api/*를 ALB로 연결. 클러스터를 종료하기 전에 false로 apply"
  type        = bool
  default     = true
}
