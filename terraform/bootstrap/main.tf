# Terraform 원격 상태 저장용 S3 버킷
# 이후 모든 레이어(foundation, runtime, frontend)의 state가 이 버킷에 저장됨

locals {
  account_id   = data.aws_caller_identity.current.account_id
  state_bucket = "${var.project}-tfstate-${local.account_id}"
}

# 1. 버킷 본체
resource "aws_s3_bucket" "tfstate" {
  bucket = local.state_bucket

  # terraform destroy를 실행해도 이 버킷은 삭제되지 않도록 보호
  lifecycle {
    prevent_destroy = true
  }
}

# 2. 버전 관리: state를 덮어쓰거나 지워도 이전 버전으로 복구 가능
resource "aws_s3_bucket_versioning" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  versioning_configuration {
    status = "Enabled"
  }
}

# 3. 기본 암호화: 저장되는 모든 객체를 SSE-S3(AES256)로 암호화
resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# 4. 퍼블릭 접근 차단: 실수로 공개되는 것을 4가지 경로 모두 차단
resource "aws_s3_bucket_public_access_block" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# 5. 소유권: ACL 비활성화, 버킷 소유 계정이 모든 객체 소유
resource "aws_s3_bucket_ownership_controls" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# 6. 수명 주기: 이전 버전은 일정 기간 후 삭제, 미완료 업로드 정리 (비용 관리)
resource "aws_s3_bucket_lifecycle_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  rule {
    id     = "expire-noncurrent-state-versions"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = var.state_noncurrent_retention_days
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  # 버전 관리가 먼저 켜진 뒤 적용
  depends_on = [aws_s3_bucket_versioning.tfstate]
}

# 7. 버킷 정책: 보안 규칙을 정책으로 강제
data "aws_iam_policy_document" "tfstate" {
  # HTTPS가 아닌 요청 거부
  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.tfstate.arn,
      "${aws_s3_bucket.tfstate.arn}/*",
    ]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }

  # 이 계정 밖의 사용자·역할 접근 거부 (퍼블릭 차단과 별개의 이중 잠금)
  statement {
    sid     = "DenyOtherAccounts"
    effect  = "Deny"
    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.tfstate.arn,
      "${aws_s3_bucket.tfstate.arn}/*",
    ]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "StringNotEquals"
      variable = "aws:PrincipalAccount"
      values   = [local.account_id]
    }
  }

  # 암호화 헤더가 없거나 허용 목록 밖인 업로드 거부
  # IfExists는 헤더가 없을 때도 조건을 참으로 평가하므로 헤더 없는 업로드도 거부됨
  # 각 레이어 backend.tf에 encrypt = true 필수
  statement {
    sid       = "DenyWeakEncryptionHeader"
    effect    = "Deny"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.tfstate.arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "StringNotEqualsIfExists"
      variable = "s3:x-amz-server-side-encryption"
      values   = ["AES256", "aws:kms", "aws:kms:dsse"]
    }
  }

  # state 이전 버전 영구 삭제와 버킷 삭제 거부 (복구 수단 보호)
  # 수명 주기 규칙에 의한 자동 삭제는 영향 없음
  statement {
    sid    = "DenyStateVersionAndBucketDeletion"
    effect = "Deny"
    actions = [
      "s3:DeleteObjectVersion",
      "s3:DeleteBucket",
    ]
    resources = [
      aws_s3_bucket.tfstate.arn,
      "${aws_s3_bucket.tfstate.arn}/*",
    ]

    principals {
      type        = "*"
      identifiers = ["*"]
    }
  }
}

resource "aws_s3_bucket_policy" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  policy = data.aws_iam_policy_document.tfstate.json

  # 퍼블릭 차단이 먼저 적용된 뒤 정책 연결
  depends_on = [aws_s3_bucket_public_access_block.tfstate]
}
