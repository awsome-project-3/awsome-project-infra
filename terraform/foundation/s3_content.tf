# 학습 자료 원본 버킷
# raw/ 업로드 이벤트로 RAG Lambda 실행 (트리거는 8단계 runtime에서 연결)

# 1. 버킷 본체 (이름 규칙: awsome-<환경>-<용도>-<계정ID>)
resource "aws_s3_bucket" "content" {
  bucket = "${local.name_prefix}-content-${local.account_id}"
}

# 2. 퍼블릭 접근 전면 차단
resource "aws_s3_bucket_public_access_block" "content" {
  bucket = aws_s3_bucket.content.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# 3. ACL 비활성화: 권한은 정책으로만 관리
resource "aws_s3_bucket_ownership_controls" "content" {
  bucket = aws_s3_bucket.content.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# 4. 저장 시 암호화 (SSE-S3)
resource "aws_s3_bucket_server_side_encryption_configuration" "content" {
  bucket = aws_s3_bucket.content.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# 5. 버전 관리: 덮어쓰거나 삭제한 원본 복구
resource "aws_s3_bucket_versioning" "content" {
  bucket = aws_s3_bucket.content.id

  versioning_configuration {
    status = "Enabled"
  }
}

# 6. 버킷 정책: HTTPS 강제
data "aws_iam_policy_document" "content_bucket" {
  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.content.arn,
      "${aws_s3_bucket.content.arn}/*",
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
}

resource "aws_s3_bucket_policy" "content" {
  bucket = aws_s3_bucket.content.id
  policy = data.aws_iam_policy_document.content_bucket.json

  depends_on = [aws_s3_bucket_public_access_block.content]
}
