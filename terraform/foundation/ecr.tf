# 컨테이너 이미지 저장소: API, RAG Lambda

resource "aws_ecr_repository" "main" {
  for_each = toset(["api", "rag-lambda"])

  name                 = "${local.name_prefix}-${each.key}"
  image_tag_mutability = "IMMUTABLE" # 커밋 해시 태그를 다른 이미지로 덮어쓰기 금지

  image_scanning_configuration {
    scan_on_push = true # 업로드 시 알려진 취약점 검사
  }

  encryption_configuration {
    encryption_type = "AES256"
  }
}

# 오래된 이미지 자동 삭제: 저장 비용 제한
resource "aws_ecr_lifecycle_policy" "main" {
  for_each = aws_ecr_repository.main

  repository = each.value.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Expire untagged images after 7 days"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 7
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Keep the latest 20 images"
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = 20
        }
        action = { type = "expire" }
      },
    ]
  })
}

# RAG Lambda 함수만 rag-lambda 이미지를 내려받을 수 있도록 허용
data "aws_iam_policy_document" "ecr_rag_lambda" {
  statement {
    sid    = "LambdaImagePull"
    effect = "Allow"
    actions = [
      "ecr:BatchGetImage",
      "ecr:GetDownloadUrlForLayer",
    ]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }

    condition {
      test     = "StringLike"
      variable = "aws:sourceArn"
      values   = ["arn:aws:lambda:${var.region}:${local.account_id}:function:${local.name_prefix}-rag-ingest"]
    }
  }
}

resource "aws_ecr_repository_policy" "rag_lambda" {
  repository = aws_ecr_repository.main["rag-lambda"].name
  policy     = data.aws_iam_policy_document.ecr_rag_lambda.json
}
