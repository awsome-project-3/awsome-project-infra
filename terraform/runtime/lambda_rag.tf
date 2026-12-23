# RAG Lambda: 콘텐츠 버킷 raw/에 파일이 올라오면 청크·임베딩 후 RDS에 저장 (D-012)
# 함수 설정은 Terraform, 코드(이미지)는 백엔드 CI가 갱신

locals {
  rag_function_name = "${local.name_prefix}-rag-ingest" # foundation의 백엔드 CI 권한과 같은 이름이어야 함
}

# 1. 역할
resource "aws_iam_role" "rag_lambda" {
  name = "${local.name_prefix}-rag-lambda"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

# VPC 연결(ENI)과 로그 기록
resource "aws_iam_role_policy_attachment" "rag_lambda_vpc" {
  role       = aws_iam_role.rag_lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

data "aws_iam_policy_document" "rag_lambda" {
  statement {
    sid       = "ReadRawObjects"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = ["${local.content_bucket_arn}/raw/*"]
  }

  statement {
    sid       = "TitanEmbedding"
    effect    = "Allow"
    actions   = ["bedrock:InvokeModel"]
    resources = ["arn:aws:bedrock:${var.region}::foundation-model/amazon.titan-embed-text-v2:0"]
  }

  # DB 접속 주소 1개만 읽기. 다른 비밀값은 접근 불가
  statement {
    sid       = "ReadDatabaseUrl"
    effect    = "Allow"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [local.foundation.secret_arns["db-url"]]
  }
}

resource "aws_iam_role_policy" "rag_lambda" {
  name   = "rag-ingest"
  role   = aws_iam_role.rag_lambda.id
  policy = data.aws_iam_policy_document.rag_lambda.json
}

# 2. 함수
resource "aws_cloudwatch_log_group" "rag_lambda" {
  name              = "/aws/lambda/${local.rag_function_name}"
  retention_in_days = 14
}

resource "aws_lambda_function" "rag" {
  function_name = local.rag_function_name
  description   = "Chunk and embed learning materials uploaded to raw/"
  role          = aws_iam_role.rag_lambda.arn

  package_type  = "Image"
  image_uri     = "${local.foundation.ecr_repository_urls["rag-lambda"]}:${var.rag_lambda_initial_tag}"
  architectures = ["x86_64"]

  memory_size = 1024
  timeout     = 900 # 최대값. 큰 PDF 처리

  vpc_config {
    subnet_ids         = local.foundation.app_subnet_ids
    security_group_ids = [aws_security_group.rag_lambda.id]
  }

  environment {
    variables = {
      # 접속 주소 자체가 아니라 보관함 이름만 전달. 값은 함수가 시작할 때 읽음
      DATABASE_SECRET_ID    = local.foundation.secret_arns["db-url"]
      RAG_STORAGE_BACKEND   = "s3"
      RAG_S3_BUCKET         = local.foundation.content_bucket_name
      RAG_RAW_PREFIX        = "raw"
      RAG_EMBEDDING_BACKEND = "bedrock"
      RAG_EMBEDDING_MODEL   = "amazon.titan-embed-text-v2:0"
      RAG_EMBEDDING_DIM     = "1024"
      RAG_BEDROCK_REGION    = var.region
      RAG_PROCESSING_MODE   = "event"
      RAG_COURSE_CODE       = "AWS-SAA"
    }
  }

  lifecycle {
    ignore_changes = [image_uri] # 백엔드 CI가 갱신
  }

  depends_on = [
    aws_iam_role_policy_attachment.rag_lambda_vpc,
    aws_iam_role_policy.rag_lambda,
    aws_cloudwatch_log_group.rag_lambda,
  ]
}

# 자료 처리 실패는 DB에 기록하고 정상 종료. DB 연결 실패 같은 예외만 2번 재시도
resource "aws_lambda_function_event_invoke_config" "rag" {
  function_name          = aws_lambda_function.rag.function_name
  maximum_retry_attempts = 2
}

# 3. S3 업로드 → Lambda 실행
resource "aws_lambda_permission" "rag_s3" {
  statement_id   = "AllowContentBucket"
  action         = "lambda:InvokeFunction"
  function_name  = aws_lambda_function.rag.function_name
  principal      = "s3.amazonaws.com"
  source_arn     = local.content_bucket_arn
  source_account = data.aws_caller_identity.current.account_id
}

resource "aws_s3_bucket_notification" "content" {
  bucket = local.foundation.content_bucket_name

  lambda_function {
    lambda_function_arn = aws_lambda_function.rag.arn
    events              = ["s3:ObjectCreated:*"]
    filter_prefix       = "raw/"
  }

  depends_on = [aws_lambda_permission.rag_s3]
}
