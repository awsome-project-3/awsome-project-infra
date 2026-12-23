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

# EKS

variable "eks_version" {
  description = "Kubernetes 버전"
  type        = string
  default     = "1.37"
}

# 실제 IP는 terraform.tfvars에 입력 (Git 제외). 예시: terraform.example.tfvars
variable "admin_cidrs" {
  description = "EKS 관리 주소에 접속할 수 있는 공인 IP 목록 (예: 203.0.113.10/32)"
  type        = list(string)

  validation {
    condition     = length(var.admin_cidrs) > 0 && !contains(var.admin_cidrs, "0.0.0.0/0")
    error_message = "admin_cidrs에 접속할 IP를 1개 이상 입력. 전체 공개(0.0.0.0/0)는 금지."
  }
}

variable "node_instance_type" {
  description = "노드 크기. t3.large는 1대에 파드 35개까지 실행"
  type        = string
  default     = "t3.large"
}

variable "node_count" {
  description = "노드 수"
  type = object({
    min     = number
    desired = number
    max     = number
  })
  default = {
    min     = 2
    desired = 2
    max     = 3
  }
}

variable "api_port" {
  description = "API 파드가 요청을 받는 포트"
  type        = number
  default     = 8000
}

# RDS

variable "rds_instance_class" {
  description = "RDS 인스턴스 크기"
  type        = string
  default     = "db.t4g.micro"
}

variable "rds_multi_az" {
  description = "다른 AZ에 대기 인스턴스 생성. true면 비용 약 2배 (D-006)"
  type        = bool
  default     = false
}

variable "rds_deletion_protection" {
  description = "RDS 삭제 방지. 종료할 때만 false로 변경"
  type        = bool
  default     = true
}

variable "rds_final_snapshot_name" {
  description = "RDS 삭제 시 만드는 최종 스냅샷 이름. 같은 이름은 재사용 불가하므로 종료할 때마다 변경"
  type        = string
  default     = "awsome-prod-rds-final-1"
}

# RAG Lambda

variable "rag_lambda_initial_tag" {
  description = "함수를 처음 만들 때 사용할 이미지 태그(백엔드 커밋 해시). 이후에는 백엔드 CI가 갱신"
  type        = string
  default     = "0152c376a8d468f7f8d44f677180c352604516db"
}

# 관측

variable "enable_alb_alarms" {
  description = "ALB 알람 생성. ALB는 Argo CD가 만들므로 클러스터를 새로 만들 때는 false로 시작"
  type        = bool
  default     = true
}
