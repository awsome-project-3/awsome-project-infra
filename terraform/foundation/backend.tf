# 원격 상태 저장 위치
# 버킷 이름에는 계정 ID가 들어 있어 코드에 쓰지 않고 init 시 전달 (공개 저장소)
#   terraform init "-backend-config=bucket=<state_bucket_name>"

terraform {
  backend "s3" {
    key          = "prod/foundation/terraform.tfstate"
    region       = "ap-northeast-2"
    encrypt      = true # 필수: 상태 버킷 정책이 암호화 미지정 업로드를 거부
    use_lockfile = true # S3 네이티브 잠금: 동시 실행 방지
  }
}
